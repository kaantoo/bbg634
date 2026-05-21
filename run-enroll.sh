#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CA_CLIENT_HOME=/home/kaan/bbg677/network/organizations
cd /home/kaan/bbg677/network/organizations/scripts/fabric-ca
bash registerEnroll.sh 2>&1
echo "EXIT: $?"
