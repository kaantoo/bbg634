#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

echo "=== Step 1: Generate channel genesis blocks ==="
export FABRIC_CFG_PATH=/home/kaan/bbg677/network
cd /home/kaan/bbg677/network
mkdir -p channel-artifacts

for CHANNEL_ID in ch-restricted ch-confidential ch-secret ch-topsecret; do
    case $CHANNEL_ID in
        ch-restricted)   PROFILE=RestrictedChannel ;;
        ch-confidential) PROFILE=ConfidentialChannel ;;
        ch-secret)       PROFILE=SecretChannel ;;
        ch-topsecret)    PROFILE=TopSecretChannel ;;
    esac
    configtxgen \
        -profile "$PROFILE" \
        -outputBlock "channel-artifacts/${CHANNEL_ID}.block" \
        -channelID "$CHANNEL_ID" 2>&1 | grep -E 'INFO|FATA|ERRO'
    if [ -f "channel-artifacts/${CHANNEL_ID}.block" ]; then
        echo "[OK] ${CHANNEL_ID}.block ($(wc -c < channel-artifacts/${CHANNEL_ID}.block) bytes)"
    else
        echo "[FAIL] ${CHANNEL_ID}.block"
    fi
done

echo ""
echo "=== Step 2: Join orderer to channels via osnadmin ==="
ORDERER_CA=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem
ADMIN_TLS_KEY=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/users/Admin@bbg677.com/tls/client.key
ADMIN_TLS_CRT=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/users/Admin@bbg677.com/tls/client.crt

for CHANNEL_ID in ch-restricted ch-confidential ch-secret ch-topsecret; do
    if [ ! -f "channel-artifacts/${CHANNEL_ID}.block" ]; then
        echo "  [SKIP] no block for $CHANNEL_ID"
        continue
    fi
    OUT=$(osnadmin channel join \
        --channelID "$CHANNEL_ID" \
        --config-block "channel-artifacts/${CHANNEL_ID}.block" \
        -o localhost:7053 \
        --ca-file "$ORDERER_CA" \
        --client-cert "$ADMIN_TLS_CRT" \
        --client-key "$ADMIN_TLS_KEY" 2>&1)
    if echo "$OUT" | grep -q '"status"'; then
        echo "  [OK] $CHANNEL_ID: $OUT"
    else
        echo "  [FAIL] $CHANNEL_ID: $OUT"
    fi
done

echo ""
echo "=== Step 3: Join peers to channels ==="
export FABRIC_CFG_PATH=/home/kaan/bbg677/config

join_peer() {
    local ORG=$1 PORT=$2 CHANNEL=$3
    local ORG_DIR="/home/kaan/bbg677/organizations/peerOrganizations/org${ORG}.bbg677.com"
    local ORDERER_CA="/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem"
    export CORE_PEER_LOCALMSPID="Org${ORG}MSP"
    export CORE_PEER_ADDRESS="localhost:${PORT}"
    export CORE_PEER_MSPCONFIGPATH="${ORG_DIR}/users/Admin@org${ORG}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORG_DIR}/peers/peer0.org${ORG}.bbg677.com/tls/ca.crt"

    # Fetch genesis block for channel from orderer
    peer channel fetch 0 "/tmp/${CHANNEL}-org${ORG}.pb" \
        -c "$CHANNEL" \
        -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls \
        --cafile "$ORDERER_CA" 2>&1 | tail -2

    local FETCH_EXIT=$?
    if [ $FETCH_EXIT -ne 0 ]; then
        echo "  [FAIL] fetch $CHANNEL for Org${ORG} (exit=$FETCH_EXIT)"
        return
    fi

    peer channel join -b "/tmp/${CHANNEL}-org${ORG}.pb" 2>&1 | tail -2
    echo "  [$([ $? -eq 0 ] && echo OK || echo FAIL)] Org${ORG} -> $CHANNEL"
}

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
echo "=== Channel list on peer0.org1 ==="
export CORE_PEER_LOCALMSPID="Org1MSP"
export CORE_PEER_ADDRESS="localhost:7051"
export CORE_PEER_MSPCONFIGPATH="/home/kaan/bbg677/organizations/peerOrganizations/org1.bbg677.com/users/Admin@org1.bbg677.com/msp"
export CORE_PEER_TLS_ENABLED=true
export CORE_PEER_TLS_ROOTCERT_FILE="/home/kaan/bbg677/organizations/peerOrganizations/org1.bbg677.com/peers/peer0.org1.bbg677.com/tls/ca.crt"
peer channel list 2>&1
