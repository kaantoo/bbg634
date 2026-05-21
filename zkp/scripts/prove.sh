#!/bin/bash
# prove.sh <circuit_name> <input_json>
# Generates a Groth16 proof for the given circuit and input.
#
# Usage:
#   ./prove.sh clearance_proof '{"userClearance":"3","userNonce":"12345","requiredLevel":"3"}'
#   ./prove.sh ownership_proof '{"contentHash":"...","randomness":"...","commitment":"..."}'
#   ./prove.sh timestamp_proof '{"documentTimestamp":"1700000000","startDate":"...","endDate":"..."}'
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZKP_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${ZKP_DIR}/build"
KEYS_DIR="${ZKP_DIR}/keys"

CIRCUIT="${1:-clearance_proof}"
INPUT_JSON="${2:-}"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'
infoln()    { echo -e "${BLUE}[PROVE] $*${NC}"; }
successln() { echo -e "${GREEN}[PROVE] $*${NC}"; }
fatalln()   { echo -e "${RED}[PROVE] $*${NC}"; exit 1; }

ZKEY="${BUILD_DIR}/${CIRCUIT}_final.zkey"
WASM="${BUILD_DIR}/${CIRCUIT}_js/${CIRCUIT}.wasm"
PROOF_DIR="${BUILD_DIR}/proofs"

[ -f "${ZKEY}" ] || fatalln "zkey not found: ${ZKEY} — run scripts/setup.sh first"
[ -f "${WASM}" ] || fatalln "wasm not found: ${WASM} — run scripts/compile.sh first"

mkdir -p "${PROOF_DIR}"

INPUT_FILE="${PROOF_DIR}/${CIRCUIT}_input.json"
WITNESS_FILE="${PROOF_DIR}/${CIRCUIT}_witness.wtns"
PROOF_FILE="${PROOF_DIR}/${CIRCUIT}_proof.json"
PUBLIC_FILE="${PROOF_DIR}/${CIRCUIT}_public.json"

# Write input JSON
if [ -n "${INPUT_JSON}" ]; then
    echo "${INPUT_JSON}" > "${INPUT_FILE}"
else
    fatalln "Input JSON required as second argument"
fi

infoln "Generating witness for ${CIRCUIT}..."
node "${BUILD_DIR}/${CIRCUIT}_js/generate_witness.js" \
    "${WASM}" "${INPUT_FILE}" "${WITNESS_FILE}"

infoln "Generating Groth16 proof..."
snarkjs groth16 prove "${ZKEY}" "${WITNESS_FILE}" "${PROOF_FILE}" "${PUBLIC_FILE}"

successln "Proof: ${PROOF_FILE}"
successln "Public: ${PUBLIC_FILE}"

# Print proof summary
echo ""
echo "Public signals:"
cat "${PUBLIC_FILE}"
echo ""
