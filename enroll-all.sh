#!/bin/bash
# Robust enrollment script — no set -e, handles already-registered gracefully
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

ORGS_DIR=/home/kaan/bbg677/network/organizations
DOMAIN=bbg677.com

ok()   { echo "[OK]   $*"; }
fail() { echo "[FAIL] $*"; exit 1; }
info() { echo "[INFO] $*"; }

register_id() {
    local caname=$1 host=$2 port=$3 name=$4 secret=$5 type=$6 tls=$7 home=$8
    export FABRIC_CA_CLIENT_HOME="$home"
    local out
    out=$(fabric-ca-client register --caname "$caname" \
        --id.name "$name" --id.secret "$secret" --id.type "$type" \
        --tls.certfiles "$tls" -u "https://${host}:${port}" 2>&1)
    local rc=$?
    if [ $rc -eq 0 ]; then
        ok "Registered $name"
    elif echo "$out" | grep -q "already registered"; then
        ok "Already registered $name (skipping)"
    else
        echo "$out"
        fail "register $name failed (rc=$rc)"
    fi
}

enroll_id() {
    local caname=$1 host=$2 port=$3 user=$4 secret=$5 msp_dir=$6 tls=$7 home=$8 profile=$9 hosts=${10}
    export FABRIC_CA_CLIENT_HOME="$home"
    local args=()
    [ -n "$profile" ] && args+=(--enrollment.profile "$profile")
    [ -n "$hosts" ]   && args+=(--csr.hosts "$hosts")
    fabric-ca-client enroll \
        -u "https://${user}:${secret}@${host}:${port}" \
        --caname "$caname" \
        -M "$msp_dir" \
        "${args[@]}" \
        --tls.certfiles "$tls" 2>&1
    local rc=$?
    [ $rc -eq 0 ] && ok "Enrolled $user MSP→$msp_dir" || fail "enroll $user failed (rc=$rc)"
}

writeNodeOU() {
    local dir=$1
    mkdir -p "$dir"
    cat > "${dir}/config.yaml" <<'EOF'
NodeOUs:
  Enable: true
  ClientOUIdentifier:
    Certificate: cacerts/ca-cert.pem
    OrganizationalUnitIdentifier: client
  PeerOUIdentifier:
    Certificate: cacerts/ca-cert.pem
    OrganizationalUnitIdentifier: peer
  AdminOUIdentifier:
    Certificate: cacerts/ca-cert.pem
    OrganizationalUnitIdentifier: admin
  OrdererOUIdentifier:
    Certificate: cacerts/ca-cert.pem
    OrganizationalUnitIdentifier: orderer
EOF
}

