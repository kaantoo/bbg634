#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

ORGS_DIR=/home/kaan/bbg677/organizations
DOMAIN=bbg677.com
ORG_NUM=1
ORG_DOMAIN="org1.${DOMAIN}"
CA_HOST="ca_org1"
CA_PORT="7055"
CA_NAME="ca-org1"
CA_TLS="${ORGS_DIR}/fabric-ca/org${ORG_NUM}/tls-cert.pem"
ADMIN_HOME="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}/fabric-ca-client"

export FABRIC_CA_CLIENT_HOME="$ADMIN_HOME"

USER="org1-muhendis"
FULL_USER="${USER}@${ORG_DOMAIN}"
UDIR="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}/users/${FULL_USER}"
CLEARANCE="GIZLI"

echo "=== Modifying identity attrs ==="
fabric-ca-client identity modify "$FULL_USER" \
    --id.attrs "clearance=${CLEARANCE}:ecert" \
    --caname "$CA_NAME" \
    --tls.certfiles "$CA_TLS" \
    -u "https://${CA_HOST}:${CA_PORT}" 2>&1

echo ""
echo "=== Re-enrolling with clearance attr request ==="
mkdir -p "${UDIR}/msp"
fabric-ca-client enroll \
    -u "https://${FULL_USER}:userpw@${CA_HOST}:${CA_PORT}" \
    --caname "$CA_NAME" \
    -M "${UDIR}/msp" \
    --enrollment.attrs "clearance" \
    --tls.certfiles "$CA_TLS" 2>&1

echo ""
echo "=== Check cert attributes ==="
openssl x509 -in "${UDIR}/msp/signcerts/cert.pem" -text -noout 2>/dev/null | grep -B2 -A10 "1.2.3.4.5.6.7.8"
