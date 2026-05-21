#!/bin/bash
# Common helpers: color output, API calls, PASS/FAIL tracking
# BBG677 — Rapor Bölüm 6.2 ortak kütüphane
# Not: Bu dosya source ile yüklenir; set -e içermez.

API_URL="${API_URL:-http://localhost:4000}"
STATE_FILE="${STATE_DIR:-$(dirname "$0")/../results}/test-state.json"

# Colors
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

PASS_COUNT=0; FAIL_COUNT=0

pass() { echo -e "${GREEN}[PASS]${NC} $*"; PASS_COUNT=$((PASS_COUNT+1)); }
fail() { echo -e "${RED}[FAIL]${NC} $*"; FAIL_COUNT=$((FAIL_COUNT+1)); }
info() { echo -e "${BLUE}[INFO]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
step() { echo -e "\n${CYAN}${BOLD}▶ $*${NC}"; }
section() { echo -e "\n${BOLD}━━━ $* ━━━${NC}"; }

# Build X-Identity header value
identity_header() {
  local MSP=$1 USER=$2 CLEARANCE=$3
  echo "{\"mspId\":\"${MSP}\",\"userId\":\"${USER}\",\"clearance\":\"${CLEARANCE}\"}"
}

# POST JSON to API — returns response body
api_post() {
  local URL=$1 BODY=$2 IDENTITY=$3
  if [ -n "$IDENTITY" ]; then
    curl -sf -X POST "${API_URL}${URL}" \
      -H "Content-Type: application/json" \
      -H "X-Identity: ${IDENTITY}" \
      -d "${BODY}" 2>/dev/null
  else
    curl -sf -X POST "${API_URL}${URL}" \
      -H "Content-Type: application/json" \
      -d "${BODY}" 2>/dev/null
  fi
}

# GET from API — returns response body
api_get() {
  local URL=$1 IDENTITY=$2
  curl -sf -X GET "${API_URL}${URL}" \
    -H "X-Identity: ${IDENTITY}" 2>/dev/null
}

# GET — returns HTTP status code only
api_get_status() {
  local URL=$1 IDENTITY=$2
  curl -s -o /dev/null -w "%{http_code}" -X GET "${API_URL}${URL}" \
    -H "X-Identity: ${IDENTITY}" 2>/dev/null
}

# POST — returns HTTP status code only
api_post_status() {
  local URL=$1 BODY=$2 IDENTITY=$3
  curl -s -o /dev/null -w "%{http_code}" -X POST "${API_URL}${URL}" \
    -H "Content-Type: application/json" \
    -H "X-Identity: ${IDENTITY}" \
    -d "${BODY}" 2>/dev/null
}

# Upload file via multipart
api_upload_file() {
  local FILE_PATH=$1 CLASS_LEVEL=$2 OWNER_ID=$3 IDENTITY=$4
  curl -sf -X POST "${API_URL}/api/files/upload" \
    -H "X-Identity: ${IDENTITY}" \
    -F "file=@${FILE_PATH}" \
    -F "classLevel=${CLASS_LEVEL}" \
    -F "ownerID=${OWNER_ID}" 2>/dev/null
}

# Extract JSON field value (simple grep-based, no jq dependency)
json_field() {
  local JSON=$1 FIELD=$2
  echo "${JSON}" | grep -o "\"${FIELD}\":\"[^\"]*\"" | head -1 | cut -d'"' -f4
}

json_bool() {
  local JSON=$1 FIELD=$2
  echo "${JSON}" | grep -o "\"${FIELD}\":[a-z]*" | head -1 | cut -d':' -f2
}

# Save/load test state
state_set() {
  local KEY=$1 VAL=$2
  mkdir -p "$(dirname "${STATE_FILE}")"
  if [ -f "${STATE_FILE}" ]; then
    local CURRENT
    CURRENT=$(cat "${STATE_FILE}")
    # Try to replace existing key
    local UPDATED
    UPDATED=$(echo "${CURRENT}" | sed "s|\"${KEY}\":\"[^\"]*\"|\"${KEY}\":\"${VAL}\"|")
    if [ "${UPDATED}" = "${CURRENT}" ]; then
      # Key not found — insert before closing brace
      UPDATED=$(echo "${CURRENT}" | sed 's|}$|,"'"${KEY}"'":"'"${VAL}"'"}|')
    fi
    echo "${UPDATED}" > "${STATE_FILE}"
  else
    echo "{\"${KEY}\":\"${VAL}\"}" > "${STATE_FILE}"
  fi
}

state_get() {
  local KEY=$1
  if [ -f "${STATE_FILE}" ]; then
    json_field "$(cat "${STATE_FILE}")" "${KEY}"
  fi
}

# Print test summary — returns 0 if all passed, 1 if any failed
print_summary() {
  local TOTAL=$((PASS_COUNT + FAIL_COUNT))
  echo ""
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  echo -e "${BOLD}Test Özeti: ${TOTAL} test${NC}"
  echo -e "  ${GREEN}PASS: ${PASS_COUNT}${NC}"
  echo -e "  ${RED}FAIL: ${FAIL_COUNT}${NC}"
  echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  [ "${FAIL_COUNT}" -eq 0 ] && return 0 || return 1
}

# Check backend is reachable — exits with error if not
check_backend() {
  local STATUS
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" "${API_URL}/health" 2>/dev/null)
  if [ "${STATUS}" != "200" ]; then
    echo -e "${RED}[ERROR] Backend not reachable at ${API_URL} (HTTP ${STATUS})${NC}"
    echo "       Start the backend: cd backend && node src/server.js"
    exit 1
  fi
  info "Backend reachable at ${API_URL}"
}
