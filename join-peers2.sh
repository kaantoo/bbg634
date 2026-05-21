#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/config

ORG_DIR="/home/kaan/bbg677/organizations/peerOrganizations/org1.bbg677.com"
ORDERER_CA="/home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem"

export CORE_PEER_LOCALMSPID="Org1MSP"
export CORE_PEER_ADDRESS="localhost:7051"
export CORE_PEER_MSPCONFIGPATH="${ORG_DIR}/users/Admin@org1.bbg677.com/msp"
export CORE_PEER_TLS_ENABLED=true
export CORE_PEER_TLS_ROOTCERT_FILE="${ORG_DIR}/peers/peer0.org1.bbg677.com/tls/ca.crt"

echo "=== Full fetch error for ch-restricted ==="
peer channel fetch 0 /tmp/ch-restricted-org1.pb \
    -c ch-restricted \
    -o localhost:7050 \
    --ordererTLSHostnameOverride orderer.bbg677.com \
    --tls --cafile "$ORDERER_CA" 2>&1
echo "exit: $?"
