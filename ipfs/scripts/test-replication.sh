#!/usr/bin/env bash
# BBG677 Phase 2 — IPFS Replication & Pinning Test Suite
# Run after init-ipfs.sh has wired up the peer connections.
# NOTE: chmod +x scripts/test-replication.sh before running.
set -uo pipefail

# ── Colour helpers ─────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

log()   { echo -e "${CYAN}[$(date '+%H:%M:%S')]${RESET} $*"; }
title() { echo -e "\n${BOLD}${CYAN}═══ $* ═══${RESET}"; }

PASS_COUNT=0
FAIL_COUNT=0

pass() { echo -e "  ${GREEN}[PASS]${RESET} $*"; (( PASS_COUNT++ )); }
fail() { echo -e "  ${RED}[FAIL]${RESET} $*"; (( FAIL_COUNT++ )); }
skip() { echo -e "  ${YELLOW}[SKIP]${RESET} $*"; }

# ── Config ─────────────────────────────────────────────────────────────────────
NODES=(ipfs0 ipfs1 ipfs2)
API_PORTS=(5001 5101 5201)
LOG_FILE="$(dirname "$0")/../logs/test-replication.log"
TMP_FILE="/tmp/bbg677-test-content.txt"
RETRIEVE_TIMEOUT=60   # seconds to wait for content to propagate

mkdir -p "$(dirname "$LOG_FILE")"
exec > >(tee -a "$LOG_FILE") 2>&1

title "BBG677 IPFS Replication Test — $(date)"
echo ""

# ─────────────────────────────────────────────────────────────────────────────
# Pre-flight: verify all containers are up
# ─────────────────────────────────────────────────────────────────────────────
for node in "${NODES[@]}"; do
    if ! docker inspect --format '{{.State.Running}}' "$node" 2>/dev/null | grep -q true; then
        echo -e "${RED}[ERROR]${RESET} Container ${node} is not running. Aborting."
        exit 1
    fi
done
log "All containers running — starting tests."

# ─────────────────────────────────────────────────────────────────────────────
# TEST 1 — Add test file to ipfs0 and verify CID is returned
# ─────────────────────────────────────────────────────────────────────────────
title "Test 1: Add test file to ipfs0"
echo "BBG677 PRIVATE SWARM TEST $(date)" > "$TMP_FILE"
ORIGINAL_CONTENT=$(cat "$TMP_FILE")
ORIGINAL_HASH=$(echo -n "$ORIGINAL_CONTENT" | sha256sum | awk '{print $1}')

log "Test content: ${ORIGINAL_CONTENT}"
log "SHA-256 of original: ${ORIGINAL_HASH}"

docker cp "$TMP_FILE" ipfs0:/tmp/test-content.txt

CID=$(docker exec ipfs0 ipfs add -Q /tmp/test-content.txt 2>/dev/null)
if [[ -n "$CID" && "$CID" =~ ^Qm|^bafy ]]; then
    pass "Test 1: File added to ipfs0. CID=${CID}"
else
    fail "Test 1: No valid CID returned. Got: '${CID}'"
    echo -e "\n${RED}Cannot continue without a valid CID. Aborting.${RESET}"
    exit 1
fi

# ─────────────────────────────────────────────────────────────────────────────
# TEST 2 — Pin CID on ipfs1
# ─────────────────────────────────────────────────────────────────────────────
title "Test 2: Pin CID on ipfs1"
log "Running: docker exec ipfs1 ipfs pin add ${CID}"
if docker exec ipfs1 ipfs pin add "$CID" 2>&1 | grep -q "pinned"; then
    pass "Test 2: CID pinned on ipfs1"
else
    # pin add exits 0 even on timeout sometimes; check pin ls
    if docker exec ipfs1 ipfs pin ls --type=recursive 2>/dev/null | grep -q "$CID"; then
        pass "Test 2: CID confirmed in ipfs1 pin list"
    else
        fail "Test 2: Failed to pin CID on ipfs1"
    fi
fi

