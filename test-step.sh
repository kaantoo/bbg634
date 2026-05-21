#!/bin/bash
# Run registerEnroll.sh without set -e to capture ALL output including errors
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CA_CLIENT_HOME=/home/kaan/bbg677/network/organizations

# Override verifyResult to not exit on failure
verifyResult() {
    local RC=$1; local MSG=$2
    if [ "${RC}" -ne 0 ]; then
        echo "[FAIL] $MSG (rc=$RC)"
    else
        echo "[OK] cmd succeeded"
    fi
}
fatalln() { echo "[FATAL] $*"; }

# Load the functions from registerEnroll.sh without executing main body
# by redefining the functions
source <(sed -n '1,/^# ────*$/p' /home/kaan/bbg677/network/organizations/scripts/fabric-ca/registerEnroll.sh | grep -v '^infoln\|^enrollOrdererOrg\|^enrollPeerOrg\|^successln')

# Run enrollOrdererOrg manually with error tracking
cd /home/kaan/bbg677/network/organizations/scripts/fabric-ca
echo "=== Running enrollOrdererOrg step by step ==="

DOMAIN="bbg677.com"
ORGANIZATIONS_DIR="/home/kaan/bbg677/network/organizations"
CA_HOST="ca_orderer"
CA_PORT="7054"
CA_NAME="ca-orderer"
ORG_DIR="${ORGANIZATIONS_DIR}/ordererOrganizations/${DOMAIN}"
CA_TLS_CERT="${ORGANIZATIONS_DIR}/fabric-ca/ordererOrg/tls-cert.pem"
export FABRIC_CA_CLIENT_HOME="${ORG_DIR}/fabric-ca-client"

echo "Step 1: Registering orderer.bbg677.com"
fabric-ca-client register \
    --caname "${CA_NAME}" \
    --id.name "orderer.${DOMAIN}" \
    --id.secret ordererpw \
    --id.type orderer \
    --tls.certfiles "${CA_TLS_CERT}" 2>&1
echo "Step 1 exit: $?"

echo ""
echo "Step 2: Check what exists"
ls ${ORG_DIR}/orderers/ 2>&1 || echo "No orderers dir yet"
