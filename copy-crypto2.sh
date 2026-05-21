#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Stop any running peer/orderer containers first
echo "=== Stopping peer/orderer containers ==="
cd /home/kaan/bbg677/network
docker compose -f docker-compose-test-net.yaml down --volumes --remove-orphans 2>&1
sleep 3

SRC=/home/kaan/bbg677/network/organizations
DST=/home/kaan/bbg677/organizations

echo ""
echo "=== Removing old crypto with sudo ==="
printf '8516\n' | sudo -S rm -rf "${DST}/peerOrganizations"
printf '8516\n' | sudo -S rm -rf "${DST}/ordererOrganizations"

echo ""
echo "=== Copying new crypto ==="
cp -r "${SRC}/peerOrganizations" "${DST}/"
cp -r "${SRC}/ordererOrganizations" "${DST}/"

echo ""
echo "=== Verifying ==="
ls "${DST}/peerOrganizations/org1.bbg677.com/peers/peer0.org1.bbg677.com/tls/"
echo "ca.crt: $(ls -la ${DST}/peerOrganizations/org1.bbg677.com/peers/peer0.org1.bbg677.com/tls/ca.crt 2>&1)"
