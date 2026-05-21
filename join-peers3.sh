#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/config

ORDERER_CA="/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem"

join_peer() {
    local ORG=$1 PORT=$2 CHANNEL=$3
    local ORG_DIR="/home/kaan/bbg677/organizations/peerOrganizations/org${ORG}.bbg677.com"
    export CORE_PEER_LOCALMSPID="Org${ORG}MSP"
    export CORE_PEER_ADDRESS="localhost:${PORT}"
    export CORE_PEER_MSPCONFIGPATH="${ORG_DIR}/users/Admin@org${ORG}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORG_DIR}/peers/peer0.org${ORG}.bbg677.com/tls/ca.crt"

    peer channel fetch 0 "/tmp/${CHANNEL}-org${ORG}.pb" \
        -c "$CHANNEL" \
        -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$ORDERER_CA" 2>&1 | grep -E 'Received|ERRO'

    if [ ! -f "/tmp/${CHANNEL}-org${ORG}.pb" ]; then
        echo "  [FAIL] fetch failed for Org${ORG} -> $CHANNEL"
        return
    fi

    OUT=$(peer channel join -b "/tmp/${CHANNEL}-org${ORG}.pb" 2>&1)
    if echo "$OUT" | grep -q "success\|already exists"; then
        echo "  [OK] Org${ORG} -> $CHANNEL"
    else
        echo "  [FAIL] Org${ORG} -> $CHANNEL: $OUT"
    fi
}

echo "=== Joining peers to channels ==="
join_peer 1 7051 ch-restricted
join_peer 1 7051 ch-confidential
join_peer 2 8051 ch-confidential
join_peer 1 7051 ch-secret
join_peer 2 8051 ch-secret
join_peer 3 9051 ch-secret
join_peer 1 7051 ch-topsecret
join_peer 2 8051 ch-topsecret
join_peer 3 9051 ch-topsecret

echo ""
echo "=== Channels on peer0.org1 ==="
export CORE_PEER_LOCALMSPID="Org1MSP"
export CORE_PEER_ADDRESS="localhost:7051"
export CORE_PEER_MSPCONFIGPATH="/home/kaan/bbg677/organizations/peerOrganizations/org1.bbg677.com/users/Admin@org1.bbg677.com/msp"
export CORE_PEER_TLS_ENABLED=true
export CORE_PEER_TLS_ROOTCERT_FILE="/home/kaan/bbg677/organizations/peerOrganizations/org1.bbg677.com/peers/peer0.org1.bbg677.com/tls/ca.crt"
peer channel list 2>&1 | grep -v WARN
