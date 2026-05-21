#!/bin/bash
# Fix MSP directory structure:
# - Add tlscacerts to org MSPs
# - Add cacerts to user MSPs

ORGS_DIR=/home/kaan/bbg677/organizations
DOMAIN=bbg677.com

echo "=== Fixing OrdererOrg MSP ==="
ORG_DIR="${ORGS_DIR}/ordererOrganizations/${DOMAIN}"
ORDERER_DIR="${ORG_DIR}/orderers/orderer.${DOMAIN}"

# Add tlscacerts to org MSP
mkdir -p "${ORG_DIR}/msp/tlscacerts"
cp "${ORDERER_DIR}/tls/tlscacerts/"*.pem "${ORG_DIR}/msp/tlscacerts/tlsca.${DOMAIN}-cert.pem"
echo "[OK] OrdererOrg msp/tlscacerts"

# Add cacerts to Admin user MSP
ADMIN_DIR="${ORG_DIR}/users/Admin@${DOMAIN}"
mkdir -p "${ADMIN_DIR}/msp/cacerts"
cp "${ORG_DIR}/msp/cacerts/ca-cert.pem" "${ADMIN_DIR}/msp/cacerts/"
echo "[OK] Admin@${DOMAIN} msp/cacerts"

# Fix peer orgs
for ORG_NUM in 1 2 3; do
    ORG_DOMAIN="org${ORG_NUM}.${DOMAIN}"
    ORG_DIR="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}"
    PEER_DIR="${ORG_DIR}/peers/peer0.${ORG_DOMAIN}"

    echo "=== Fixing Org${ORG_NUM} MSP ==="

    # Add tlscacerts to org MSP
    mkdir -p "${ORG_DIR}/msp/tlscacerts"
    cp "${PEER_DIR}/tls/tlscacerts/"*.pem "${ORG_DIR}/msp/tlscacerts/tlsca.${ORG_DOMAIN}-cert.pem"
    echo "[OK] Org${ORG_NUM} msp/tlscacerts"

    # Add cacerts to Admin user MSP
    ADMIN_DIR="${ORG_DIR}/users/Admin@${ORG_DOMAIN}"
    mkdir -p "${ADMIN_DIR}/msp/cacerts"
    cp "${ORG_DIR}/msp/cacerts/ca-cert.pem" "${ADMIN_DIR}/msp/cacerts/"
    echo "[OK] Admin@${ORG_DOMAIN} msp/cacerts"

    # Add cacerts to regular users
    for USER in "org${ORG_NUM}-muhendis" "org${ORG_NUM}-admin" "org${ORG_NUM}-user-ho" "org${ORG_NUM}-user-ozel"; do
        UDIR="${ORG_DIR}/users/${USER}@${ORG_DOMAIN}"
        if [ -d "$UDIR" ]; then
            mkdir -p "${UDIR}/msp/cacerts"
            cp "${ORG_DIR}/msp/cacerts/ca-cert.pem" "${UDIR}/msp/cacerts/"
        fi
    done
    echo "[OK] Org${ORG_NUM} user cacerts"
done

echo ""
echo "=== Also sync network/organizations → organizations ==="
# Copy the updated network orgs to the main orgs dir
cp -r /home/kaan/bbg677/network/organizations/ordererOrganizations/bbg677.com/msp/tlscacerts \
    /home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/msp/ 2>/dev/null || true

echo ""
echo "=== Verify orderer org MSP ==="
ls /home/kaan/bbg677/organizations/ordererOrganizations/bbg677.com/msp/
