#!/bin/bash
# scripts/setAnchorPeer.sh — Set the anchor peer for an org in a channel
#
# Usage: ./setAnchorPeer.sh <ORG_NUM> <CHANNEL_ID>
#   ORG_NUM    — 1, 2, or 3
#   CHANNEL_ID — e.g. ch-restricted, ch-confidential, ch-secret, ch-topsecret
#
# Uses configtxlator to:
#   1. Fetch the current channel config
#   2. Compute the delta with the anchor peer added
#   3. Submit the config update transaction

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NETWORK_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ORGANIZATIONS_DIR="${NETWORK_DIR}/organizations"

export FABRIC_CFG_PATH="${NETWORK_DIR}"
export PATH="${NETWORK_DIR}/../bin:${PATH}"

source "${SCRIPT_DIR}/utils.sh"
source "${SCRIPT_DIR}/envVar.sh"

ORG=$1
CHANNEL_ID=$2
DOMAIN="bbg677.com"

if [ -z "${ORG}" ] || [ -z "${CHANNEL_ID}" ]; then
    fatalln "Usage: $0 <ORG_NUM> <CHANNEL_ID>"
fi

# ── Resolve org-specific values ─────────────────────────────────────────
case "${ORG}" in
    1)
        MSP_ID="Org1MSP"
        ANCHOR_PEER_HOST="peer0.org1.${DOMAIN}"
        ANCHOR_PEER_PORT=7051
        ORG_DOMAIN="org1.${DOMAIN}"
        ;;
    2)
        MSP_ID="Org2MSP"
        ANCHOR_PEER_HOST="peer0.org2.${DOMAIN}"
        ANCHOR_PEER_PORT=8051
        ORG_DOMAIN="org2.${DOMAIN}"
        ;;
    3)
        MSP_ID="Org3MSP"
        ANCHOR_PEER_HOST="peer0.org3.${DOMAIN}"
        ANCHOR_PEER_PORT=9051
        ORG_DOMAIN="org3.${DOMAIN}"
        ;;
    *)
        fatalln "Unknown org '${ORG}'. Valid: 1, 2, 3"
        ;;
esac

setGlobals "${ORG}"
setOrdererGlobals

# Temporary working directory
TMP_DIR=$(mktemp -d)
trap 'rm -rf "${TMP_DIR}"' EXIT

infoln "Setting anchor peer for Org${ORG} (${MSP_ID}) on channel '${CHANNEL_ID}' …"
infoln "  Anchor: ${ANCHOR_PEER_HOST}:${ANCHOR_PEER_PORT}"

# ── Step 1: Fetch current channel config block ──────────────────────────
infoln "  Fetching current channel config …"
peer channel fetch config "${TMP_DIR}/config_block.pb" \
    -o "${ORDERER_ADDRESS}" \
    --ordererTLSHostnameOverride "orderer.${DOMAIN}" \
    -c "${CHANNEL_ID}" \
    --tls \
    --cafile "${ORDERER_CA}"
verifyResult $? "peer channel fetch config failed"

# ── Step 2: Decode protobuf → JSON ─────────────────────────────────────
infoln "  Decoding config block …"
configtxlator proto_decode \
    --input "${TMP_DIR}/config_block.pb" \
    --type common.Block \
    --output "${TMP_DIR}/config_block.json"
verifyResult $? "configtxlator proto_decode (block) failed"

# Extract the channel config payload
jq '.data.data[0].payload.data.config' \
    "${TMP_DIR}/config_block.json" > "${TMP_DIR}/config.json"
verifyResult $? "jq: failed to extract config"

# ── Step 3: Build modified config with anchor peer ──────────────────────
infoln "  Adding anchor peer to config …"

# Insert or replace the AnchorPeers section for this org's MSP
jq --arg msp "${MSP_ID}" \
   --arg host "${ANCHOR_PEER_HOST}" \
   --argjson port "${ANCHOR_PEER_PORT}" \
   '.channel_group.groups.Application.groups[$msp].values.AnchorPeers = {
       "mod_policy": "Admins",
       "value": {
           "anchor_peers": [
               { "host": $host, "port": $port }
           ]
       },
       "version": "0"
   }' \
   "${TMP_DIR}/config.json" > "${TMP_DIR}/modified_config.json"
verifyResult $? "jq: failed to insert AnchorPeers"

# ── Step 4: Encode both configs to protobuf ─────────────────────────────
configtxlator proto_encode \
    --input "${TMP_DIR}/config.json" \
    --type common.Config \
    --output "${TMP_DIR}/config.pb"
verifyResult $? "configtxlator proto_encode (original) failed"

configtxlator proto_encode \
    --input "${TMP_DIR}/modified_config.json" \
    --type common.Config \
    --output "${TMP_DIR}/modified_config.pb"
verifyResult $? "configtxlator proto_encode (modified) failed"

# ── Step 5: Compute the delta ───────────────────────────────────────────
infoln "  Computing config delta …"
configtxlator compute_update \
    --channel_id "${CHANNEL_ID}" \
    --original "${TMP_DIR}/config.pb" \
    --updated "${TMP_DIR}/modified_config.pb" \
    --output "${TMP_DIR}/config_update.pb"
verifyResult $? "configtxlator compute_update failed"

# ── Step 6: Wrap delta in envelope and decode ───────────────────────────
configtxlator proto_decode \
    --input "${TMP_DIR}/config_update.pb" \
    --type common.ConfigUpdate \
    --output "${TMP_DIR}/config_update.json"
verifyResult $? "configtxlator proto_decode (update) failed"

echo '{"payload":{"header":{"channel_header":{"channel_id":"'"${CHANNEL_ID}"'","type":2}},"data":{"config_update":'$(cat "${TMP_DIR}/config_update.json")'}}}'  \
    | jq . > "${TMP_DIR}/config_update_in_envelope.json"
verifyResult $? "jq: envelope wrapping failed"

configtxlator proto_encode \
    --input "${TMP_DIR}/config_update_in_envelope.json" \
    --type common.Envelope \
    --output "${TMP_DIR}/config_update_in_envelope.pb"
verifyResult $? "configtxlator proto_encode (envelope) failed"

# ── Step 7: Sign and submit ─────────────────────────────────────────────
infoln "  Signing config update as Org${ORG} …"
peer channel signconfigtx -f "${TMP_DIR}/config_update_in_envelope.pb"
verifyResult $? "peer channel signconfigtx failed"

infoln "  Submitting anchor peer update …"
peer channel update \
    -f "${TMP_DIR}/config_update_in_envelope.pb" \
    -c "${CHANNEL_ID}" \
    -o "${ORDERER_ADDRESS}" \
    --ordererTLSHostnameOverride "orderer.${DOMAIN}" \
    --tls \
    --cafile "${ORDERER_CA}"
verifyResult $? "peer channel update (anchor peer) failed"

successln "Anchor peer set: Org${ORG} / ${ANCHOR_PEER_HOST}:${ANCHOR_PEER_PORT} on channel '${CHANNEL_ID}'"
