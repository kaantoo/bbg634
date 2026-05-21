#!/bin/bash
# scripts/utils.sh — Shared utility functions for BBG677 network scripts
#
# Source this file in other scripts:
#   source "${SCRIPT_DIR}/utils.sh"

# ── Terminal colours ────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Colour / Reset

# ── Logging functions ───────────────────────────────────────────────────

# infoln MESSAGE — informational (blue)
infoln() {
    echo -e "${BLUE}[INFO]  $(date '+%Y-%m-%d %H:%M:%S')  $*${NC}"
}

# successln MESSAGE — success (green)
successln() {
    echo -e "${GREEN}[OK]    $(date '+%Y-%m-%d %H:%M:%S')  $*${NC}"
}

# warnln MESSAGE — warning (yellow)
warnln() {
    echo -e "${YELLOW}[WARN]  $(date '+%Y-%m-%d %H:%M:%S')  $*${NC}" >&2
}

# fatalln MESSAGE — fatal error (red) then exit 1
fatalln() {
    echo -e "${RED}[FATAL] $(date '+%Y-%m-%d %H:%M:%S')  $*${NC}" >&2
    exit 1
}

# println MESSAGE — plain line (no colour, no prefix)
println() {
    echo -e "$*"
}

# ── Result verification ─────────────────────────────────────────────────

# verifyResult RETURN_CODE MESSAGE
#   If RETURN_CODE != 0, prints MESSAGE as a fatal error and exits.
verifyResult() {
    local RC=$1
    local MSG=$2
    if [ "${RC}" -ne 0 ]; then
        fatalln "${MSG} (exit code: ${RC})"
    fi
}

# ── Retry helper ────────────────────────────────────────────────────────

# withRetry MAX_RETRIES DELAY_SECONDS COMMAND [ARGS...]
#   Runs COMMAND, retrying up to MAX_RETRIES times with DELAY_SECONDS
#   between each attempt.  Returns the last exit code.
withRetry() {
    local MAX=$1; shift
    local DELAY=$1; shift
    local ATTEMPT=0
    local RC=1

    while [ ${ATTEMPT} -lt ${MAX} ]; do
        ATTEMPT=$((ATTEMPT + 1))
        "$@"
        RC=$?
        if [ ${RC} -eq 0 ]; then
            return 0
        fi
        if [ ${ATTEMPT} -lt ${MAX} ]; then
            warnln "Attempt ${ATTEMPT}/${MAX} failed — retrying in ${DELAY}s …"
            sleep "${DELAY}"
        fi
    done

    return ${RC}
}

# ── Docker helpers ──────────────────────────────────────────────────────

# checkContainerRunning CONTAINER_NAME
#   Returns 0 if the container exists and is running, 1 otherwise.
checkContainerRunning() {
    local NAME=$1
    local STATUS
    STATUS=$(docker inspect --format='{{.State.Status}}' "${NAME}" 2>/dev/null || echo "not_found")
    [ "${STATUS}" = "running" ]
}

# waitForContainer CONTAINER_NAME TIMEOUT_SECONDS
#   Polls until the container is running or the timeout is reached.
waitForContainer() {
    local NAME=$1
    local TIMEOUT=${2:-60}
    local ELAPSED=0

    infoln "Waiting for container '${NAME}' to start (timeout: ${TIMEOUT}s) …"
    until checkContainerRunning "${NAME}" || [ ${ELAPSED} -ge ${TIMEOUT} ]; do
        sleep 2
        ELAPSED=$((ELAPSED + 2))
    done

    if checkContainerRunning "${NAME}"; then
        successln "Container '${NAME}' is running."
        return 0
    else
        warnln "Container '${NAME}' did not start within ${TIMEOUT}s."
        return 1
    fi
}

# ── Certificate / MSP helpers ───────────────────────────────────────────

# generateNodeOUConfig OUTPUT_DIR
#   Writes the NodeOUs config.yaml that enables peer/client/admin/orderer
#   NodeOU roles inside the MSP directory.
generateNodeOUConfig() {
    local OUTPUT_DIR=$1
    mkdir -p "${OUTPUT_DIR}"

    cat > "${OUTPUT_DIR}/config.yaml" <<EOF
NodeOUs:
  Enable: true
  ClientOUIdentifier:
    Certificate: cacerts/ca-cert.pem
    OrganizationalUnitIdentifier: client
  PeerOUIdentifier:
    Certificate: cacerts/ca-cert.pem
    OrganizationalUnitIdentifier: peer
  AdminOUIdentifier:
    Certificate: cacerts/ca-cert.pem
    OrganizationalUnitIdentifier: admin
  OrdererOUIdentifier:
    Certificate: cacerts/ca-cert.pem
    OrganizationalUnitIdentifier: orderer
EOF
    successln "NodeOU config.yaml written to ${OUTPUT_DIR}"
}

# ── Clearance attribute helpers ─────────────────────────────────────────

# clearanceName LEVEL
#   Prints the Turkish clearance label for level 1-4.
clearanceName() {
    case "$1" in
        1) echo "HO" ;;        # Hizmete Ozel
        2) echo "OZEL" ;;      # Ozel
        3) echo "GIZLI" ;;     # Gizli
        4) echo "COKGIZLI" ;;  # Cok Gizli
        *) echo "UNKNOWN" ;;
    esac
}
