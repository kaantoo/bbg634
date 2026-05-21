#!/bin/bash
# health-check.sh — BBG677 network health check script
#
# Checks:
#   1. Docker container status for all expected containers
#   2. Peer connectivity (peer node status)
#   3. Joined channels for each peer
#   4. CouchDB reachability for each peer
#
# Results are logged to stdout with timestamps and also appended to
# logs/health-check.log for audit purposes.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NETWORK_DIR="${SCRIPT_DIR}"
LOG_DIR="${NETWORK_DIR}/logs"
LOG_FILE="${LOG_DIR}/health-check.log"

export FABRIC_CFG_PATH="${NETWORK_DIR}"
export PATH="${NETWORK_DIR}/../bin:${PATH}"

source "${NETWORK_DIR}/scripts/utils.sh"
source "${NETWORK_DIR}/scripts/envVar.sh"

DOMAIN="bbg677.com"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

mkdir -p "${LOG_DIR}"

# ── Tee output to log file ──────────────────────────────────────────────
exec > >(tee -a "${LOG_FILE}") 2>&1

echo ""
echo "═══════════════════════════════════════════════════════════════════"
echo "  BBG677 NETWORK HEALTH CHECK — ${TIMESTAMP}"
echo "═══════════════════════════════════════════════════════════════════"
echo ""

OVERALL_STATUS=0

# ───────────────────────────────────────────────────────────────────────
# Section 1: Docker Container Status
# ───────────────────────────────────────────────────────────────────────
echo "── 1. Container Status ─────────────────────────────────────────────"

EXPECTED_CONTAINERS=(
    "orderer.bbg677.com"
    "peer0.org1.bbg677.com"
    "peer0.org2.bbg677.com"
    "peer0.org3.bbg677.com"
    "couchdb0"
    "couchdb1"
    "couchdb2"
    "ca_orderer"
    "ca_org1"
    "ca_org2"
    "ca_org3"
)

CONTAINER_FAIL=0
for CONTAINER in "${EXPECTED_CONTAINERS[@]}"; do
    STATUS=$(docker inspect --format='{{.State.Status}}' "${CONTAINER}" 2>/dev/null || echo "not_found")
    UPTIME=""
    if [ "${STATUS}" = "running" ]; then
        UPTIME=$(docker inspect --format='{{.State.StartedAt}}' "${CONTAINER}" 2>/dev/null || echo "")
        echo -e "  ${GREEN}[RUNNING]${NC}  ${CONTAINER}  (started: ${UPTIME})"
    else
        echo -e "  ${RED}[${STATUS^^}]${NC}   ${CONTAINER}"
        CONTAINER_FAIL=$((CONTAINER_FAIL + 1))
        OVERALL_STATUS=1
    fi
done

if [ ${CONTAINER_FAIL} -eq 0 ]; then
    successln "All ${#EXPECTED_CONTAINERS[@]} containers are running."
else
    warnln "${CONTAINER_FAIL} container(s) are not running."
fi
echo ""

# ───────────────────────────────────────────────────────────────────────
# Section 2: Peer Connectivity
# ───────────────────────────────────────────────────────────────────────
echo "── 2. Peer Connectivity ────────────────────────────────────────────"

declare -A PEER_ADDRS=(
    [1]="peer0.org1.${DOMAIN}:7051"
    [2]="peer0.org2.${DOMAIN}:8051"
    [3]="peer0.org3.${DOMAIN}:9051"
)

PEER_FAIL=0
for ORG_NUM in 1 2 3; do
    setGlobals "${ORG_NUM}" 2>/dev/null

    PEER_ADDR="${PEER_ADDRS[$ORG_NUM]}"
    echo -n "  Org${ORG_NUM} (${PEER_ADDR}): "

    # Use peer node status for liveness check
    if peer node status --timeout 5s 2>/dev/null | grep -q "status:STARTED"; then
        echo -e "${GREEN}ALIVE${NC}"
    else
        echo -e "${RED}UNREACHABLE${NC}"
        PEER_FAIL=$((PEER_FAIL + 1))
        OVERALL_STATUS=1
    fi
done

if [ ${PEER_FAIL} -eq 0 ]; then
    successln "All 3 peers are reachable."
else
    warnln "${PEER_FAIL} peer(s) are unreachable."
