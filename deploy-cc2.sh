#!/bin/bash
export PATH=/usr/local/go/bin:/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/config
export GOPATH=/home/kaan/go
export GOMODCACHE=/home/kaan/go/pkg/mod

CC_SRC=/home/kaan/bbg677/chaincode/fileregistry
ORGS_DIR=/home/kaan/bbg677/organizations
ORDERER_CA="${ORGS_DIR}/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem"

use_org() {
    local ORG=$1 PORT=$2
    local ORG_DIR="${ORGS_DIR}/peerOrganizations/org${ORG}.bbg677.com"
    export CORE_PEER_LOCALMSPID="Org${ORG}MSP"
    export CORE_PEER_ADDRESS="localhost:${PORT}"
    export CORE_PEER_MSPCONFIGPATH="${ORG_DIR}/users/Admin@org${ORG}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORG_DIR}/peers/peer0.org${ORG}.bbg677.com/tls/ca.crt"
}

echo "=== Step 1: Package chaincode ==="
cd "$CC_SRC"
go mod tidy 2>&1 | tail -3

peer lifecycle chaincode package /tmp/fileregistry.tar.gz \
    --path "$CC_SRC" \
    --lang golang \
    --label fileregistry_1.0 2>&1
PKG_EXIT=$?
echo "Package exit: $PKG_EXIT"

if [ $PKG_EXIT -ne 0 ]; then
    echo "Package failed!"
    exit 1
fi
ls -la /tmp/fileregistry.tar.gz

echo ""
echo "=== Step 2: Install on peer0.org1 ==="
use_org 1 7051
peer lifecycle chaincode install /tmp/fileregistry.tar.gz 2>&1
echo "Install exit: $?"

echo ""
echo "=== Step 3: Get package ID ==="
CC_PKG_ID=$(peer lifecycle chaincode queryinstalled 2>&1 | grep "Package ID:" | awk '{print $3}' | tr -d ',')
echo "Package ID: $CC_PKG_ID"

if [ -z "$CC_PKG_ID" ]; then
    echo "FAILED: Could not get package ID"
    peer lifecycle chaincode queryinstalled 2>&1
    exit 1
fi

echo ""
echo "=== Step 4: Approve for Org1 (all channels) ==="
use_org 1 7051
for CHANNEL in ch-restricted ch-confidential ch-secret ch-topsecret; do
    echo "  Approving for $CHANNEL..."
    peer lifecycle chaincode approveformyorg \
        -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$ORDERER_CA" \
        --channelID "$CHANNEL" \
        --name fileregistry \
        --version 1.0 \
        --package-id "$CC_PKG_ID" \
        --sequence 1 2>&1 | tail -3
    echo "  Approve exit: $?"
done

echo ""
echo "=== Step 5: Commit to ch-restricted ==="
use_org 1 7051
peer lifecycle chaincode commit \
    -o localhost:7050 \
    --ordererTLSHostnameOverride orderer.bbg677.com \
    --tls --cafile "$ORDERER_CA" \
    --channelID ch-restricted \
    --name fileregistry \
    --version 1.0 \
    --sequence 1 \
    --peerAddresses localhost:7051 \
    --tlsRootCertFiles "${ORGS_DIR}/peerOrganizations/org1.bbg677.com/peers/peer0.org1.bbg677.com/tls/ca.crt" 2>&1
echo "Commit exit: $?"

echo ""
echo "=== Step 6: Verify ==="
peer lifecycle chaincode querycommitted --channelID ch-restricted --name fileregistry 2>&1
