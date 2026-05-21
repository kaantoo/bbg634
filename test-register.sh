#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CA_CLIENT_HOME=/home/kaan/bbg677/network/organizations/ordererOrganizations/bbg677.com/fabric-ca-client

echo "=== Test: register orderer identity ==="
fabric-ca-client register \
    --caname "ca-orderer" \
    --id.name "orderer.bbg677.com" \
    --id.secret ordererpw \
    --id.type orderer \
    --tls.certfiles /home/kaan/bbg677/network/organizations/fabric-ca/ordererOrg/tls-cert.pem \
    -u "https://ca_orderer:7054"
echo "register exit: $?"

echo ""
echo "=== Test: enroll orderer MSP ==="
mkdir -p /home/kaan/bbg677/network/organizations/ordererOrganizations/bbg677.com/orderers/orderer.bbg677.com/msp
fabric-ca-client enroll \
    -u "https://orderer.bbg677.com:ordererpw@ca_orderer:7054" \
    --caname "ca-orderer" \
    -M "/home/kaan/bbg677/network/organizations/ordererOrganizations/bbg677.com/orderers/orderer.bbg677.com/msp" \
    --csr.hosts "orderer.bbg677.com,localhost" \
    --tls.certfiles /home/kaan/bbg677/network/organizations/fabric-ca/ordererOrg/tls-cert.pem
echo "enroll MSP exit: $?"