# ────────────────────────────────────────────────
# OrdererOrg
# ────────────────────────────────────────────────
enroll_orderer_org() {
    info "=== OrdererOrg ==="
    local ORG_DIR="${ORGS_DIR}/ordererOrganizations/${DOMAIN}"
    local CA_TLS="${ORGS_DIR}/fabric-ca/ordererOrg/tls-cert.pem"
    local ADMIN_HOME="${ORG_DIR}/fabric-ca-client"
    mkdir -p "$ADMIN_HOME"

    info "Enrolling CA admin..."
    enroll_id "ca-orderer" "ca_orderer" "7054" "admin" "adminpw" \
        "${ADMIN_HOME}/msp" "$CA_TLS" "$ADMIN_HOME" "" ""

    info "Registering orderer node..."
    register_id "ca-orderer" "ca_orderer" "7054" "orderer.${DOMAIN}" "ordererpw" \
        "orderer" "$CA_TLS" "$ADMIN_HOME"

    local ORDERER_DIR="${ORG_DIR}/orderers/orderer.${DOMAIN}"
    mkdir -p "${ORDERER_DIR}/msp" "${ORDERER_DIR}/tls"

    info "Enrolling orderer MSP..."
    enroll_id "ca-orderer" "ca_orderer" "7054" "orderer.${DOMAIN}" "ordererpw" \
        "${ORDERER_DIR}/msp" "$CA_TLS" "$ADMIN_HOME" "" "orderer.${DOMAIN},localhost"
    writeNodeOU "${ORDERER_DIR}/msp"

    info "Enrolling orderer TLS..."
    enroll_id "ca-orderer" "ca_orderer" "7054" "orderer.${DOMAIN}" "ordererpw" \
        "${ORDERER_DIR}/tls" "$CA_TLS" "$ADMIN_HOME" "tls" "orderer.${DOMAIN},localhost,127.0.0.1"
    cp "${ORDERER_DIR}/tls/keystore/"* "${ORDERER_DIR}/tls/server.key"
    cp "${ORDERER_DIR}/tls/signcerts/cert.pem" "${ORDERER_DIR}/tls/server.crt"
    cp "${ORDERER_DIR}/tls/tlscacerts/"*.pem "${ORDERER_DIR}/tls/ca.crt"

    info "Registering OrdererOrg admin..."
    register_id "ca-orderer" "ca_orderer" "7054" "Admin@${DOMAIN}" "adminpw" \
        "admin" "$CA_TLS" "$ADMIN_HOME"

    local OADMIN_DIR="${ORG_DIR}/users/Admin@${DOMAIN}"
    mkdir -p "${OADMIN_DIR}/msp" "${OADMIN_DIR}/tls"

    enroll_id "ca-orderer" "ca_orderer" "7054" "Admin@${DOMAIN}" "adminpw" \
        "${OADMIN_DIR}/msp" "$CA_TLS" "$ADMIN_HOME" "" ""
    writeNodeOU "${OADMIN_DIR}/msp"
    enroll_id "ca-orderer" "ca_orderer" "7054" "Admin@${DOMAIN}" "adminpw" \
        "${OADMIN_DIR}/tls" "$CA_TLS" "$ADMIN_HOME" "tls" "orderer.${DOMAIN},localhost"
    cp "${OADMIN_DIR}/tls/keystore/"* "${OADMIN_DIR}/tls/client.key"
    cp "${OADMIN_DIR}/tls/signcerts/cert.pem" "${OADMIN_DIR}/tls/client.crt"

    mkdir -p "${ORG_DIR}/msp/cacerts" "${ORG_DIR}/tlsca"
    cp "${ORDERER_DIR}/msp/cacerts/"*.pem "${ORG_DIR}/msp/cacerts/ca-cert.pem"
    cp "${ORDERER_DIR}/tls/tlscacerts/"*.pem "${ORG_DIR}/tlsca/tlsca.${DOMAIN}-cert.pem"
    writeNodeOU "${ORG_DIR}/msp"

    ok "OrdererOrg done"
}

