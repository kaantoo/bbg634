#!/bin/bash
export PATH=/usr/local/go/bin:/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/config
export GOPATH=/home/kaan/go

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

CC_PKG=/tmp/fileregistry.tar.gz
CC_LABEL=fileregistry_1.0
CC_NAME=fileregistry
CC_VER=1.0
CC_SEQ=1

echo "=== Step 1: Rebuild package ==="
cd /home/kaan/bbg677/chaincode/fileregistry
peer lifecycle chaincode package $CC_PKG \
    --path /home/kaan/bbg677/chaincode/fileregistry \
    --lang golang --label $CC_LABEL 2>&1 | grep -v INFO
echo "Package: $(ls -lh $CC_PKG 2>&1)"

echo ""
echo "=== Step 2: Install on org2 and org3 ==="
use_org 2 8051
peer lifecycle chaincode install $CC_PKG 2>&1 | grep -E 'Installed|error|Error'
echo "Org2 install: $?"

use_org 3 9051
peer lifecycle chaincode install $CC_PKG 2>&1 | grep -E 'Installed|error|Error'
echo "Org3 install: $?"

echo ""
echo "=== Step 3: Get package ID ==="
use_org 1 7051
CC_PKG_ID=$(peer lifecycle chaincode queryinstalled 2>&1 | grep "Package ID:" | awk '{print $3}' | tr -d ',')
echo "Package ID: $CC_PKG_ID"

echo ""
echo "=== Step 4: Approve all orgs for all channels ==="

approve() {
    local ORG=$1 PORT=$2 CHANNEL=$3
    use_org $ORG $PORT
    peer lifecycle chaincode approveformyorg \
        -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$ORDERER_CA" \
        --channelID "$CHANNEL" \
        --name $CC_NAME --version $CC_VER \
        --package-id "$CC_PKG_ID" \
        --sequence $CC_SEQ 2>&1 | grep -E 'committed|FORBIDDEN|error|Error|failed'
    echo "  Org${ORG}→${CHANNEL}: $?"
}

# ch-confidential: org1 + org2
approve 1 7051 ch-confidential
approve 2 8051 ch-confidential

# ch-secret: org1 + org2 + org3
approve 1 7051 ch-secret
approve 2 8051 ch-secret
approve 3 9051 ch-secret

# ch-topsecret: org1 + org2 + org3
approve 1 7051 ch-topsecret
approve 2 8051 ch-topsecret
approve 3 9051 ch-topsecret

echo ""
echo "=== Step 5: Commit to all channels ==="

commit_channel() {
    local CHANNEL=$1
    shift
    local PEER_ARGS=()
    while [ $# -gt 0 ]; do
        local ORG=$1 PORT=$2
        PEER_ARGS+=(--peerAddresses "localhost:${PORT}")
        PEER_ARGS+=(--tlsRootCertFiles "${ORGS_DIR}/peerOrganizations/org${ORG}.bbg677.com/peers/peer0.org${ORG}.bbg677.com/tls/ca.crt")
        shift 2
    done

    use_org 1 7051
    peer lifecycle chaincode commit \
        -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$ORDERER_CA" \
        --channelID "$CHANNEL" \
        --name $CC_NAME --version $CC_VER --sequence $CC_SEQ \
        "${PEER_ARGS[@]}" 2>&1 | grep -E 'committed|error|Error|failed'
    echo "  Commit ${CHANNEL}: $?"
}

commit_channel ch-confidential 1 7051 2 8051
commit_channel ch-secret       1 7051 2 8051 3 9051
commit_channel ch-topsecret    1 7051 2 8051 3 9051

echo ""
echo "=== Verify ==="
for CH in ch-restricted ch-confidential ch-secret ch-topsecret; do
    use_org 1 7051
    STATUS=$(peer lifecycle chaincode querycommitted --channelID "$CH" --name fileregistry 2>&1 | grep "Version:")
    if [ -n "$STATUS" ]; then
        echo "  [OK] $CH — $STATUS"
    else
        echo "  [FAIL] $CH"
    fi
done
