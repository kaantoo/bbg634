#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/network

cd /home/kaan/bbg677/network

echo "=== STOPPING and CLEANING Fabric network ==="
/bin/bash network.sh down 2>&1
echo "Down exit: $?"

sleep 3

echo ""
echo "=== STARTING Fabric network fresh ==="
/bin/bash network.sh up 2>&1
echo "Up exit: $?"
