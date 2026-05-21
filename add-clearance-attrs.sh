#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

ORGS_DIR=/home/kaan/bbg677/organizations
DOMAIN=bbg677.com

ok()   { echo "[OK]   $*"; }
info() { echo "[INFO] $*"; }

# Re-enroll user with clearance attribute already embedded
reenroll_with_clearance() {
    local ORG_NUM=$1 CA_HOST=$2 CA_PORT=$3 CA_NAME=$4 ORG_DOMAIN=$5
    local CA_TLS="${ORGS_DIR}/fabric-ca/org${ORG_NUM}/tls-cert.pem"
    local ADMIN_HOME="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}/fabric-ca-client"
    export FABRIC_CA_CLIENT_HOME="$ADMIN_HOME"

    info "Org${ORG_NUM}: Adding clearance attributes to users..."

    # Define user-clearance mapping
    declare -A USER_CLEARANCE=(
        ["org${ORG_NUM}-muhendis"]="GIZLI"
        ["org${ORG_NUM}-admin"]="COKGIZLI"
        ["org${ORG_NUM}-user-ho"]="HO"
        ["org${ORG_NUM}-user-ozel"]="OZEL"
    )

    for USER in "org${ORG_NUM}-muhendis" "org${ORG_NUM}-admin" "org${ORG_NUM}-user-ho" "org${ORG_NUM}-user-ozel"; do
        CLEARANCE="${USER_CLEARANCE[$USER]}"
        FULL_USER="${USER}@${ORG_DOMAIN}"
        UDIR="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}/users/${FULL_USER}"

        info "  Setting clearance=$CLEARANCE for $FULL_USER"

        # Modify identity to add clearance attribute
        fabric-ca-client identity modify "$FULL_USER" \
            --id.attrs "clearance=${CLEARANCE}:ecert" \
            --caname "$CA_NAME" \
            --tls.certfiles "$CA_TLS" \
            -u "https://${CA_HOST}:${CA_PORT}" 2>&1 | grep -v 'INFO\|TLS'

        # Re-enroll to get new cert with clearance attribute
        mkdir -p "${UDIR}/msp"
        fabric-ca-client enroll \
            -u "https://${FULL_USER}:userpw@${CA_HOST}:${CA_PORT}" \
            --caname "$CA_NAME" \
            -M "${UDIR}/msp" \
            --tls.certfiles "$CA_TLS" 2>&1 | grep -v 'INFO\|TLS\|Stored'

        local CERT="${UDIR}/msp/signcerts/cert.pem"
        if [ -f "$CERT" ]; then
            # Verify attribute is in cert
            if openssl x509 -in "$CERT" -text -noout 2>/dev/null | grep -q "clearance"; then
                ok "  $FULL_USER cert has clearance attribute"
            else
                echo "  [WARN] $FULL_USER cert may not have clearance attribute"
            fi
            # Also add to organizations dir (same path)
            mkdir -p "${UDIR}/msp/cacerts"
            cp "${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}/msp/cacerts/ca-cert.pem" \
               "${UDIR}/msp/cacerts/" 2>/dev/null || true
        fi
    done
}

# Also re-enroll the admin users with clearance
reenroll_with_clearance 1 "ca_org1" "7055" "ca-org1" "org1.${DOMAIN}"
reenroll_with_clearance 2 "ca_org2" "7056" "ca-org2" "org2.${DOMAIN}"
reenroll_with_clearance 3 "ca_org3" "7057" "ca-org3" "org3.${DOMAIN}"

echo ""
echo "=== Verifying org1-muhendis cert ==="
openssl x509 -in "${ORGS_DIR}/peerOrganizations/org1.${DOMAIN}/users/org1-muhendis@org1.${DOMAIN}/msp/signcerts/cert.pem" \
    -text -noout 2>/dev/null | grep -A2 "1.2.3.4.5.6.7.8.1\|clearance\|hf\.Attrs" | head -10
