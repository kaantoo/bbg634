#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# CA TLS certs are in NETWORK organizations dir (bind mount to CA containers)
CA_TLS_BASE=/home/kaan/bbg677/network/organizations/fabric-ca
ORGS_DIR=/home/kaan/bbg677/organizations
DOMAIN=bbg677.com

reenroll_with_clearance() {
    local ORG_NUM=$1 CA_HOST=$2 CA_PORT=$3 CA_NAME=$4 ORG_DOMAIN=$5 CA_DIR=$6
    local CA_TLS="${CA_TLS_BASE}/${CA_DIR}/tls-cert.pem"
    local ADMIN_HOME="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}/fabric-ca-client"
    export FABRIC_CA_CLIENT_HOME="$ADMIN_HOME"

    declare -A USER_CLEARANCE=(
        ["org${ORG_NUM}-muhendis"]="GIZLI"
        ["org${ORG_NUM}-admin"]="COKGIZLI"
        ["org${ORG_NUM}-user-ho"]="HO"
        ["org${ORG_NUM}-user-ozel"]="OZEL"
    )
    declare -A USER_PWD=(
        ["org${ORG_NUM}-muhendis"]="userpw"
        ["org${ORG_NUM}-admin"]="adminpw"
        ["org${ORG_NUM}-user-ho"]="userpw"
        ["org${ORG_NUM}-user-ozel"]="userpw"
    )

    for USER in "org${ORG_NUM}-muhendis" "org${ORG_NUM}-admin" "org${ORG_NUM}-user-ho" "org${ORG_NUM}-user-ozel"; do
        CLEARANCE="${USER_CLEARANCE[$USER]}"
        PWD="${USER_PWD[$USER]}"
        FULL_USER="${USER}@${ORG_DOMAIN}"
        UDIR="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}/users/${FULL_USER}"

        echo "  Setting clearance=${CLEARANCE} for ${FULL_USER}..."

        # Modify identity in CA database
        fabric-ca-client identity modify "$FULL_USER" \
            --id.attrs "clearance=${CLEARANCE}:ecert" \
            --caname "$CA_NAME" \
            --tls.certfiles "$CA_TLS" \
            -u "https://${CA_HOST}:${CA_PORT}" 2>&1 | grep -v INFO

        # Re-enroll with clearance attr embedded
        mkdir -p "${UDIR}/msp"
        fabric-ca-client enroll \
            -u "https://${FULL_USER}:${PWD}@${CA_HOST}:${CA_PORT}" \
            --caname "$CA_NAME" \
            -M "${UDIR}/msp" \
            --enrollment.attrs "clearance" \
            --tls.certfiles "$CA_TLS" 2>&1 | grep -v 'INFO\|TLS\|Stored'

        # Fix cacerts
        mkdir -p "${UDIR}/msp/cacerts"
        cp "${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}/msp/cacerts/ca-cert.pem" \
           "${UDIR}/msp/cacerts/" 2>/dev/null

        # Verify
        ATTRS=$(openssl x509 -in "${UDIR}/msp/signcerts/cert.pem" -text -noout 2>/dev/null | grep -A2 "1.2.3.4.5.6.7.8.1" | grep "clearance")
        if [ -n "$ATTRS" ]; then
            echo "  [OK] clearance in cert for ${FULL_USER}"
        else
            echo "  [WARN] clearance NOT in cert for ${FULL_USER}"
        fi
    done
}

reenroll_with_clearance 1 "ca_org1" "7055" "ca-org1" "org1.${DOMAIN}" "org1"
reenroll_with_clearance 2 "ca_org2" "7056" "ca-org2" "org2.${DOMAIN}" "org2"
reenroll_with_clearance 3 "ca_org3" "7057" "ca-org3" "org3.${DOMAIN}" "org3"

echo ""
echo "=== Final check: org1-muhendis cert attrs ==="
openssl x509 -in "${ORGS_DIR}/peerOrganizations/org1.${DOMAIN}/users/org1-muhendis@org1.${DOMAIN}/msp/signcerts/cert.pem" \
    -text -noout 2>/dev/null | grep -A3 "1.2.3.4.5.6.7.8"