# ─────────────────────────────────────────────────────────────────────────────
# TEST 3 — Pin CID on ipfs2
# ─────────────────────────────────────────────────────────────────────────────
title "Test 3: Pin CID on ipfs2"
log "Running: docker exec ipfs2 ipfs pin add ${CID}"
if docker exec ipfs2 ipfs pin add "$CID" 2>&1 | grep -q "pinned"; then
    pass "Test 3: CID pinned on ipfs2"
else
    if docker exec ipfs2 ipfs pin ls --type=recursive 2>/dev/null | grep -q "$CID"; then
        pass "Test 3: CID confirmed in ipfs2 pin list"
    else
        fail "Test 3: Failed to pin CID on ipfs2"
    fi
fi

# ─────────────────────────────────────────────────────────────────────────────
# TEST 4 — Retrieve content from ipfs1
# ─────────────────────────────────────────────────────────────────────────────
title "Test 4: Retrieve from ipfs1"
RETRIEVED_1=$(docker exec ipfs1 ipfs cat "$CID" 2>/dev/null || true)
if [[ "$RETRIEVED_1" == "$ORIGINAL_CONTENT" ]]; then
    pass "Test 4: Content retrieved from ipfs1 matches original"
elif [[ -n "$RETRIEVED_1" ]]; then
    fail "Test 4: Content from ipfs1 does not match original"
    log "  Expected: ${ORIGINAL_CONTENT}"
    log "  Got     : ${RETRIEVED_1}"
else
    fail "Test 4: No content returned from ipfs1"
fi

# ─────────────────────────────────────────────────────────────────────────────
# TEST 5 — Retrieve content from ipfs2
# ─────────────────────────────────────────────────────────────────────────────
title "Test 5: Retrieve from ipfs2"
RETRIEVED_2=$(docker exec ipfs2 ipfs cat "$CID" 2>/dev/null || true)
if [[ "$RETRIEVED_2" == "$ORIGINAL_CONTENT" ]]; then
    pass "Test 5: Content retrieved from ipfs2 matches original"
elif [[ -n "$RETRIEVED_2" ]]; then
    fail "Test 5: Content from ipfs2 does not match original"
    log "  Expected: ${ORIGINAL_CONTENT}"
    log "  Got     : ${RETRIEVED_2}"
else
    fail "Test 5: No content returned from ipfs2"
fi

# ─────────────────────────────────────────────────────────────────────────────
# TEST 6 — Verify SHA-256 hash of retrieved content
# ─────────────────────────────────────────────────────────────────────────────
title "Test 6: SHA-256 hash integrity check"
HASH_1=$(echo -n "$RETRIEVED_1" | sha256sum | awk '{print $1}')
HASH_2=$(echo -n "$RETRIEVED_2" | sha256sum | awk '{print $1}')

log "Original SHA-256 : ${ORIGINAL_HASH}"
log "ipfs1    SHA-256 : ${HASH_1}"
log "ipfs2    SHA-256 : ${HASH_2}"

if [[ "$HASH_1" == "$ORIGINAL_HASH" && "$HASH_2" == "$ORIGINAL_HASH" ]]; then
    pass "Test 6: SHA-256 hashes match on all retrieval paths"
elif [[ "$HASH_1" == "$ORIGINAL_HASH" ]]; then
    pass "Test 6a: ipfs1 hash matches"
    fail "Test 6b: ipfs2 hash mismatch (${HASH_2} vs ${ORIGINAL_HASH})"
elif [[ "$HASH_2" == "$ORIGINAL_HASH" ]]; then
    fail "Test 6a: ipfs1 hash mismatch (${HASH_1} vs ${ORIGINAL_HASH})"
    pass "Test 6b: ipfs2 hash matches"
else
    fail "Test 6: Hash mismatch on both nodes"
fi

