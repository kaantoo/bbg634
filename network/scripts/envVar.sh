#!/bin/bash
# scripts/envVar.sh — Set CORE_PEER_* environment variables for each organisation
# Source this file before running peer CLI commands.
#
# Usage:
#   source scripts/envVar.sh
#   setGlobals 1          # configure env for Org1
#   setGlobals 2          # configure env for Org2
#   setGlobals 3          # configure env for Org3
#   setOrdererGlobals     # configure env for orderer admin operations

set -e

# ── Colour helpers ──────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# ── Resolve paths relative to the network/ directory ───────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NETWORK_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ORGANIZATIONS_DIR="${NETWORK_DIR}/organizations"

export FABRIC_CFG_PATH="${NETWORK_DIR}"
export PATH="${NETWORK_DIR}/../bin:${PATH}"

DOMAIN="bbg677.com"
ORDERER_CA="${ORGANIZATIONS_DIR}/ordererOrganizations/${DOMAIN}/tlsca/tlsca.${DOMAIN}-cert.pem"
ORDERER_ADMIN_TLS_SIGN_CERT="${ORGANIZATIONS_DIR}/ordererOrganizations/${DOMAIN}/users/Admin@${DOMAIN}/tls/client.crt"
ORDERER_ADMIN_TLS_PRIVATE_KEY="${ORGANIZATIONS_DIR}/ordererOrganizations/${DOMAIN}/users/Admin@${DOMAIN}/tls/client.key"

# ───────────────────────────────────────────────────────────────────────
# setGlobals ORG_NUM
#   Sets CORE_PEER_* variables for the specified organisation number (1|2|3)
# ───────────────────────────────────────────────────────────────────────
setGlobals() {
    local ORG=$1

    if [ -z "${ORG}" ]; then
        echo -e "${RED}[ERROR] setGlobals: ORG argument is required (1, 2, or 3)${NC}" >&2
        return 1
    fi

    case "${ORG}" in
        1)
            local ORG_DOMAIN="org1.${DOMAIN}"
            local PEER_NAME="peer0.${ORG_DOMAIN}"
            local PEER_PORT="7051"
            local MSP_ID="Org1MSP"
            ;;
        2)
            local ORG_DOMAIN="org2.${DOMAIN}"
            local PEER_NAME="peer0.${ORG_DOMAIN}"
            local PEER_PORT="8051"
            local MSP_ID="Org2MSP"
            ;;
        3)
            local ORG_DOMAIN="org3.${DOMAIN}"
            local PEER_NAME="peer0.${ORG_DOMAIN}"
            local PEER_PORT="9051"
            local MSP_ID="Org3MSP"
            ;;
        *)
            echo -e "${RED}[ERROR] setGlobals: unknown ORG '${ORG}'. Valid values: 1, 2, 3${NC}" >&2
            return 1
            ;;
    esac

    local PEER_ORG_DIR="${ORGANIZATIONS_DIR}/peerOrganizations/${ORG_DOMAIN}"

    export CORE_PEER_LOCALMSPID="${MSP_ID}"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${PEER_ORG_DIR}/peers/${PEER_NAME}/tls/ca.crt"
    export CORE_PEER_MSPCONFIGPATH="${PEER_ORG_DIR}/users/Admin@${ORG_DOMAIN}/msp"
    export CORE_PEER_ADDRESS="${PEER_NAME}:${PEER_PORT}"

    # Convenience variables for scripts that need explicit paths
    export PEER_TLS_ROOTCERT="${PEER_ORG_DIR}/peers/${PEER_NAME}/tls/ca.crt"
    export PEER_MSP_DIR="${PEER_ORG_DIR}/users/Admin@${ORG_DOMAIN}/msp"

    echo -e "${BLUE}[ENV]   Globals set for Org${ORG} (${MSP_ID}) — ${CORE_PEER_ADDRESS}${NC}"
}

# ───────────────────────────────────────────────────────────────────────
# setOrdererGlobals
#   Configures environment for orderer admin operations (osnadmin, etc.)
# ───────────────────────────────────────────────────────────────────────
setOrdererGlobals() {
    local ORDERER_ORG_DIR="${ORGANIZATIONS_DIR}/ordererOrganizations/${DOMAIN}"

    export ORDERER_CA="${ORDERER_ORG_DIR}/tlsca/tlsca.${DOMAIN}-cert.pem"
    export ORDERER_ADMIN_TLS_SIGN_CERT="${ORDERER_ORG_DIR}/users/Admin@${DOMAIN}/tls/client.crt"
    export ORDERER_ADMIN_TLS_PRIVATE_KEY="${ORDERER_ORG_DIR}/users/Admin@${DOMAIN}/tls/client.key"
    export ORDERER_ADDRESS="orderer.${DOMAIN}:7050"
    export ORDERER_ADMIN_ADDRESS="orderer.${DOMAIN}:7053"

    echo -e "${BLUE}[ENV]   Orderer globals set — ${ORDERER_ADDRESS} (admin: ${ORDERER_ADMIN_ADDRESS})${NC}"
}

# ───────────────────────────────────────────────────────────────────────
# getPeerTLSRootCert ORG_NUM
#   Prints the absolute path to the TLS root cert for the given org's peer
# ───────────────────────────────────────────────────────────────────────
getPeerTLSRootCert() {
    local ORG=$1
    local ORG_DOMAIN="org${ORG}.${DOMAIN}"
    echo "${ORGANIZATIONS_DIR}/peerOrganizations/${ORG_DOMAIN}/peers/peer0.${ORG_DOMAIN}/tls/ca.crt"
}
