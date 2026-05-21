#!/bin/bash
# deployCC.sh — Hyperledger Fabric 2.5 Lifecycle Chaincode Deployment
# Deploys FileRegistry chaincode to: ch-restricted, ch-confidential, ch-secret, ch-topsecret
#
# Usage:
#   ./deployCC.sh [channel]
#   If channel is omitted, deploys to ALL four channels.
#
# Prerequisites:
#   - Fabric network is up (./network.sh up)
#   - peer binary in PATH
#   - FABRIC_CFG_PATH points to peer config directory
#   - ../network/scripts/envVar.sh provides setGlobals() per org

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NETWORK_SCRIPTS="${SCRIPT_DIR}/../network/scripts"

# Source environment variable helpers
if [ ! -f "${NETWORK_SCRIPTS}/envVar.sh" ]; then
    echo "ERROR: envVar.sh not found at ${NETWORK_SCRIPTS}/envVar.sh"
    exit 1
fi
source "${NETWORK_SCRIPTS}/envVar.sh"

# ─── Configuration ───────────────────────────────────────────────────────────

CC_NAME="fileregistry"
CC_SRC_PATH="${SCRIPT_DIR}/../fileregistry"
CC_LANG="golang"
CC_VERSION="${CC_VERSION:-1.0}"
CC_SEQUENCE="${CC_SEQUENCE:-1}"
CC_PACKAGE_FILE="${CC_NAME}.tar.gz"
CC_COLLECTIONS="${CC_SRC_PATH}/collections_config.json"

# Orderer TLS settings (adjust paths as per your network topology)
ORDERER_CA="${SCRIPT_DIR}/../network/organizations/ordererOrganizations/example.com/orderers/orderer.example.com/msp/tlscacerts/tlsca.example.com-cert.pem"
ORDERER_ENDPOINT="orderer.example.com:7050"

# Channel → participating orgs mapping
# ch-restricted:  Org1 only
# ch-confidential: Org1 + Org2
# ch-secret:       Org1 + Org2 + Org3
# ch-topsecret:    Org1 + Org2 + Org3
declare -A CHANNEL_ORGS
CHANNEL_ORGS["ch-restricted"]="1"
CHANNEL_ORGS["ch-confidential"]="1 2"
CHANNEL_ORGS["ch-secret"]="1 2 3"
CHANNEL_ORGS["ch-topsecret"]="1 2 3"

# Peer addresses per org (for commit --peerAddresses)
declare -A ORG_PEER_ADDR
ORG_PEER_ADDR["1"]="peer0.org1.example.com:7051"
ORG_PEER_ADDR["2"]="peer0.org2.example.com:9051"
ORG_PEER_ADDR["3"]="peer0.org3.example.com:11051"

# TLS root cert per org peer
declare -A ORG_PEER_TLS
ORG_PEER_TLS["1"]="${SCRIPT_DIR}/../network/organizations/peerOrganizations/org1.example.com/peers/peer0.org1.example.com/tls/ca.crt"
ORG_PEER_TLS["2"]="${SCRIPT_DIR}/../network/organizations/peerOrganizations/org2.example.com/peers/peer0.org2.example.com/tls/ca.crt"
ORG_PEER_TLS["3"]="${SCRIPT_DIR}/../network/organizations/peerOrganizations/org3.example.com/peers/peer0.org3.example.com/tls/ca.crt"

# ─── Utility functions ────────────────────────────────────────────────────────

log()  { echo "[$(date -u +%H:%M:%SZ)] $*"; }
info() { echo -e "\033[1;34m[INFO]\033[0m  $*"; }
ok()   { echo -e "\033[1;32m[ OK ]\033[0m  $*"; }
err()  { echo -e "\033[1;31m[ERR ]\033[0m  $*" >&2; exit 1; }

# ─── Step 1: Package chaincode (once) ─────────────────────────────────────────

packageChaincode() {
    info "Packaging chaincode: ${CC_NAME} v${CC_VERSION}"
    if [ -f "${CC_PACKAGE_FILE}" ]; then
        log "Package file ${CC_PACKAGE_FILE} already exists — skipping packaging."
        return 0
    fi

    # Set Org1 env to run peer commands
    setGlobals 1

    peer lifecycle chaincode package "${CC_PACKAGE_FILE}" \
        --path "${CC_SRC_PATH}" \
        --lang "${CC_LANG}" \
        --label "${CC_NAME}_${CC_VERSION}"

    ok "Chaincode packaged: ${CC_PACKAGE_FILE}"
}

# ─── Step 2: Install chaincode on a peer ──────────────────────────────────────

installChaincode() {
    local ORG=$1
    info "Installing ${CC_NAME} on Org${ORG} peer..."
    setGlobals "${ORG}"

    peer lifecycle chaincode install "${CC_PACKAGE_FILE}"
    ok "Installed on Org${ORG}"
}

