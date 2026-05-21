#!/bin/bash
export PATH=/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CA_CLIENT_HOME=/home/kaan/bbg677/network/organizations

set -e
trap 'echo "ERR at line $LINENO: $BASH_COMMAND (exit $?)" >&2' ERR

source /home/kaan/bbg677/network/organizations/scripts/fabric-ca/registerEnroll.sh

echo "Done"
