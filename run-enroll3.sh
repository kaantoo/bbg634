#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /home/kaan/bbg677/network/organizations/scripts/fabric-ca
bash -x registerEnroll.sh 2>&1
echo "FINAL_EXIT: $?"
