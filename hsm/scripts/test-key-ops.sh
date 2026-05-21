#!/bin/bash
# test-key-ops.sh — Test DEK generate/unwrap round-trip via KMIP API
set -e

API="${HSM_API_URL:-http://localhost:3200}"
FILE_ID="test-file-$(date +%s)"
ORG="org1"

RED='\033[0;31m'; GREEN='\033[0;32m'; NC='\033[0m'
PASS() { echo -e "${GREEN}[PASS]${NC} $*"; }
FAIL() { echo -e "${RED}[FAIL]${NC} $*"; exit 1; }

echo ""
echo "=== BBG677 HSM Key Operation Tests ==="
echo ""

# Test 1: Health check
echo "Test 1: HSM health..."
STATUS=$(curl -sf "${API}/api/keys/health" | grep -o '"status":"[^"]*"' | cut -d'"' -f4)
[ "${STATUS}" = "healthy" ] && PASS "HSM healthy" || FAIL "HSM not healthy: ${STATUS}"

# Test 2: Generate DEK
echo "Test 2: Generate DEK for fileID=${FILE_ID}..."
RESPONSE=$(curl -sf -X POST "${API}/api/keys/dek/generate" \
    -H "Content-Type: application/json" \
    -d "{\"orgName\":\"${ORG}\",\"fileID\":\"${FILE_ID}\",\"classLevel\":3}")
WRAPPED_DEK=$(echo "${RESPONSE}" | grep -o '"wrappedDEK":"[^"]*"' | cut -d'"' -f4)
[ -n "${WRAPPED_DEK}" ] && PASS "DEK generated (${#WRAPPED_DEK} chars base64)" || FAIL "DEK generation failed: ${RESPONSE}"

# Test 3: Unwrap DEK
echo "Test 3: Unwrap DEK..."
UNWRAP=$(curl -sf -X POST "${API}/api/keys/dek/unwrap" \
    -H "Content-Type: application/json" \
    -d "{\"orgName\":\"${ORG}\",\"fileID\":\"${FILE_ID}\",\"wrappedDEK\":\"${WRAPPED_DEK}\"}")
DEK_HEX=$(echo "${UNWRAP}" | grep -o '"dekHex":"[^"]*"' | cut -d'"' -f4)
[ "${#DEK_HEX}" -eq 64 ] && PASS "DEK unwrapped (32 bytes / 64 hex chars)" || FAIL "Unexpected DEK length: ${#DEK_HEX}"

# Test 4: Hierarchy info
echo "Test 4: Key hierarchy endpoint..."
HIERARCHY=$(curl -sf "${API}/api/keys/hierarchy")
echo "${HIERARCHY}" | grep -q "AES-256" && PASS "Hierarchy info returned" || FAIL "Hierarchy endpoint failed"

echo ""
echo "=== All HSM tests passed ==="
