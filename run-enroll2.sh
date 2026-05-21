#!/bin/bash
# Run registerEnroll.sh but override set -e to see all errors
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CA_CLIENT_HOME=/home/kaan/bbg677/network/organizations

# Patch: source registerEnroll.sh but override verifyResult to not exit
source /home/kaan/bbg677/network/organizations/scripts/fabric-ca/registerEnroll.sh &
PID=$!

# Actually just run with bash -x to see every command
echo "=== Running with debug ==="
bash -x /home/kaan/bbg677/network/organizations/scripts/fabric-ca/registerEnroll.sh 2>&1 | head -120
echo "EXIT: $?"
