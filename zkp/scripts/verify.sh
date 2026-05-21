#!/bin/bash
# verify.sh <circuit_name>
# Verifies the most recently generated proof for the given circuit.
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZKP_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${ZKP_DIR}/build"
KEYS_DIR="${ZKP_DIR}/keys"

CIRCUIT="${1:-clearance_proof}"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'
successln() { echo -e "${GREEN}[VERIFY] $*${NC}"; }
fatalln()   { echo -e "${RED}[VERIFY] $*${NC}"; exit 1; }

VKEY="${KEYS_DIR}/${CIRCUIT}_vkey.json"
PROOF="${BUILD_DIR}/proofs/${CIRCUIT}_proof.json"
PUBLIC="${BUILD_DIR}/proofs/${CIRCUIT}_public.json"

[ -f "${VKEY}" ]  || fatalln "Verification key not found: ${VKEY}"
[ -f "${PROOF}" ] || fatalln "Proof not found: ${PROOF} — run scripts/prove.sh first"
[ -f "${PUBLIC}" ] || fatalln "Public signals not found: ${PUBLIC}"

snarkjs groth16 verify "${VKEY}" "${PUBLIC}" "${PROOF}"
successln "${CIRCUIT}: PROOF VALID"
