#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
SRC=/home/kaan/bbg677/network/organizations
DST=/home/kaan/bbg677/organizations

# Fix ownership of the entire bbg677/organizations dir
printf '8516\n' | sudo -S chown -R kaan:kaan /home/kaan/bbg677/organizations
echo "chown exit: $?"

# Remove old material
rm -rf "${DST}/peerOrganizations"
rm -rf "${DST}/ordererOrganizations"
echo "rm exit: $?"

# Copy fresh material
cp -r "${SRC}/peerOrganizations" "${DST}/"
cp -r "${SRC}/ordererOrganizations" "${DST}/"
echo "cp exit: $?"

echo "=== Verify ==="
ls "${DST}/peerOrganizations/org1.bbg677.com/peers/peer0.org1.bbg677.com/tls/"