# ─────────────────────────────────────────────────────────────────────────────
# TEST 7 — Verify CID appears in pin list on all nodes
# ─────────────────────────────────────────────────────────────────────────────
title "Test 7: Verify CID in pin list on all nodes"
for node in "${NODES[@]}"; do
    if docker exec "$node" ipfs pin ls --type=recursive 2>/dev/null | grep -q "$CID"; then
        pass "Test 7 [${node}]: CID ${CID} is in recursive pin list"
    else
        fail "Test 7 [${node}]: CID ${CID} NOT found in pin list"
    fi
done

# ─────────────────────────────────────────────────────────────────────────────
# TEST 8 — Simulate ipfs0 failure; verify ipfs1 still serves the CID
# ─────────────────────────────────────────────────────────────────────────────
title "Test 8: Simulate ipfs0 failure"
log "Stopping ipfs0..."
docker stop ipfs0 >/dev/null 2>&1
sleep 5

log "Verifying ipfs1 still serves CID after ipfs0 stopped..."
RETRIEVED_FAILOVER=$(docker exec ipfs1 ipfs cat "$CID" 2>/dev/null || true)
if [[ "$RETRIEVED_FAILOVER" == "$ORIGINAL_CONTENT" ]]; then
    pass "Test 8: ipfs1 served content correctly while ipfs0 was down"
else
    fail "Test 8: ipfs1 failed to serve content while ipfs0 was down"
    log "  Got: '${RETRIEVED_FAILOVER}'"
fi

log "Verifying ipfs2 still serves CID after ipfs0 stopped..."
RETRIEVED_FAILOVER2=$(docker exec ipfs2 ipfs cat "$CID" 2>/dev/null || true)
if [[ "$RETRIEVED_FAILOVER2" == "$ORIGINAL_CONTENT" ]]; then
    pass "Test 8b: ipfs2 served content correctly while ipfs0 was down"
else
    fail "Test 8b: ipfs2 failed to serve content while ipfs0 was down"
fi

# ─────────────────────────────────────────────────────────────────────────────
# TEST 9 — Restart ipfs0, verify it re-syncs (re-pins) the CID
# ─────────────────────────────────────────────────────────────────────────────
title "Test 9: Restart ipfs0 and verify re-sync"
log "Starting ipfs0..."
docker start ipfs0 >/dev/null 2>&1

# Wait for ipfs0 API to be ready
elapsed=0
ready=false
while (( elapsed < RETRIEVE_TIMEOUT )); do
    if curl -sf "http://localhost:5001/api/v0/id" -o /dev/null; then
        ready=true
        break
    fi
    sleep 5
    (( elapsed += 5 ))
done

if ! $ready; then
    fail "Test 9: ipfs0 did not restart within ${RETRIEVE_TIMEOUT}s"
else
    log "ipfs0 API ready after ${elapsed}s"
    # Re-pin the CID (simulating a cluster reconciliation)
    if docker exec ipfs0 ipfs pin add "$CID" 2>&1 | grep -q "pinned\|already"; then
        pass "Test 9: ipfs0 restarted and re-pinned the CID successfully"
    elif docker exec ipfs0 ipfs pin ls --type=recursive 2>/dev/null | grep -q "$CID"; then
        pass "Test 9: ipfs0 restarted and CID is already in pin list"
    else
        fail "Test 9: ipfs0 restarted but could not re-pin the CID"
    fi
fi

# ─────────────────────────────────────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────────────────────────────────────
title "Test Summary"
TOTAL=$(( PASS_COUNT + FAIL_COUNT ))
echo ""
echo -e "  Tests run   : ${TOTAL}"
echo -e "  ${GREEN}Passed${RESET}      : ${PASS_COUNT}"
echo -e "  ${RED}Failed${RESET}      : ${FAIL_COUNT}"
echo -e "  CID tested  : ${CID}"
echo ""

if (( FAIL_COUNT == 0 )); then
    echo -e "${GREEN}${BOLD}ALL TESTS PASSED${RESET}"
    exit 0
else
    echo -e "${RED}${BOLD}${FAIL_COUNT} TEST(S) FAILED${RESET} — see ${LOG_FILE}"
    exit 1
fi
