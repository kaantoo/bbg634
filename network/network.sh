#!/bin/bash
# network.sh — Main network management script for BBG677 Hyperledger Fabric 2.5 network
# BBG677 Defense Industry Secure File Transfer PoC
#
# Usage:
#   ./network.sh up          — Start the full network (CA → crypto → genesis → peers)
#   ./network.sh down        — Stop and clean up all containers/volumes
#   ./network.sh restart     — down then up
#   ./network.sh create-channel — Create and join all 4 channels
#   ./network.sh health      — Check health of all containers and peers
#   ./network.sh deploy-cc   — Placeholder for Phase 3 chaincode deployment

set -e

# ── Colour helpers ──────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Colour

# ── Directory / path setup ──────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export FABRIC_CFG_PATH="${SCRIPT_DIR}"
export PATH="${SCRIPT_DIR}/../bin:${PATH}"

# Load .env
if [ -f "${SCRIPT_DIR}/.env" ]; then
    # shellcheck source=.env
    source "${SCRIPT_DIR}/.env"
fi

DOMAIN="${DOMAIN:-bbg677.com}"
COMPOSE_FILES="-f ${SCRIPT_DIR}/docker-compose-test-net.yaml"
COMPOSE_CA_FILES="-f ${SCRIPT_DIR}/docker-compose-ca.yaml"

# ── Logging helpers ─────────────────────────────────────────────────────
infoln()    { echo -e "${BLUE}[INFO]  $(date '+%H:%M:%S') $*${NC}"; }
successln() { echo -e "${GREEN}[OK]    $(date '+%H:%M:%S') $*${NC}"; }
warnln()    { echo -e "${YELLOW}[WARN]  $(date '+%H:%M:%S') $*${NC}"; }
fatalln()   { echo -e "${RED}[FATAL] $(date '+%H:%M:%S') $*${NC}"; exit 1; }

verifyResult() {
    local rc=$1; local msg=$2
    if [ "${rc}" -ne 0 ]; then
        fatalln "${msg}"
    fi
}

# ───────────────────────────────────────────────────────────────────────
# createCryptoMaterial
# Starts the CA containers, then calls registerEnroll.sh to:
#   • enrol CA admins
#   • register/enrol peers, org admins, and users with clearance attrs
# ───────────────────────────────────────────────────────────────────────
createCryptoMaterial() {
    infoln "Starting Fabric CA containers …"
    docker compose ${COMPOSE_CA_FILES} up -d
    verifyResult $? "Failed to start CA containers"

    # Give CAs a moment to initialise
    sleep 5

    infoln "Enrolling CA admins and registering identities for all orgs …"
    "${SCRIPT_DIR}/organizations/scripts/fabric-ca/registerEnroll.sh"
    verifyResult $? "registerEnroll.sh failed"

    successln "Crypto material created successfully"
}

# ───────────────────────────────────────────────────────────────────────
# createChannelGenesisBlocks
# Runs configtxgen to produce the channel genesis blocks for all 4
# channels.  Channel participation API (osnadmin) is used — there is no
# system channel genesis block required for Fabric 2.5 channel join.
# ───────────────────────────────────────────────────────────────────────
createChannelGenesisBlocks() {
    infoln "Generating channel genesis blocks with configtxgen …"

    local CHANNEL_ARTIFACTS="${SCRIPT_DIR}/channel-artifacts"
    mkdir -p "${CHANNEL_ARTIFACTS}"

    declare -A PROFILES=(
        ["ch-restricted"]="RestrictedChannel"
        ["ch-confidential"]="ConfidentialChannel"
        ["ch-secret"]="SecretChannel"
        ["ch-topsecret"]="TopSecretChannel"
    )

    for CHANNEL_ID in "${!PROFILES[@]}"; do
        local PROFILE="${PROFILES[$CHANNEL_ID]}"
        infoln "  → ${CHANNEL_ID}  (profile: ${PROFILE})"
        configtxgen \
            -profile "${PROFILE}" \
            -outputBlock "${CHANNEL_ARTIFACTS}/${CHANNEL_ID}.block" \
            -channelID "${CHANNEL_ID}"
        verifyResult $? "configtxgen failed for ${CHANNEL_ID}"
    done

    successln "All channel genesis blocks created in ${CHANNEL_ARTIFACTS}/"
}

# ───────────────────────────────────────────────────────────────────────
# networkUp — full start sequence
# ───────────────────────────────────────────────────────────────────────
networkUp() {
    infoln "=== BBG677 Network Startup ==="

    # Verify that the Fabric binaries are available
    if ! command -v peer &>/dev/null; then
        fatalln "peer binary not found. Add the Fabric bin/ directory to PATH."
    fi
    if ! command -v configtxgen &>/dev/null; then
        fatalln "configtxgen binary not found. Add the Fabric bin/ directory to PATH."
    fi

    # 1. Crypto material via Fabric CA
    createCryptoMaterial

    # 2. Genesis blocks for all channels
    createChannelGenesisBlocks

    # 3. Start orderer and peers
    infoln "Starting orderer and peer containers …"
    docker compose ${COMPOSE_FILES} up -d
    verifyResult $? "Failed to start orderer/peer containers"

    # Wait for containers to be ready
    sleep 5

    successln "=== Network is UP ==="
    healthCheck
}

