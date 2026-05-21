#!/usr/bin/env bash
# BBG677 Phase 2 — IPFS Cluster Health Check
# Checks Docker container status, IPFS daemon health, peer counts,
# API endpoints, and the health-server HTTP endpoint.
# Appends timestamped results to logs/ipfs-health.log.
# NOTE: chmod +x scripts/health.sh before running.
set -uo pipefail

# ── Colour helpers ─────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

log()  { echo -e "${CYAN}[$(date '+%H:%M:%S')]${RESET} $*"; }
ok()   { echo -e "  ${GREEN}[UP]  ${RESET} $*"; }
warn() { echo -e "  ${YELLOW}[WARN]${RESET} $*"; }
down() { echo -e "  ${RED}[DOWN]${RESET} $*"; }

# ── Config ─────────────────────────────────────────────────────────────────────
NODES=(ipfs0 ipfs1 ipfs2)
API_PORTS=(5001 5101 5201)
HEALTH_CONTAINER="bbg677_ipfs_health"
HEALTH_PORT=3100
LOG_FILE="$(dirname "$0")/../logs/ipfs-health.log"

mkdir -p "$(dirname "$LOG_FILE")"

TIMESTAMP=$(date '+%Y-%m-%dT%H:%M:%S%z')

# Write to both stdout and log file
{

echo ""
echo -e "${BOLD}${CYAN}╔══════════════════════════════════════════════════════════════╗${RESET}"
echo -e "${BOLD}${CYAN}║     BBG677 IPFS Cluster Health Report — ${TIMESTAMP}    ║${RESET}"
echo -e "${BOLD}${CYAN}╚══════════════════════════════════════════════════════════════╝${RESET}"
echo ""

# ─────────────────────────────────────────────────────────────────────────────
# Section 1 — Docker container status
# ─────────────────────────────────────────────────────────────────────────────
echo -e "${BOLD}[ Docker Container Status ]${RESET}"

ALL_CONTAINERS=("${NODES[@]}" "$HEALTH_CONTAINER")
for ctr in "${ALL_CONTAINERS[@]}"; do
    status=$(docker inspect --format '{{.State.Status}}' "$ctr" 2>/dev/null || echo "not_found")
    health=$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}n/a{{end}}' "$ctr" 2>/dev/null || echo "n/a")
    if [[ "$status" == "running" ]]; then
        ok "${ctr}: running  (health: ${health})"
    else
        down "${ctr}: ${status}  (health: ${health})"
    fi
done
echo ""

# ─────────────────────────────────────────────────────────────────────────────
# Section 2 — IPFS daemon identity check
# ─────────────────────────────────────────────────────────────────────────────
echo -e "${BOLD}[ IPFS Daemon Identity (docker exec ipfsN ipfs id) ]${RESET}"
for node in "${NODES[@]}"; do
    peer_id=$(docker exec "$node" ipfs id -f "<id>" 2>/dev/null || echo "")
    if [[ -n "$peer_id" ]]; then
        ok "${node}: daemon responsive — PeerID=${peer_id}"
    else
        down "${node}: daemon not responsive"
    fi
done
echo ""

