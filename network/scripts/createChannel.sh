#!/bin/bash
# scripts/createChannel.sh — Create and join all 4 BBG677 security channels
#
# Channels:
#   ch-restricted   — Hizmete Ozel  (HO=1)   — Org1 only
#   ch-confidential — Ozel          (OZEL=2)  — Org1, Org2
#   ch-secret       — Gizli         (GIZLI=3) — Org1, Org2, Org3
#   ch-topsecret    — Cok Gizli     (CGIZLI=4)— Org1, Org2, Org3 (PoC)
#
# Uses the Fabric 2.5 Channel Participation API (osnadmin channel join)
# — no system channel genesis block is required.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NETWORK_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
CHANNEL_ARTIFACTS="${NETWORK_DIR}/channel-artifacts"

export FABRIC_CFG_PATH="${NETWORK_DIR}"
export PATH="${NETWORK_DIR}/../bin:${PATH}"

# Source helper scripts
source "${SCRIPT_DIR}/utils.sh"
source "${SCRIPT_DIR}/envVar.sh"

DOMAIN="bbg677.com"
DELAY=3          # seconds to wait between join retries
MAX_RETRY=5      # maximum peer channel join retries

# ───────────────────────────────────────────────────────────────────────
# joinOrderer CHANNEL_ID
#   Uses osnadmin to join the orderer to the channel via the admin port.
# ───────────────────────────────────────────────────────────────────────
joinOrderer() {
    local CHANNEL_ID=$1
    setOrdererGlobals

    infoln "Joining orderer to channel '${CHANNEL_ID}' …"

    osnadmin channel join \
        --channelID "${CHANNEL_ID}" \
        --config-block "${CHANNEL_ARTIFACTS}/${CHANNEL_ID}.block" \
        -o "${ORDERER_ADMIN_ADDRESS}" \
        --ca-file "${ORDERER_CA}" \
        --client-cert "${ORDERER_ADMIN_TLS_SIGN_CERT}" \
        --client-key "${ORDERER_ADMIN_TLS_PRIVATE_KEY}"

    verifyResult $? "Orderer failed to join channel '${CHANNEL_ID}'"
    successln "Orderer joined channel '${CHANNEL_ID}'"
}

# ───────────────────────────────────────────────────────────────────────
# joinPeer ORG_NUM CHANNEL_ID
#   Joins the peer for the given org to the specified channel.
#   Retries up to MAX_RETRY times on failure.
# ───────────────────────────────────────────────────────────────────────
joinPeer() {
    local ORG=$1
    local CHANNEL_ID=$2
    setGlobals "${ORG}"

    local ATTEMPT=0
    local RC=1

    infoln "Org${ORG}: joining peer to channel '${CHANNEL_ID}' …"

    while [ ${ATTEMPT} -lt ${MAX_RETRY} ] && [ ${RC} -ne 0 ]; do
        ATTEMPT=$((ATTEMPT + 1))
        peer channel join -b "${CHANNEL_ARTIFACTS}/${CHANNEL_ID}.block"
        RC=$?
        if [ ${RC} -ne 0 ]; then
            warnln "Org${ORG}: peer join attempt ${ATTEMPT}/${MAX_RETRY} failed — retrying in ${DELAY}s …"
            sleep ${DELAY}
        fi
    done

    verifyResult ${RC} "Org${ORG}: peer failed to join channel '${CHANNEL_ID}' after ${MAX_RETRY} attempts"
    successln "Org${ORG}: peer joined channel '${CHANNEL_ID}'"
}

# ───────────────────────────────────────────────────────────────────────
# createChannel_Restricted — ch-restricted (Org1 only)
# ───────────────────────────────────────────────────────────────────────
createChannel_Restricted() {
    local CHANNEL_ID="ch-restricted"
    infoln "━━━  Channel: ${CHANNEL_ID}  (Hizmete Ozel / HO=1)  ━━━"

    joinOrderer "${CHANNEL_ID}"
    joinPeer 1 "${CHANNEL_ID}"

    # Set anchor peer for Org1
    "${SCRIPT_DIR}/setAnchorPeer.sh" 1 "${CHANNEL_ID}"

    successln "Channel '${CHANNEL_ID}' ready."
}

