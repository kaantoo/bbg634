#!/bin/bash
# export_verifier.sh — Export snarkjs verifying keys to Go-readable JSON
# Also generates Solidity verifiers (for reference/audit, not used in Fabric PoC)
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZKP_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${ZKP_DIR}/build"
KEYS_DIR="${ZKP_DIR}/keys"
GO_KEYS_DIR="${ZKP_DIR}/go-verifier/keys"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; NC='\033[0m'
infoln()    { echo -e "${BLUE}[EXPORT] $*${NC}"; }
successln() { echo -e "${GREEN}[EXPORT] $*${NC}"; }

mkdir -p "${GO_KEYS_DIR}"

CIRCUITS=("clearance_proof" "ownership_proof" "timestamp_proof")

for CIRCUIT in "${CIRCUITS[@]}"; do
    VKEY="${KEYS_DIR}/${CIRCUIT}_vkey.json"
    ZKEY="${BUILD_DIR}/${CIRCUIT}_final.zkey"

    [ -f "${VKEY}" ] || { infoln "Skipping ${CIRCUIT} — vkey not found (run setup.sh)"; continue; }

    # Copy vkey to go-verifier/keys/ for go:embed
    cp "${VKEY}" "${GO_KEYS_DIR}/${CIRCUIT}_vkey.json"
    infoln "Copied vkey: ${GO_KEYS_DIR}/${CIRCUIT}_vkey.json"

    # Also export Solidity verifier (for audit trail / reference)
    SOL_OUT="${ZKP_DIR}/build/solidity/${CIRCUIT}Verifier.sol"
    mkdir -p "${ZKP_DIR}/build/solidity"
    snarkjs zkey export solidityverifier "${ZKEY}" "${SOL_OUT}" 2>/dev/null || true
    infoln "Solidity verifier (reference): ${SOL_OUT}"
done

successln "Export complete. Go verifier keys in: ${GO_KEYS_DIR}/"
echo "Next: cd go-verifier && go test ./..."