# ───────────────────────────────────────────────────────────────────────
# networkDown — stop containers, remove volumes, clean artefacts
# ───────────────────────────────────────────────────────────────────────
networkDown() {
    infoln "=== BBG677 Network Teardown ==="

    docker compose ${COMPOSE_FILES} ${COMPOSE_CA_FILES} down --volumes --remove-orphans 2>/dev/null || true

    # Remove generated crypto and channel artefacts
    infoln "Removing generated crypto material and channel artefacts …"
    rm -rf "${SCRIPT_DIR}/organizations/peerOrganizations"
    rm -rf "${SCRIPT_DIR}/organizations/ordererOrganizations"
    rm -rf "${SCRIPT_DIR}/channel-artifacts"

    # Remove any chaincode docker images (Phase 3 artefacts)
    docker image rm -f "$(docker images -q 'dev-peer*')" 2>/dev/null || true

    successln "=== Network is DOWN ==="
}

# ───────────────────────────────────────────────────────────────────────
# createChannels — create and join all 4 channels
# ───────────────────────────────────────────────────────────────────────
createChannels() {
    infoln "=== Creating and joining all channels ==="
    "${SCRIPT_DIR}/scripts/createChannel.sh"
    verifyResult $? "createChannel.sh failed"
    successln "=== All channels created and joined ==="
}

# ───────────────────────────────────────────────────────────────────────
# deployChaincode — Phase 3 placeholder
# ───────────────────────────────────────────────────────────────────────
deployChaincode() {
    infoln "=== Chaincode Deployment (Phase 3) ==="
    warnln "Chaincode deployment is a Phase 3 task and has not been implemented yet."
    warnln "This function serves as a placeholder for Phase 3 integration."
    # Phase 3: package, install, approve, commit chaincode lifecycle here
}

# ───────────────────────────────────────────────────────────────────────
# healthCheck — verify container status and peer connectivity
# ───────────────────────────────────────────────────────────────────────
healthCheck() {
    infoln "=== BBG677 Network Health Check ($(date)) ==="

    local FAILED=0

    # Check expected containers
    local CONTAINERS=(
        "orderer.bbg677.com"
        "peer0.org1.bbg677.com"
        "peer0.org2.bbg677.com"
        "peer0.org3.bbg677.com"
        "couchdb0"
        "couchdb1"
        "couchdb2"
    )

    echo ""
    echo "Container Status:"
    echo "─────────────────────────────────────────────────"
    for CONTAINER in "${CONTAINERS[@]}"; do
        local STATUS
        STATUS=$(docker inspect --format='{{.State.Status}}' "${CONTAINER}" 2>/dev/null || echo "not found")
        if [ "${STATUS}" = "running" ]; then
            echo -e "  ${GREEN}[RUNNING]${NC}  ${CONTAINER}"
        else
            echo -e "  ${RED}[${STATUS^^}]${NC}  ${CONTAINER}"
            FAILED=$((FAILED + 1))
        fi
    done

    echo ""
    echo "Peer Channel Membership:"
    echo "─────────────────────────────────────────────────"

    local ORG_NUMS=(1 2 3)
    for ORG_NUM in "${ORG_NUMS[@]}"; do
        # shellcheck source=scripts/envVar.sh
        source "${SCRIPT_DIR}/scripts/envVar.sh"
        setGlobals "${ORG_NUM}"

        local PEER_ADDR
        case "${ORG_NUM}" in
            1) PEER_ADDR="peer0.org1.bbg677.com:7051" ;;
            2) PEER_ADDR="peer0.org2.bbg677.com:8051" ;;
            3) PEER_ADDR="peer0.org3.bbg677.com:9051" ;;
        esac

        echo -n "  Org${ORG_NUM} (${PEER_ADDR}): "
        local CHANNELS
        CHANNELS=$(peer channel list 2>&1) || { echo -e "${RED}UNREACHABLE${NC}"; FAILED=$((FAILED + 1)); continue; }
        local CHANNEL_LIST
        CHANNEL_LIST=$(echo "${CHANNELS}" | grep -v "^Channels peers" | tr '\n' ' ')
        echo -e "${GREEN}${CHANNEL_LIST:-<none>}${NC}"
    done

    echo ""
    if [ "${FAILED}" -eq 0 ]; then
        successln "All health checks passed."
    else
        warnln "${FAILED} health check(s) failed."
    fi
    echo "─────────────────────────────────────────────────"
}

# ───────────────────────────────────────────────────────────────────────
# Main entry point
# ───────────────────────────────────────────────────────────────────────
MODE="${1:-help}"

case "${MODE}" in
    up)
        networkUp
        ;;
    down)
        networkDown
        ;;
    restart)
        networkDown
        networkUp
        ;;
    create-channel)
        createChannels
        ;;
    health)
        healthCheck
        ;;
    deploy-cc)
        deployChaincode
        ;;
    *)
        echo ""
        echo "Usage: ./network.sh <command>"
        echo ""
        echo "Commands:"
        echo "  up              Start the full BBG677 network"
        echo "  down            Stop and remove all containers, volumes, and artefacts"
        echo "  restart         Teardown then re-start the network"
        echo "  create-channel  Create and join all 4 security-level channels"
        echo "  health          Check status of all containers and peer connectivity"
        echo "  deploy-cc       Placeholder — Phase 3 chaincode deployment"
        echo ""
        exit 1
        ;;
esac
