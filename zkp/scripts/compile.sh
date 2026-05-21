#!/bin/bash
# compile.sh — Compile all Circom 2.1 circuits to R1CS + WASM
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZKP_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
CIRCUITS_DIR="${ZKP_DIR}/circuits"
BUILD_DIR="${ZKP_DIR}/build"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'
infoln()    { echo -e "${BLUE}[COMPILE] $*${NC}"; }
successln() { echo -e "${GREEN}[COMPILE] $*${NC}"; }
fatalln()   { echo -e "${RED}[COMPILE] $*${NC}"; exit 1; }

command -v circom >/dev/null 2>&1 || fatalln "circom not found"

mkdir -p "${BUILD_DIR}"

# Install circomlib if not present
if [ ! -d "${ZKP_DIR}/node_modules/circomlib" ]; then
    infoln "Installing npm dependencies (circomlib)..."
    cd "${ZKP_DIR}" && npm install
fi

CIRCUITS=("clearance_proof" "ownership_proof" "timestamp_proof")

for CIRCUIT in "${CIRCUITS[@]}"; do
    SRC="${CIRCUITS_DIR}/${CIRCUIT}.circom"
    if [ ! -f "${SRC}" ]; then
        fatalln "Circuit source not found: ${SRC}"
    fi

    infoln "Compiling ${CIRCUIT}..."
    circom "${SRC}" \
        --r1cs \
        --wasm \
        --sym \
        --output "${BUILD_DIR}" \
        --O2 \
        -l "${ZKP_DIR}/node_modules"

    # Report constraint count
    CONSTRAINTS=$(snarkjs r1cs info "${BUILD_DIR}/${CIRCUIT}.r1cs" 2>&1 | grep "Constraints" | awk '{print $NF}')
    successln "${CIRCUIT}: ${CONSTRAINTS} constraints → ${BUILD_DIR}/${CIRCUIT}.r1cs"
done

successln "All circuits compiled to ${BUILD_DIR}/"