# ─────────────────────────────────────────────────────────────────────────────
# Section 3 — Peer connection counts
# ─────────────────────────────────────────────────────────────────────────────
echo -e "${BOLD}[ Swarm Peer Connections ]${RESET}"
for node in "${NODES[@]}"; do
    raw=$(docker exec "$node" ipfs swarm peers 2>/dev/null || echo "")
    if [[ -z "$raw" ]]; then
        peer_count=0
    else
        peer_count=$(echo "$raw" | grep -c '/p2p/' || true)
    fi
    expected=$(( ${#NODES[@]} - 1 ))
    if (( peer_count >= expected )); then
        ok "${node}: ${peer_count} peer(s) connected"
    elif (( peer_count > 0 )); then
        warn "${node}: ${peer_count} peer(s) connected (expected ${expected})"
    else
        down "${node}: 0 peers connected"
    fi

    # Print peer addresses if there are any
    if [[ -n "$raw" ]]; then
        while IFS= read -r peer; do
            echo -e "       ${CYAN}→${RESET} ${peer}"
        done <<< "$raw"
    fi
done
echo ""

# ─────────────────────────────────────────────────────────────────────────────
# Section 4 — API endpoint checks (host-side ports)
# ─────────────────────────────────────────────────────────────────────────────
echo -e "${BOLD}[ API Endpoint Checks (localhost) ]${RESET}"
for i in "${!NODES[@]}"; do
    node="${NODES[$i]}"
    port="${API_PORTS[$i]}"

    # Version check
    version_json=$(curl -sf --max-time 5 "http://localhost:${port}/api/v0/version" 2>/dev/null || echo "")
    if [[ -n "$version_json" ]]; then
        version=$(echo "$version_json" | grep -o '"Version":"[^"]*"' | cut -d'"' -f4)
        ok "${node} [port ${port}]: API reachable — IPFS version ${version}"
    else
        down "${node} [port ${port}]: API not reachable"
    fi
done
echo ""

# ─────────────────────────────────────────────────────────────────────────────
# Section 5 — Pin counts per node
# ─────────────────────────────────────────────────────────────────────────────
echo -e "${BOLD}[ Pin Counts ]${RESET}"
for node in "${NODES[@]}"; do
    pin_output=$(docker exec "$node" ipfs pin ls --type=recursive 2>/dev/null || echo "")
    if [[ -n "$pin_output" ]]; then
        pin_count=$(echo "$pin_output" | grep -c 'recursive' || true)
        ok "${node}: ${pin_count} recursive pin(s)"
    else
        warn "${node}: could not retrieve pin list (daemon may be starting)"
    fi
done
echo ""

# ─────────────────────────────────────────────────────────────────────────────
# Section 6 — Health server HTTP check
# ─────────────────────────────────────────────────────────────────────────────
echo -e "${BOLD}[ Health Server (http://localhost:${HEALTH_PORT}/health) ]${RESET}"
health_response=$(curl -sf --max-time 10 "http://localhost:${HEALTH_PORT}/health" 2>/dev/null || echo "")
if [[ -n "$health_response" ]]; then
    overall=$(echo "$health_response" | grep -o '"overall":"[^"]*"' | cut -d'"' -f4)
    if [[ "$overall" == "healthy" ]]; then
        ok "Health server: overall=${overall}"
    elif [[ "$overall" == "degraded" ]]; then
        warn "Health server: overall=${overall}"
    else
        down "Health server: overall=${overall:-unknown}"
    fi
    echo -e "  Full response: ${health_response}"
else
    down "Health server: not reachable on port ${HEALTH_PORT}"
fi
echo ""

# ─────────────────────────────────────────────────────────────────────────────
# Summary table
# ─────────────────────────────────────────────────────────────────────────────
echo -e "${BOLD}[ Summary Table ]${RESET}"
printf "${BOLD}%-20s %-12s %-12s %-10s %-10s${RESET}\n" \
    "NODE" "CONTAINER" "DAEMON" "PEERS" "PINS"
printf "%-20s %-12s %-12s %-10s %-10s\n" \
    "────────────────────" "──────────" "──────────" "────────" "────────"

for i in "${!NODES[@]}"; do
    node="${NODES[$i]}"
    port="${API_PORTS[$i]}"

    ctr_status=$(docker inspect --format '{{.State.Status}}' "$node" 2>/dev/null || echo "missing")
    daemon_id=$(docker exec "$node" ipfs id -f "<id>" 2>/dev/null || echo "")
    daemon_status=$([[ -n "$daemon_id" ]] && echo "ok" || echo "down")
    peer_count=$(docker exec "$node" ipfs swarm peers 2>/dev/null | grep -c '/p2p/' || echo "0")
    pin_count=$(docker exec "$node" ipfs pin ls --type=recursive 2>/dev/null | grep -c 'recursive' || echo "0")

    printf "%-20s %-12s %-12s %-10s %-10s\n" \
        "$node" "$ctr_status" "$daemon_status" "$peer_count" "$pin_count"
done
echo ""
echo "Report written to: ${LOG_FILE}"
echo "Timestamp: ${TIMESTAMP}"
echo ""

} 2>&1 | tee -a "$LOG_FILE"
