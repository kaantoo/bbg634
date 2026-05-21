#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/network
cd /home/kaan/bbg677/network

echo "=== Generating channel genesis blocks ==="
mkdir -p channel-artifacts

for CHANNEL_ID in ch-restricted ch-confidential ch-secret ch-topsecret; do
    case $CHANNEL_ID in
        ch-restricted)   PROFILE=RestrictedChannel ;;
        ch-confidential) PROFILE=ConfidentialChannel ;;
        ch-secret)       PROFILE=SecretChannel ;;
        ch-topsecret)    PROFILE=TopSecretChannel ;;
    esac
    echo "  configtxgen: $CHANNEL_ID ($PROFILE)"
    configtxgen \
        -profile "$PROFILE" \
        -outputBlock "channel-artifacts/${CHANNEL_ID}.block" \
        -channelID "$CHANNEL_ID" 2>&1
    echo "  exit: $?"
done

echo ""
echo "=== Starting orderer and peer containers ==="
docker compose -f docker-compose-test-net.yaml up -d 2>&1
echo "Compose exit: $?"

sleep 10

echo ""
echo "=== Running containers ==="
docker ps --format "table {{.Names}}\t{{.Status}}"
