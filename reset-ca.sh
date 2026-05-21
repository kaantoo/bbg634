#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

CA_DIR=/home/kaan/bbg677/network/organizations/fabric-ca

echo "=== Stopping CA containers ==="
cd /home/kaan/bbg677/network
docker compose -f docker-compose-ca.yaml down --volumes --remove-orphans 2>&1

echo ""
echo "=== Cleaning CA databases and generated material ==="
for ORG in ordererOrg org1 org2 org3; do
    echo "Cleaning $ORG..."
    # Remove DB, keys, certs - keep nothing so CA starts totally fresh
    rm -rf "${CA_DIR}/${ORG}"
    mkdir -p "${CA_DIR}/${ORG}"
done

echo ""
echo "=== Cleaning old enrollment dirs ==="
rm -rf /home/kaan/bbg677/network/organizations/ordererOrganizations
rm -rf /home/kaan/bbg677/network/organizations/peerOrganizations
rm -rf /home/kaan/bbg677/network/channel-artifacts

echo ""
echo "=== Restarting CAs ==="
docker compose -f docker-compose-ca.yaml up -d 2>&1
sleep 8
echo "CA containers:"
docker ps --filter "name=ca_" --format "table {{.Names}}\t{{.Status}}"

echo ""
echo "=== CAs ready - checking TLS certs generated ==="
ls "${CA_DIR}/ordererOrg/"
ls "${CA_DIR}/org1/"
