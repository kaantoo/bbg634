#!/bin/bash
set -e

RED='\033[0;31m'
NC='\033[0m'
fatalln() { echo -e "${RED}[FATAL] $*${NC}"; exit 1; }
verifyResult() {
    local RC=$1; local MSG=$2
    if [ "${RC}" -ne 0 ]; then
        fatalln "${MSG}"
    fi
}

myFunc() {
    echo "before verifyResult"
    verifyResult 0 "test message"
    echo "AFTER verifyResult - should print"
}

myFunc
echo "AFTER myFunc - should print"