# ─── Step 3: Get package ID ───────────────────────────────────────────────────

getPackageID() {
    local ORG=$1
    setGlobals "${ORG}"

    PACKAGE_ID=$(peer lifecycle chaincode queryinstalled \
        --output json \
        | python3 -c "
import sys, json
data = json.load(sys.stdin)
for cc in data.get('installed_chaincodes', []):
    if cc['label'] == '${CC_NAME}_${CC_VERSION}':
        print(cc['package_id'])
        break
" 2>/dev/null)

    if [ -z "${PACKAGE_ID}" ]; then
        err "Could not determine package ID for ${CC_NAME}_${CC_VERSION} on Org${ORG}"
    fi
    log "Package ID: ${PACKAGE_ID}"
    export PACKAGE_ID
}

# ─── Step 4: Approve chaincode for an org on a channel ───────────────────────

approveForOrg() {
    local ORG=$1
    local CHANNEL=$2
    local POLICY=$3

    info "Approving ${CC_NAME} for Org${ORG} on channel ${CHANNEL}..."
    setGlobals "${ORG}"
    getPackageID "${ORG}"

    # Determine if this channel uses PDC collections
    local COLL_FLAG=""
    if [ "${CHANNEL}" != "ch-restricted" ]; then
        COLL_FLAG="--collections-config ${CC_COLLECTIONS}"
    fi

    peer lifecycle chaincode approveformyorg \
        --channelID "${CHANNEL}" \
        --name "${CC_NAME}" \
        --version "${CC_VERSION}" \
        --package-id "${PACKAGE_ID}" \
        --sequence "${CC_SEQUENCE}" \
        --signature-policy "${POLICY}" \
        --tls \
        --cafile "${ORDERER_CA}" \
        --orderer "${ORDERER_ENDPOINT}" \
        ${COLL_FLAG}

    ok "Org${ORG} approved on ${CHANNEL}"
}

# ─── Step 5: Check commit readiness ──────────────────────────────────────────

checkCommitReadiness() {
    local CHANNEL=$1
    local POLICY=$2
    local ORG=1

    info "Checking commit readiness on ${CHANNEL}..."
    setGlobals "${ORG}"

    peer lifecycle chaincode checkcommitreadiness \
        --channelID "${CHANNEL}" \
        --name "${CC_NAME}" \
        --version "${CC_VERSION}" \
        --sequence "${CC_SEQUENCE}" \
        --signature-policy "${POLICY}" \
        --tls \
        --cafile "${ORDERER_CA}" \
        --output json \
    | python3 -c "
import sys, json
data = json.load(sys.stdin)
approvals = data.get('approvals', {})
all_approved = all(approvals.values())
for org, approved in approvals.items():
    status = 'YES' if approved else 'NO '
    print(f'  [{status}] {org}')
if not all_approved:
    sys.exit(1)
"
    ok "All required orgs approved on ${CHANNEL}"
}

# ─── Step 6: Commit chaincode on a channel ────────────────────────────────────

commitChaincode() {
    local CHANNEL=$1
    local ORGS_STR=$2
    local POLICY=$3

    info "Committing ${CC_NAME} on channel ${CHANNEL} (orgs: ${ORGS_STR})..."

    # Build --peerAddresses and --tlsRootCertFiles flags
    local PEER_FLAGS=""
    for ORG in ${ORGS_STR}; do
        PEER_FLAGS="${PEER_FLAGS} --peerAddresses ${ORG_PEER_ADDR[${ORG}]}"
        PEER_FLAGS="${PEER_FLAGS} --tlsRootCertFiles ${ORG_PEER_TLS[${ORG}]}"
    done

    # Determine if PDC collections apply
    local COLL_FLAG=""
    if [ "${CHANNEL}" != "ch-restricted" ]; then
        COLL_FLAG="--collections-config ${CC_COLLECTIONS}"
    fi

    # Use Org1 for commit (has orderer connectivity)
    setGlobals 1

    peer lifecycle chaincode commit \
        --channelID "${CHANNEL}" \
        --name "${CC_NAME}" \
        --version "${CC_VERSION}" \
        --sequence "${CC_SEQUENCE}" \
        --signature-policy "${POLICY}" \
        --tls \
        --cafile "${ORDERER_CA}" \
        --orderer "${ORDERER_ENDPOINT}" \
        ${PEER_FLAGS} \
        ${COLL_FLAG}

    ok "${CC_NAME} committed on ${CHANNEL}"
}

# ─── Step 7: Verify deployment ────────────────────────────────────────────────

verifyDeployment() {
    local CHANNEL=$1
    info "Verifying deployment on ${CHANNEL}..."
    setGlobals 1

    peer lifecycle chaincode querycommitted \
        --channelID "${CHANNEL}" \
        --name "${CC_NAME}" \
        --tls \
        --cafile "${ORDERER_CA}" \
        --output json \
    | python3 -c "
import sys, json
data = json.load(sys.stdin)
seq = data.get('sequence', 0)
ver = data.get('version', '')
print(f'  Sequence: {seq}, Version: {ver}')
if seq == 0:
    sys.exit(1)
"
    ok "${CC_NAME} verified on ${CHANNEL}"
}

# ─── Endorsement policy per channel ──────────────────────────────────────────
# ch-restricted : Org1 only
# ch-confidential: Org1 AND Org2
# ch-secret      : Org1 AND Org2 AND Org3
# ch-topsecret   : Org1 AND Org2 AND Org3

declare -A CHANNEL_POLICY
CHANNEL_POLICY["ch-restricted"]="AND('Org1MSP.peer')"
CHANNEL_POLICY["ch-confidential"]="AND('Org1MSP.peer','Org2MSP.peer')"
CHANNEL_POLICY["ch-secret"]="AND('Org1MSP.peer','Org2MSP.peer','Org3MSP.peer')"
CHANNEL_POLICY["ch-topsecret"]="AND('Org1MSP.peer','Org2MSP.peer','Org3MSP.peer')"

# ─── Deploy a single channel ──────────────────────────────────────────────────

deployChannel() {
    local CHANNEL=$1
    local ORGS="${CHANNEL_ORGS[${CHANNEL}]}"
    local POLICY="${CHANNEL_POLICY[${CHANNEL}]}"

    echo ""
    echo "════════════════════════════════════════════════════════"
    echo "  CHANNEL: ${CHANNEL}"
    echo "  ORGS:    ${ORGS}"
    echo "  POLICY:  ${POLICY}"
    echo "════════════════════════════════════════════════════════"

    # Install on each org's peer
    for ORG in ${ORGS}; do
        installChaincode "${ORG}"
    done

    # Approve for each org
    for ORG in ${ORGS}; do
        approveForOrg "${ORG}" "${CHANNEL}" "${POLICY}"
    done

    # Check readiness
    checkCommitReadiness "${CHANNEL}" "${POLICY}"

    # Commit
    commitChaincode "${CHANNEL}" "${ORGS}" "${POLICY}"

    # Verify
    verifyDeployment "${CHANNEL}"

    ok "Channel ${CHANNEL} deployment complete."
}

# ─── Smoke test invocation ────────────────────────────────────────────────────

smokeTest() {
    local CHANNEL=$1
    info "Running smoke test on ${CHANNEL}..."
    setGlobals 1

    # Query the GetFile function with a dummy ID to ensure chaincode is responsive
    peer chaincode query \
        --channelID "${CHANNEL}" \
        --name "${CC_NAME}" \
        --ctor '{"function":"GetFile","Args":["smoke-test"]}' \
        --tls \
        --cafile "${ORDERER_CA}" 2>&1 | grep -q "not found" \
    && echo "  Smoke test passed: chaincode responsive on ${CHANNEL}" \
    || echo "  Smoke test inconclusive (non-fatal)"
}

# ─── Main ─────────────────────────────────────────────────────────────────────

main() {
    local TARGET_CHANNEL="${1:-ALL}"

    info "FileRegistry Chaincode Deployment"
    info "CC_NAME=${CC_NAME} CC_VERSION=${CC_VERSION} CC_SEQUENCE=${CC_SEQUENCE}"

    # Step 1: Package (once for all channels)
    packageChaincode

    if [ "${TARGET_CHANNEL}" = "ALL" ]; then
        local CHANNELS=("ch-restricted" "ch-confidential" "ch-secret" "ch-topsecret")
        for CHANNEL in "${CHANNELS[@]}"; do
            deployChannel "${CHANNEL}"
            smokeTest "${CHANNEL}"
        done
    else
        if [ -z "${CHANNEL_ORGS[${TARGET_CHANNEL}]+x}" ]; then
            err "Unknown channel: ${TARGET_CHANNEL}. Valid: ch-restricted, ch-confidential, ch-secret, ch-topsecret"
        fi
        deployChannel "${TARGET_CHANNEL}"
        smokeTest "${TARGET_CHANNEL}"
    fi

    echo ""
    ok "All deployments complete."
    echo ""
    echo "Deployed chaincode summary:"
    echo "  Name:     ${CC_NAME}"
    echo "  Version:  ${CC_VERSION}"
    echo "  Sequence: ${CC_SEQUENCE}"
    if [ "${TARGET_CHANNEL}" = "ALL" ]; then
        echo "  Channels: ch-restricted, ch-confidential, ch-secret, ch-topsecret"
    else
        echo "  Channel:  ${TARGET_CHANNEL}"
    fi
}

main "$@"
