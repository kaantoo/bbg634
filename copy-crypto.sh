#!/bin/bash
# Copy freshly generated crypto material to the location configtx.yaml expects
SRC=/home/kaan/bbg677/network/organizations
DST=/home/kaan/bbg677/organizations

echo "=== Replacing organizations/ with fresh crypto material ==="
rm -rf "${DST}/peerOrganizations"
rm -rf "${DST}/ordererOrganizations"

cp -r "${SRC}/peerOrganizations" "${DST}/"
cp -r "${SRC}/ordererOrganizations" "${DST}/"

echo "Done. Checking:"
ls "${DST}/peerOrganizations/"
ls "${DST}/ordererOrganizations/"
ls "${DST}/peerOrganizations/org1.bbg677.com/peers/peer0.org1.bbg677.com/tls/"
