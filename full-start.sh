#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/network

echo "=== Step 1: Start CA containers ==="
cd /home/kaan/bbg677/network
docker compose -f docker-compose-ca.yaml up -d 2>&1
sleep 3
docker ps --filter "name=ca_" --format "table {{.Names}}\t{{.Status}}"

echo ""
echo "=== Step 2: Generate channel genesis blocks ==="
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
        -channelID "$CHANNEL_ID" 2>&1 | grep -E 'INFO|FATA|ERROR'
    if [ -f "channel-artifacts/${CHANNEL_ID}.block" ]; then
        echo "  [OK] ${CHANNEL_ID}.block created"
    else
        echo "  [FAIL] ${CHANNEL_ID}.block NOT created"
    fi
done

echo ""
echo "=== Step 3: Start orderer and peer containers ==="
docker compose -f docker-compose-test-net.yaml up -d 2>&1 | grep -E 'Started|Error|fail'
sleep 8

echo ""
echo "=== Step 4: Wait for orderer to be ready ==="
for i in 1 2 3 4 5; do
    HEALTH=$(curl -s http://localhost:9443/healthz 2>/dev/null)
    if echo "$HEALTH" | grep -q '"status":"OK"'; then
        echo "Orderer healthy"
        break
    fi
    echo "  Waiting... ($i/5)"
    sleep 4
done

echo ""
echo "=== Step 5: Join channels via osnadmin ==="
ORDERER_CA=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem
ADMIN_TLS_KEY=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/users/Admin@bbg677.com/tls/client.key
ADMIN_TLS_CRT=/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/users/Admin@bbg677.com/tls/client.crt

for CHANNEL_ID in ch-restricted ch-confidential ch-secret ch-topsecret; do
    echo "  Joining orderer to $CHANNEL_ID..."
    osnadmin channel join \
        --channelID "$CHANNEL_ID" \
        --config-block "channel-artifacts/${CHANNEL_ID}.block" \
        -o localhost:7053 \
        --ca-file "$ORDERER_CA" \
        --client-cert "$ADMIN_TLS_CRT" \
        --client-key "$ADMIN_TLS_KEY" 2>&1
    echo "  exit: $?"
done

echo ""
echo "=== Step 6: Join peers to channels ==="
# Only join each peer to its relevant channel(s)
# ch-restricted: org1 only
# ch-confidential: org1, org2
# ch-secret: org1, org2, org3
# ch-topsecret: org1, org2, org3

join_peer() {
    local ORG=$1 PORT=$2 CHANNEL=$3
    local ORG_DIR="/home/kaan/bbg677/organizations/peerOrganizations/org${ORG}.bbg677.com"
    export CORE_PEER_LOCALMSPID="Org${ORG}MSP"
    export CORE_PEER_ADDRESS="localhost:${PORT}"
    export CORE_PEER_MSPCONFIGPATH="${ORG_DIR}/users/Admin@org${ORG}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORG_DIR}/peers/peer0.org${ORG}.bbg677.com/tls/ca.crt"

    peer channel fetch 0 "/tmp/${CHANNEL}-block.pb" \
        -c "$CHANNEL" \
        -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls \
        --cafile "$ORDERER_CA" 2>&1 | tail -3

    peer channel join -b "/tmp/${CHANNEL}-block.pb" 2>&1 | tail -3
    echo "  Org${ORG} joined $CHANNEL (exit: $?)"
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
echo "=== All done ==="
docker ps --format "table {{.Names}}\t{{.Status}}"
