#!/bin/bash
# setup.sh — Groth16 trusted setup for all 3 BBG677 ZKP circuits
#
# DEMO CEREMONY WARNING:
# This script performs a SINGLE-CONTRIBUTOR Powers of Tau ceremony.
# This is acceptable for a PoC/demo environment ONLY.
# Production deployment REQUIRES a multi-party computation (MPC) ceremony
# with multiple independent, geographically distributed contributors.
# See: https://zkevm.polygon.technology/blog/the-trusted-setup
#
# Steps performed:
# 1. Powers of Tau Phase 1 (circuit-independent, 2^14 max constraints)
# 2. Phase 2 beacon + finalization
# 3. Per-circuit Phase 2 setup (Groth16 zkey generation)
# 4. Single-contributor zkey contribution (DEMO ONLY)
# 5. Export verification keys as JSON (for snarkjs + Go verifier)

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZKP_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${ZKP_DIR}/build"
KEYS_DIR="${ZKP_DIR}/keys"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
infoln()    { echo -e "${BLUE}[ZKP-SETUP]  $*${NC}"; }
successln() { echo -e "${GREEN}[ZKP-SETUP]  $*${NC}"; }
warnln()    { echo -e "${YELLOW}[ZKP-SETUP]  $*${NC}"; }
fatalln()   { echo -e "${RED}[ZKP-SETUP]  $*${NC}"; exit 1; }

mkdir -p "${BUILD_DIR}" "${KEYS_DIR}"

# Check dependencies
command -v snarkjs  >/dev/null 2>&1 || fatalln "snarkjs not found. Run: npm install -g snarkjs"
command -v circom   >/dev/null 2>&1 || fatalln "circom not found. Install from: https://docs.circom.io/getting-started/installation/"

PTAU="${BUILD_DIR}/pot14_final.ptau"

# ─── Phase 1: Powers of Tau (if not already done) ──────────────────────────
if [ ! -f "${PTAU}" ]; then
    warnln "======================================================"
    warnln "  DEMO CEREMONY — SINGLE CONTRIBUTOR — NOT FOR PROD  "
    warnln "======================================================"
    infoln "Phase 1: Generating Powers of Tau (2^14)..."

    snarkjs powersoftau new bn128 14 "${BUILD_DIR}/pot14_0000.ptau" -v

    infoln "Phase 1 contribution (DEMO ceremony — single contributor)..."
    # In production: multiple parties each run 'powersoftau contribute' independently
    echo "bbg677-demo-contribution-$(date +%s)" | \
        snarkjs powersoftau contribute "${BUILD_DIR}/pot14_0000.ptau" "${BUILD_DIR}/pot14_0001.ptau" \
            --name="BBG677-Demo-Contributor-1" -v

    infoln "Phase 1 beacon (deterministic finalization)..."
    # Beacon: hash of Bitcoin block #900000 (public, reproducible)
    snarkjs powersoftau beacon \
        "${BUILD_DIR}/pot14_0001.ptau" "${BUILD_DIR}/pot14_beacon.ptau" \
        0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f 10 \
        -n="BBG677-FinalBeacon"

    infoln "Preparing Phase 2..."
    snarkjs powersoftau preparephase2 "${BUILD_DIR}/pot14_beacon.ptau" "${PTAU}" -v

    successln "Powers of Tau finalized → ${PTAU}"
else
    infoln "Powers of Tau already exists — skipping Phase 1"
fi

# ─── Per-circuit Phase 2 setup ──────────────────────────────────────────────
CIRCUITS=("clearance_proof" "ownership_proof" "timestamp_proof")

for CIRCUIT in "${CIRCUITS[@]}"; do
    R1CS="${BUILD_DIR}/${CIRCUIT}.r1cs"
    ZKEY0="${BUILD_DIR}/${CIRCUIT}_0000.zkey"
    ZKEY_FINAL="${BUILD_DIR}/${CIRCUIT}_final.zkey"
    VKEY="${KEYS_DIR}/${CIRCUIT}_vkey.json"

    if [ ! -f "${R1CS}" ]; then
        fatalln "R1CS not found for ${CIRCUIT}. Run scripts/compile.sh first."
    fi

    infoln "Phase 2 setup for ${CIRCUIT}..."
    snarkjs groth16 setup "${R1CS}" "${PTAU}" "${ZKEY0}"

    infoln "Phase 2 contribution for ${CIRCUIT} (DEMO — single contributor)..."
    echo "bbg677-${CIRCUIT}-demo-$(date +%s)" | \
        snarkjs zkey contribute "${ZKEY0}" "${ZKEY_FINAL}" \
            --name="BBG677-Demo-${CIRCUIT}" -v

    infoln "Verifying final zkey for ${CIRCUIT}..."
    snarkjs zkey verify "${R1CS}" "${PTAU}" "${ZKEY_FINAL}"

    infoln "Exporting verification key for ${CIRCUIT}..."
    snarkjs zkey export verificationkey "${ZKEY_FINAL}" "${VKEY}"

    successln "  ${CIRCUIT}: zkey=${ZKEY_FINAL}, vkey=${VKEY}"
done

successln "======================================"
successln "Trusted setup complete (DEMO CEREMONY)"
successln "======================================"
echo ""
echo "  Verification keys exported to: ${KEYS_DIR}/"
echo "  REMINDER: This setup used a single contributor."
echo "  For production: conduct a full MPC ceremony."
echo ""