fi
echo ""

# ───────────────────────────────────────────────────────────────────────
# Section 3: Joined Channels per Peer
# ───────────────────────────────────────────────────────────────────────
echo "── 3. Channel Membership ───────────────────────────────────────────"

# Expected channel memberships
declare -A EXPECTED_CHANNELS=(
    [1]="ch-restricted ch-confidential ch-secret ch-topsecret"
    [2]="ch-confidential ch-secret ch-topsecret"
    [3]="ch-secret ch-topsecret"
)

CHANNEL_FAIL=0
for ORG_NUM in 1 2 3; do
    setGlobals "${ORG_NUM}" 2>/dev/null

    echo "  Org${ORG_NUM}:"
    local JOINED_RAW
    JOINED_RAW=$(peer channel list 2>/dev/null || echo "")
    JOINED_CHANNELS=$(echo "${JOINED_RAW}" | grep -v "^Channels peers" | tr '\n' ' ' | xargs)

    # Check each expected channel
    for EXPECTED_CH in ${EXPECTED_CHANNELS[$ORG_NUM]}; do
        if echo "${JOINED_CHANNELS}" | grep -qw "${EXPECTED_CH}"; then
            echo -e "    ${GREEN}[JOINED]${NC}  ${EXPECTED_CH}"
        else
            echo -e "    ${RED}[MISSING]${NC} ${EXPECTED_CH}"
            CHANNEL_FAIL=$((CHANNEL_FAIL + 1))
            OVERALL_STATUS=1
        fi
    done
done

if [ ${CHANNEL_FAIL} -eq 0 ]; then
    successln "All peers are joined to expected channels."
else
    warnln "${CHANNEL_FAIL} channel membership check(s) failed."
fi
echo ""

# ───────────────────────────────────────────────────────────────────────
# Section 4: CouchDB Reachability
# ───────────────────────────────────────────────────────────────────────
echo "── 4. CouchDB State Databases ──────────────────────────────────────"

declare -A COUCH_PORTS=(
    [0]="5984"   # couchdb0 — org1
    [1]="7984"   # couchdb1 — org2
    [2]="9984"   # couchdb2 — org3
)
declare -A COUCH_NAMES=(
    [0]="couchdb0 (Org1)"
    [1]="couchdb1 (Org2)"
    [2]="couchdb2 (Org3)"
)

COUCH_FAIL=0
for IDX in 0 1 2; do
    PORT="${COUCH_PORTS[$IDX]}"
    NAME="${COUCH_NAMES[$IDX]}"
    echo -n "  ${NAME} (port ${PORT}): "

    HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" \
        "http://admin:adminpw@localhost:${PORT}/" \
        --max-time 5 2>/dev/null || echo "000")

    if [ "${HTTP_STATUS}" = "200" ]; then
        COUCH_VERSION=$(curl -s "http://admin:adminpw@localhost:${PORT}/" \
            --max-time 5 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('version','?'))" 2>/dev/null || echo "?")
        echo -e "${GREEN}OK${NC} (CouchDB v${COUCH_VERSION})"
    else
        echo -e "${RED}FAIL (HTTP ${HTTP_STATUS})${NC}"
        COUCH_FAIL=$((COUCH_FAIL + 1))
        OVERALL_STATUS=1
    fi
done

if [ ${COUCH_FAIL} -eq 0 ]; then
    successln "All CouchDB instances are reachable."
else
    warnln "${COUCH_FAIL} CouchDB instance(s) are unreachable."
fi
echo ""

# ───────────────────────────────────────────────────────────────────────
# Section 5: Summary
# ───────────────────────────────────────────────────────────────────────
echo "── 5. Summary ──────────────────────────────────────────────────────"
if [ ${OVERALL_STATUS} -eq 0 ]; then
    successln "HEALTH CHECK PASSED — BBG677 network is fully operational."
    EXIT_CODE=0
else
    warnln "HEALTH CHECK FAILED — One or more checks did not pass."
    echo "       Review the details above and check docker logs for errors."
    EXIT_CODE=1
fi

echo ""
echo "Log saved to: ${LOG_FILE}"
echo "═══════════════════════════════════════════════════════════════════"
echo ""

exit ${EXIT_CODE}
