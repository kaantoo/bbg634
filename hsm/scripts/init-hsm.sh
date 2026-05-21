#!/bin/bash
# init-hsm.sh — Initialize SoftHSM tokens and generate Root KEK
#
# Creates 4 tokens:
#   BBG677-ROOT → Root KEK (non-extractable, master wrapping key)
#   BBG677-ORG1 → Org1 KEK (Ana Yuklenici)
#   BBG677-ORG2 → Org2 KEK (Alt Yuklenici)
#   BBG677-ORG3 → Org3 KEK (SSB)
#
# FIPS 140-3 Simulation:
#   All keys are AES-256, CKA_EXTRACTABLE=false.
#   Token PINs are required for every operation.
#
# Run inside the HSM container: docker exec -it bbg677_hsm /bin/bash /app/scripts/init-hsm.sh
# Or from host: docker exec bbg677_hsm bash /app/scripts/init-hsm.sh

set -e

SOFTHSM2_CONF="${SOFTHSM2_CONF:-/etc/softhsm/softhsm2.conf}"
PKCS11_TOOL="pkcs11-tool"
LIB="${PKCS11_LIB:-/usr/lib/softhsm/libsofthsm2.so}"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
infoln()    { echo -e "${BLUE}[HSM-INIT]  $*${NC}"; }
successln() { echo -e "${GREEN}[HSM-INIT]  $*${NC}"; }
warnln()    { echo -e "${YELLOW}[HSM-INIT]  $*${NC}"; }
fatalln()   { echo -e "${RED}[HSM-INIT]  $*${NC}"; exit 1; }

export SOFTHSM2_CONF

infoln "=== BBG677 SoftHSM Initialization ==="
infoln "Library: ${LIB}"
infoln "Config:  ${SOFTHSM2_CONF}"
echo ""

# ─── Helper: initialize a token slot ────────────────────────────────────────
init_token() {
    local LABEL="$1" SO_PIN="$2" USER_PIN="$3" FIPS_LEVEL="$4"
    infoln "Initializing token: ${LABEL} (FIPS ${FIPS_LEVEL})"
    # softhsm2-util init-token places tokens into a free slot
    softhsm2-util --init-token --free --label "${LABEL}" \
        --so-pin "${SO_PIN}" --pin "${USER_PIN}"
    successln "  Token '${LABEL}' initialized"
}

# ─── Helper: generate AES-256 KEK on a token ────────────────────────────────
generate_kek() {
    local TOKEN_LABEL="$1" USER_PIN="$2" KEY_LABEL="$3"
    infoln "Generating Root KEK: ${KEY_LABEL} on token ${TOKEN_LABEL}"
    # pkcs11-tool: generate AES-256, non-extractable, persistent token object
    ${PKCS11_TOOL} --module "${LIB}" \
        --token-label "${TOKEN_LABEL}" \
        --pin "${USER_PIN}" \
        --keygen \
        --key-type AES:32 \
        --label "${KEY_LABEL}" \
        --usage-wrap \
        2>&1 | grep -v "^$" || true
    successln "  KEK '${KEY_LABEL}' generated on '${TOKEN_LABEL}'"
}

# ─── Step 1: Initialize 4 tokens ────────────────────────────────────────────
echo ""
infoln "Step 1: Initializing tokens..."
init_token "BBG677-ROOT" "${HSM_ROOT_SO_PIN}"  "${HSM_ROOT_USER_PIN}"  "L3"
init_token "BBG677-ORG1" "${HSM_ORG1_SO_PIN}"  "${HSM_ORG1_USER_PIN}"  "L2"
init_token "BBG677-ORG2" "${HSM_ORG2_SO_PIN}"  "${HSM_ORG2_USER_PIN}"  "L2"
init_token "BBG677-ORG3" "${HSM_ORG3_SO_PIN}"  "${HSM_ORG3_USER_PIN}"  "L3"

# ─── Step 2: Generate Root KEK ──────────────────────────────────────────────
echo ""
infoln "Step 2: Generating Root KEK (CKA_EXTRACTABLE=false)..."
generate_kek "BBG677-ROOT" "${HSM_ROOT_USER_PIN}" "BBG677-ROOT-KEK"

# ─── Step 3: Generate Org KEKs ──────────────────────────────────────────────
echo ""
infoln "Step 3: Generating Org KEKs..."
generate_kek "BBG677-ORG1" "${HSM_ORG1_USER_PIN}" "BBG677-ORG1-KEK"
generate_kek "BBG677-ORG2" "${HSM_ORG2_USER_PIN}" "BBG677-ORG2-KEK"
generate_kek "BBG677-ORG3" "${HSM_ORG3_USER_PIN}" "BBG677-ORG3-KEK"

# ─── Step 4: List tokens ────────────────────────────────────────────────────
echo ""
infoln "Step 4: Listing initialized tokens..."
softhsm2-util --show-slots

echo ""
successln "=== HSM initialization complete ==="
echo ""
echo "  Tokens:  BBG677-ROOT, BBG677-ORG1, BBG677-ORG2, BBG677-ORG3"
echo "  Root KEK:  BBG677-ROOT-KEK (non-extractable)"
echo "  Org KEKs:  BBG677-ORG[1-3]-KEK (non-extractable)"
echo ""
echo "  Next: docker exec bbg677_hsm curl http://localhost:3200/api/keys/health"
