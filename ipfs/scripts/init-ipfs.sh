#!/usr/bin/env bash
# BBG677 Phase 2 — IPFS cluster initialisation
# Run ONCE after all containers are healthy to wire up peer connections.
# NOTE: chmod +x scripts/init-ipfs.sh before running.
set -euo pipefail

# ── Colour helpers ─────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

log()   { echo -e "${CYAN}[$(date '+%H:%M:%S')]${RESET} $*"; }
ok()    { echo -e "${GREEN}[OK]${RESET} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${RESET} $*"; }
fail()  { echo -e "${RED}[FAIL]${RESET} $*"; }
title() { echo -e "\n${BOLD}${CYAN}═══ $* ═══${RESET}"; }

# ── Configuration ──────────────────────────────────────────────────────────────
NODES=(ipfs0 ipfs1 ipfs2)
API_PORTS=(5001 5101 5201)   # host-side ports exposed by docker-compose
SWARM_PORT=4001               # internal swarm port (same on all nodes)
MAX_WAIT=120                  # seconds to wait for each node to become ready
RETRY_INTERVAL=5              # seconds between readiness checks
LOG_FILE="$(dirname "$0")/../logs/init-ipfs.log"

mkdir -p "$(dirname "$LOG_FILE")"

# Tee all output to the log file
exec > >(tee -a "$LOG_FILE") 2>&1

title "BBG677 IPFS Cluster Initialisation — $(date)"

# ── Helper: wait for a node's API to be reachable ─────────────────────────────
wait_for_node() {
    local node=$1
    local port=$2
    local elapsed=0

    log "Waiting for ${node} API on localhost:${port} ..."
    while true; do
        if curl -sf "http://localhost:${port}/api/v0/id" -o /dev/null; then
            ok "${node} is ready (${elapsed}s)"
            return 0
        fi
        if (( elapsed >= MAX_WAIT )); then
            fail "${node} did not become ready within ${MAX_WAIT}s"
            return 1
        fi
        sleep "$RETRY_INTERVAL"
        (( elapsed += RETRY_INTERVAL ))
    done
}

# ── Helper: get peer ID from a running container ───────────────────────────────
get_peer_id() {
    local node=$1
    docker exec "$node" ipfs id -f "<id>" 2>/dev/null
}

# ── Helper: connect node A → node B ───────────────────────────────────────────
connect_peers() {
    local src=$1
    local dst=$2
    local dst_peer_id=$3

    local multiaddr="/dns4/${dst}/tcp/${SWARM_PORT}/p2p/${dst_peer_id}"
    log "Connecting ${src} → ${dst} (${dst_peer_id:0:16}...)"

    if docker exec "$src" ipfs swarm connect "$multiaddr" 2>&1; then
        ok "${src} → ${dst} connected"
    else
        warn "Initial connect failed for ${src} → ${dst}; will retry..."
        sleep 5
        if docker exec "$src" ipfs swarm connect "$multiaddr" 2>&1; then
            ok "${src} → ${dst} connected on retry"
        else
            fail "${src} → ${dst} connection failed"
            return 1
        fi
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# STEP 1 — Wait for all nodes to be API-ready
# ─────────────────────────────────────────────────────────────────────────────
title "Step 1: Waiting for all nodes"
for i in "${!NODES[@]}"; do
    wait_for_node "${NODES[$i]}" "${API_PORTS[$i]}"
done

# Give daemons a moment to finish internal setup after the API responds
log "Pausing 5s for daemons to stabilise..."
sleep 5

# ─────────────────────────────────────────────────────────────────────────────
# STEP 2 — Collect peer IDs
# ─────────────────────────────────────────────────────────────────────────────
title "Step 2: Collecting peer IDs"
declare -A PEER_IDS
for node in "${NODES[@]}"; do
    peer_id=$(get_peer_id "$node")
    if [[ -z "$peer_id" ]]; then
        fail "Could not retrieve peer ID for ${node}"
        exit 1
    fi
    PEER_IDS[$node]="$peer_id"
    ok "${node} peer ID: ${peer_id}"
done

# ─────────────────────────────────────────────────────────────────────────────
# STEP 3 — Add internal bootstrap entries to each node's config
# ─────────────────────────────────────────────────────────────────────────────
title "Step 3: Setting internal bootstrap peers"
for src in "${NODES[@]}"; do
    log "Configuring bootstrap list on ${src}..."
    for dst in "${NODES[@]}"; do
        [[ "$src" == "$dst" ]] && continue
        multiaddr="/dns4/${dst}/tcp/${SWARM_PORT}/p2p/${PEER_IDS[$dst]}"
        docker exec "$src" ipfs bootstrap add "$multiaddr" \
            && ok "${src}: added bootstrap ${dst} (${PEER_IDS[$dst]:0:16}...)" \
            || warn "${src}: failed to add bootstrap ${dst}"
    done
done

# ─────────────────────────────────────────────────────────────────────────────
# STEP 4 — Connect all nodes to each other
# ─────────────────────────────────────────────────────────────────────────────
title "Step 4: Connecting peers"
for src in "${NODES[@]}"; do
    for dst in "${NODES[@]}"; do
        [[ "$src" == "$dst" ]] && continue
        connect_peers "$src" "$dst" "${PEER_IDS[$dst]}"
    done
done

# ─────────────────────────────────────────────────────────────────────────────
# STEP 5 — Verify peer connections
# ─────────────────────────────────────────────────────────────────────────────
title "Step 5: Verifying peer connections"
all_ok=true
for node in "${NODES[@]}"; do
    peer_count=$(docker exec "$node" ipfs swarm peers 2>/dev/null | wc -l | tr -d '[:space:]')
    expected=$(( ${#NODES[@]} - 1 ))
    if (( peer_count >= expected )); then
        ok "${node}: ${peer_count} peer(s) connected (expected >=${expected})"
    else
        warn "${node}: only ${peer_count} peer(s) connected (expected >=${expected})"
        all_ok=false
    fi
done

# ─────────────────────────────────────────────────────────────────────────────
# STEP 6 — Configure pinning settings
# ─────────────────────────────────────────────────────────────────────────────
title "Step 6: Configuring pinning"
for node in "${NODES[@]}"; do
    log "Setting GC period on ${node}..."
    docker exec "$node" ipfs config --json Datastore.GCPeriod '"1h"' \
        && ok "${node}: GC period set to 1h" \
        || warn "${node}: could not set GC period"

    log "Enabling auto-pin on reprovider interval for ${node}..."
    docker exec "$node" ipfs config Reprovider.Interval "12h" \
        && ok "${node}: reprovider interval set to 12h" \
        || warn "${node}: could not set reprovider interval"
done

# ─────────────────────────────────────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────────────────────────────────────
title "Initialisation Summary"
echo ""
printf "%-10s %-60s %-12s\n" "NODE" "PEER ID" "PEERS"
printf "%-10s %-60s %-12s\n" "────" "───────" "─────"
for node in "${NODES[@]}"; do
    peer_count=$(docker exec "$node" ipfs swarm peers 2>/dev/null | wc -l | tr -d '[:space:]')
    printf "%-10s %-60s %-12s\n" "$node" "${PEER_IDS[$node]}" "${peer_count}"
done
echo ""

if $all_ok; then
    ok "All nodes connected — private IPFS swarm is operational."
else
    warn "Some nodes have fewer peers than expected. Check logs: ${LOG_FILE}"
fi

log "Log written to: ${LOG_FILE}"
