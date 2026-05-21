#!/bin/bash
export PATH=/usr/local/go/bin:/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/config
export GOPATH=/home/kaan/go

ORGS=/home/kaan/bbg677/organizations
OCA="${ORGS}/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem"
CC_PKG=/tmp/fileregistry.tar.gz
CC_NAME=fileregistry
CC_VER=1.0
CC_SEQ=1

set_peer() {
    local n=$1 p=$2
    export CORE_PEER_LOCALMSPID="Org${n}MSP"
    export CORE_PEER_ADDRESS="localhost:${p}"
    export CORE_PEER_MSPCONFIGPATH="${ORGS}/peerOrganizations/org${n}.bbg677.com/users/Admin@org${n}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORGS}/peerOrganizations/org${n}.bbg677.com/peers/peer0.org${n}.bbg677.com/tls/ca.crt"
}

echo "=== Install on org2 & org3 ==="
set_peer 2 8051
peer lifecycle chaincode install $CC_PKG 2>&1 | grep -E 'Installed|Error'
set_peer 3 9051
peer lifecycle chaincode install $CC_PKG 2>&1 | grep -E 'Installed|Error'

echo ""
echo "=== Get package ID ==="
set_peer 1 7051
PKGID=$(peer lifecycle chaincode queryinstalled 2>&1 | grep "Package ID:" | awk '{print $3}' | tr -d ',')
echo "PKGID: $PKGID"
[ -z "$PKGID" ] && { echo "FAILED: no package ID"; exit 1; }

approve() {
    local n=$1 p=$2 ch=$3
    set_peer $n $p
    peer lifecycle chaincode approveformyorg \
        -o localhost:7050 --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$OCA" \
        --channelID "$ch" --name $CC_NAME --version $CC_VER \
        --package-id "$PKGID" --sequence $CC_SEQ 2>&1 | grep -E 'committed|FORB|Error'
    echo "  Approve Org${n}→${ch}: $?"
}

echo ""
echo "=== Approve ==="
approve 1 7051 ch-confidential
approve 2 8051 ch-confidential
approve 1 7051 ch-secret
approve 2 8051 ch-secret
approve 3 9051 ch-secret
approve 1 7051 ch-topsecret
approve 2 8051 ch-topsecret
approve 3 9051 ch-topsecret

commit() {
    local ch=$1; shift
    set_peer 1 7051
    local pargs=()
    while [ $# -gt 0 ]; do
        pargs+=(--peerAddresses "localhost:$2")
        pargs+=(--tlsRootCertFiles "${ORGS}/peerOrganizations/org${1}.bbg677.com/peers/peer0.org${1}.bbg677.com/tls/ca.crt")
        shift 2
    done
    peer lifecycle chaincode commit \
        -o localhost:7050 --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$OCA" \
        --channelID "$ch" --name $CC_NAME --version $CC_VER --sequence $CC_SEQ \
        "${pargs[@]}" 2>&1 | grep -E 'committed|Error'
    echo "  Commit ${ch}: $?"
}

echo ""
echo "=== Commit ==="
commit ch-confidential 1 7051 2 8051
commit ch-secret       1 7051 2 8051 3 9051
commit ch-topsecret    1 7051 2 8051 3 9051

echo ""
echo "=== Verify ==="
set_peer 1 7051
for CH in ch-restricted ch-confidential ch-secret ch-topsecret; do
    R=$(peer lifecycle chaincode querycommitted --channelID "$CH" --name fileregistry 2>&1 | grep "Version:")
    [ -n "$R" ] && echo "  [OK] $CH — $R" || echo "  [FAIL] $CH"
done
