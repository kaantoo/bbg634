#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

ORGANIZATIONS_DIR=/home/kaan/bbg677/network/organizations
CA_TLS_CERT="${ORGANIZATIONS_DIR}/fabric-ca/ordererOrg/tls-cert.pem"
ORG_DIR="${ORGANIZATIONS_DIR}/ordererOrganizations/bbg677.com"
export FABRIC_CA_CLIENT_HOME="${ORG_DIR}/fabric-ca-client"

set -e
echo "=== Step: Admin already enrolled. Now running register ==="
fabric-ca-client register \
    --caname "ca-orderer" \
    --id.name "orderer.bbg677.com" \
    --id.secret ordererpw \
    --id.type orderer \
    --tls.certfiles "${CA_TLS_CERT}"
echo "Register exit: $?"

echo "=== Continuing after register ==="
ORDERER_DIR="${ORG_DIR}/orderers/orderer.bbg677.com"
mkdir -p "${ORDERER_DIR}/msp" "${ORDERER_DIR}/tls"

fabric-ca-client enroll \
    -u "https://orderer.bbg677.com:ordererpw@ca_orderer:7054" \
    --caname "ca-orderer" \
    -M "${ORDERER_DIR}/msp" \
    --csr.hosts "orderer.bbg677.com,localhost" \
    --tls.certfiles "${CA_TLS_CERT}"
echo "Enroll MSP exit: $?"

fabric-ca-client enroll \
    -u "https://orderer.bbg677.com:ordererpw@ca_orderer:7054" \
    --caname "ca-orderer" \
    -M "${ORDERER_DIR}/tls" \
    --enrollment.profile tls \
    --csr.hosts "orderer.bbg677.com,localhost,127.0.0.1" \
    --tls.certfiles "${CA_TLS_CERT}"
echo "Enroll TLS exit: $?"

cp "${ORDERER_DIR}/tls/keystore/"* "${ORDERER_DIR}/tls/server.key" && echo "cp server.key OK"
cp "${ORDERER_DIR}/tls/signcerts/cert.pem" "${ORDERER_DIR}/tls/server.crt" && echo "cp server.crt OK"
cp "${ORDERER_DIR}/tls/tlscacerts/"*.pem "${ORDERER_DIR}/tls/ca.crt" && echo "cp ca.crt OK"

echo "=== Orderer node done ==="
