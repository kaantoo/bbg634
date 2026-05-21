#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

echo "=== Restarting orderer and peers with updated MSP ==="
cd /home/kaan/bbg677/network
docker compose -f docker-compose-test-net.yaml restart orderer.bbg677.com 2>&1 | grep -v 'attribute'
sleep 8

echo ""
echo "=== Regenerating genesis blocks ==="
export FABRIC_CFG_PATH=/home/kaan/bbg677/network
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
        -channelID "$CHANNEL_ID" 2>&1 | grep -E 'Writing|FATA|ERRO'
done

echo ""
echo "=== Joining orderer to channels ==="
ORDERER_CA=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem
ADMIN_TLS_KEY=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/users/Admin@bbg677.com/tls/client.key
ADMIN_TLS_CRT=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/users/Admin@bbg677.com/tls/client.crt

for CHANNEL_ID in ch-restricted ch-confidential ch-secret ch-topsecret; do
    OUT=$(osnadmin channel join \
        --channelID "$CHANNEL_ID" \
        --config-block "channel-artifacts/${CHANNEL_ID}.block" \
        -o localhost:7053 \
        --ca-file "$ORDERER_CA" \
        --client-cert "$ADMIN_TLS_CRT" \
        --client-key "$ADMIN_TLS_KEY" 2>&1)
    if echo "$OUT" | grep -q '"status"'; then
        STATUS=$(echo "$OUT" | grep -o '"status":"[^"]*"')
        echo "  [OK] $CHANNEL_ID — $STATUS"
    else
        echo "  [FAIL] $CHANNEL_ID — $OUT"
    fi
done

echo ""
echo "=== Orderer channels ==="
osnadmin channel list \
    -o localhost:7053 \
    --ca-file "$ORDERER_CA" \
    --client-cert "$ADMIN_TLS_CRT" \
    --client-key "$ADMIN_TLS_KEY" 2>&1

echo ""
echo "=== Joining peers to channels ==="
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

    peer channel fetch 0 "/tmp/${CHANNEL}-org${ORG}.pb" \
        -c "$CHANNEL" \
        -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$ORDERER_CA" 2>&1 | grep -E 'INFO.*Received|ERRO|error'

    if [ -f "/tmp/${CHANNEL}-org${ORG}.pb" ]; then
        peer channel join -b "/tmp/${CHANNEL}-org${ORG}.pb" 2>&1 | grep -E 'success|ERRO|error'
        echo "  [$([ $? -eq 0 ] && echo OK || echo FAIL)] Org${ORG} -> $CHANNEL"
    else
        echo "  [FAIL] fetch failed for Org${ORG} -> $CHANNEL"
    fi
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
echo "=== Channels on peer0.org1 ==="
export CORE_PEER_LOCALMSPID="Org1MSP"
export CORE_PEER_ADDRESS="localhost:7051"
export CORE_PEER_MSPCONFIGPATH="/home/kaan/bbg677/organizations/peerOrganizations/org1.bbg677.com/users/Admin@org1.bbg677.com/msp"
export CORE_PEER_TLS_ENABLED=true
export CORE_PEER_TLS_ROOTCERT_FILE="/home/kaan/bbg677/organizations/peerOrganizations/org1.bbg677.com/peers/peer0.org1.bbg677.com/tls/ca.crt"
peer channel list 2>&1 | grep -v WARN