# ────────────────────────────────────────────────
# enrollPeerOrg NUM CA_HOST CA_PORT CA_NAME ORG_DOMAIN
# ────────────────────────────────────────────────
enroll_peer_org() {
    local NUM=$1 CA_HOST=$2 CA_PORT=$3 CA_NAME=$4 ORG_DOMAIN=$5
    info "=== Org${NUM} (${ORG_DOMAIN}) ==="
    local ORG_DIR="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}"
    local CA_TLS="${ORGS_DIR}/fabric-ca/org${NUM}/tls-cert.pem"
    local ADMIN_HOME="${ORG_DIR}/fabric-ca-client"
    mkdir -p "$ADMIN_HOME"

    enroll_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "admin" "adminpw" \
        "${ADMIN_HOME}/msp" "$CA_TLS" "$ADMIN_HOME" "" ""

    # Peer node
    register_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "peer0.${ORG_DOMAIN}" "peerpw" \
        "peer" "$CA_TLS" "$ADMIN_HOME"
    local PEER_DIR="${ORG_DIR}/peers/peer0.${ORG_DOMAIN}"
    mkdir -p "${PEER_DIR}/msp" "${PEER_DIR}/tls"
    enroll_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "peer0.${ORG_DOMAIN}" "peerpw" \
        "${PEER_DIR}/msp" "$CA_TLS" "$ADMIN_HOME" "" "peer0.${ORG_DOMAIN},localhost"
    writeNodeOU "${PEER_DIR}/msp"
    enroll_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "peer0.${ORG_DOMAIN}" "peerpw" \
        "${PEER_DIR}/tls" "$CA_TLS" "$ADMIN_HOME" "tls" "peer0.${ORG_DOMAIN},localhost,127.0.0.1"
    cp "${PEER_DIR}/tls/keystore/"* "${PEER_DIR}/tls/server.key"
    cp "${PEER_DIR}/tls/signcerts/cert.pem" "${PEER_DIR}/tls/server.crt"
    cp "${PEER_DIR}/tls/tlscacerts/"*.pem "${PEER_DIR}/tls/ca.crt"

    # Org admin
    register_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "Admin@${ORG_DOMAIN}" "adminpw" \
        "admin" "$CA_TLS" "$ADMIN_HOME"
    local PADMIN_DIR="${ORG_DIR}/users/Admin@${ORG_DOMAIN}"
    mkdir -p "${PADMIN_DIR}/msp" "${PADMIN_DIR}/tls"
    enroll_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "Admin@${ORG_DOMAIN}" "adminpw" \
        "${PADMIN_DIR}/msp" "$CA_TLS" "$ADMIN_HOME" "" ""
    writeNodeOU "${PADMIN_DIR}/msp"
    enroll_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "Admin@${ORG_DOMAIN}" "adminpw" \
        "${PADMIN_DIR}/tls" "$CA_TLS" "$ADMIN_HOME" "tls" "peer0.${ORG_DOMAIN},localhost"
    cp "${PADMIN_DIR}/tls/keystore/"* "${PADMIN_DIR}/tls/client.key"
    cp "${PADMIN_DIR}/tls/signcerts/cert.pem" "${PADMIN_DIR}/tls/client.crt"

    # Users with clearance levels
    for USER_SPEC in \
        "org${NUM}-muhendis:userpw:GIZLI" \
        "org${NUM}-admin:adminpw:COKGIZLI" \
        "org${NUM}-user-ho:userpw:HO" \
        "org${NUM}-user-ozel:userpw:OZEL"; do
        local UNAME="${USER_SPEC%%:*}"
        local REST="${USER_SPEC#*:}"
        local UPWD="${REST%%:*}"
        local UCLEARANCE="${REST##*:}"

        register_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "${UNAME}@${ORG_DOMAIN}" "$UPWD" \
            "client" "$CA_TLS" "$ADMIN_HOME"

        local UDIR="${ORG_DIR}/users/${UNAME}@${ORG_DOMAIN}"
        mkdir -p "${UDIR}/msp"
        enroll_id "$CA_NAME" "$CA_HOST" "$CA_PORT" "${UNAME}@${ORG_DOMAIN}" "$UPWD" \
            "${UDIR}/msp" "$CA_TLS" "$ADMIN_HOME" "" ""
        writeNodeOU "${UDIR}/msp"
    done

    # Copy CA certs
    mkdir -p "${ORG_DIR}/msp/cacerts" "${ORG_DIR}/tlsca"
    cp "${PEER_DIR}/msp/cacerts/"*.pem "${ORG_DIR}/msp/cacerts/ca-cert.pem"
    cp "${PEER_DIR}/tls/tlscacerts/"*.pem "${ORG_DIR}/tlsca/tlsca.${ORG_DOMAIN}-cert.pem"
    writeNodeOU "${ORG_DIR}/msp"

    ok "Org${NUM} done"
}

# Main
enroll_orderer_org
enroll_peer_org 1 "ca_org1" "7055" "ca-org1" "org1.${DOMAIN}"
enroll_peer_org 2 "ca_org2" "7056" "ca-org2" "org2.${DOMAIN}"
enroll_peer_org 3 "ca_org3" "7057" "ca-org3" "org3.${DOMAIN}"

echo ""
echo "=== All orgs enrolled ==="
echo "TLS cert for peer0.org1: $(ls ${ORGS_DIR}/peerOrganizations/org1.${DOMAIN}/peers/peer0.org1.${DOMAIN}/tls/ca.crt 2>&1)"