# ───────────────────────────────────────────────────────────────────────
# createChannel_Confidential — ch-confidential (Org1, Org2)
# ───────────────────────────────────────────────────────────────────────
createChannel_Confidential() {
    local CHANNEL_ID="ch-confidential"
    infoln "━━━  Channel: ${CHANNEL_ID}  (Ozel / OZEL=2)  ━━━"

    joinOrderer "${CHANNEL_ID}"
    joinPeer 1 "${CHANNEL_ID}"
    joinPeer 2 "${CHANNEL_ID}"

    "${SCRIPT_DIR}/setAnchorPeer.sh" 1 "${CHANNEL_ID}"
    "${SCRIPT_DIR}/setAnchorPeer.sh" 2 "${CHANNEL_ID}"

    successln "Channel '${CHANNEL_ID}' ready."
}

# ───────────────────────────────────────────────────────────────────────
# createChannel_Secret — ch-secret (Org1, Org2, Org3)
# ───────────────────────────────────────────────────────────────────────
createChannel_Secret() {
    local CHANNEL_ID="ch-secret"
    infoln "━━━  Channel: ${CHANNEL_ID}  (Gizli / GIZLI=3)  ━━━"

    joinOrderer "${CHANNEL_ID}"
    joinPeer 1 "${CHANNEL_ID}"
    joinPeer 2 "${CHANNEL_ID}"
    joinPeer 3 "${CHANNEL_ID}"

    "${SCRIPT_DIR}/setAnchorPeer.sh" 1 "${CHANNEL_ID}"
    "${SCRIPT_DIR}/setAnchorPeer.sh" 2 "${CHANNEL_ID}"
    "${SCRIPT_DIR}/setAnchorPeer.sh" 3 "${CHANNEL_ID}"

    successln "Channel '${CHANNEL_ID}' ready."
}

# ───────────────────────────────────────────────────────────────────────
# createChannel_TopSecret — ch-topsecret (Org1, Org2, Org3) — PoC
# ───────────────────────────────────────────────────────────────────────
createChannel_TopSecret() {
    local CHANNEL_ID="ch-topsecret"
    infoln "━━━  Channel: ${CHANNEL_ID}  (Cok Gizli / CGIZLI=4) [PoC]  ━━━"

    joinOrderer "${CHANNEL_ID}"
    joinPeer 1 "${CHANNEL_ID}"
    joinPeer 2 "${CHANNEL_ID}"
    joinPeer 3 "${CHANNEL_ID}"

    "${SCRIPT_DIR}/setAnchorPeer.sh" 1 "${CHANNEL_ID}"
    "${SCRIPT_DIR}/setAnchorPeer.sh" 2 "${CHANNEL_ID}"
    "${SCRIPT_DIR}/setAnchorPeer.sh" 3 "${CHANNEL_ID}"

    successln "Channel '${CHANNEL_ID}' ready."
}

# ───────────────────────────────────────────────────────────────────────
# Main
# ───────────────────────────────────────────────────────────────────────
infoln "=== Creating all BBG677 channels ==="

# Verify genesis blocks exist
for CH in ch-restricted ch-confidential ch-secret ch-topsecret; do
    if [ ! -f "${CHANNEL_ARTIFACTS}/${CH}.block" ]; then
        fatalln "Genesis block not found: ${CHANNEL_ARTIFACTS}/${CH}.block — run network.sh up first"
    fi
done

createChannel_Restricted
createChannel_Confidential
createChannel_Secret
createChannel_TopSecret

successln "=== All 4 channels created and joined successfully ==="
echo ""
echo "  ch-restricted   — Org1 only          (Hizmete Ozel)"
echo "  ch-confidential — Org1, Org2          (Ozel)"
echo "  ch-secret       — Org1, Org2, Org3    (Gizli)"
echo "  ch-topsecret    — Org1, Org2, Org3    (Cok Gizli, PoC)"
echo ""
