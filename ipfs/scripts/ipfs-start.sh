#!/bin/sh
# BBG677 Phase 2 — IPFS node entrypoint
# Compatible with /bin/sh (Alpine-based kubo image)
# NOTE: chmod +x scripts/ipfs-start.sh before first run
set -e

DATA_DIR=/data/ipfs

# ── 1. Initialize repo if this is a fresh volume ──────────────────────────────
if [ ! -f "${DATA_DIR}/config" ]; then
    echo "[IPFS-START] Initializing IPFS repository..."
    ipfs init --profile=server
    echo "[IPFS-START] Repository initialized."
fi

# ── 2. Verify swarm.key is mounted ────────────────────────────────────────────
if [ ! -f "${DATA_DIR}/swarm.key" ]; then
    echo "[IPFS-START] ERROR: swarm.key not found at ${DATA_DIR}/swarm.key"
    echo "[IPFS-START] Private network cannot start without the swarm key."
    exit 1
fi

echo "[IPFS-START] swarm.key present — private network mode active"

# ── 3. Remove ALL public bootstrap nodes ──────────────────────────────────────
# This guarantees zero connectivity to the public IPFS network.
# init-ipfs.sh adds internal peers after startup.
echo "[IPFS-START] Removing all public bootstrap nodes..."
ipfs bootstrap rm --all
echo "[IPFS-START] Public bootstrap list cleared."

# ── 4. Network configuration ──────────────────────────────────────────────────

# Gateway: listen on loopback only (no external HTTP gateway access)
ipfs config Addresses.Gateway /ip4/127.0.0.1/tcp/8080

# API: listen on all interfaces within the Docker network
ipfs config Addresses.API /ip4/0.0.0.0/tcp/5001

# Swarm: listen on all interfaces so other containers can connect
ipfs config Addresses.Swarm --json '[
  "/ip4/0.0.0.0/tcp/4001",
  "/ip4/0.0.0.0/udp/4001/quic",
  "/ip4/0.0.0.0/udp/4001/quic-v1"
]'

# ── 5. Disable public discovery mechanisms ────────────────────────────────────

# Disable mDNS — we use explicit bootstrap peers only
ipfs config --json Discovery.MDNS.Enabled false

# Announce only internal addresses; filter out routable public addresses
ipfs config --json Swarm.AddrFilters '[
  "/ip4/0.0.0.0/ipcidr/0",
  "/ip6/::/ipcidr/0"
]'

# ── 6. Restrict API CORS to internal callers only ─────────────────────────────
ipfs config --json API.HTTPHeaders.Access-Control-Allow-Origin '["http://localhost:3100","http://health-server:3100"]'
ipfs config --json API.HTTPHeaders.Access-Control-Allow-Methods '["PUT","POST","GET"]'

# ── 7. Resource limits (server profile already sets conservative defaults) ────
ipfs config --json Swarm.ConnMgr.LowWater  50
ipfs config --json Swarm.ConnMgr.HighWater 100

echo "[IPFS-START] Bootstrap peers cleared — starting daemon in private network mode"
echo "[IPFS-START] LIBP2P_FORCE_PNET=${LIBP2P_FORCE_PNET}"

# ── 8. Start daemon ───────────────────────────────────────────────────────────
# --routing=none  : disable DHT / public routing entirely
# --migrate=true  : auto-migrate repo if version bumped
# --enable-gc     : enable garbage collection
exec ipfs daemon --migrate=true --enable-gc --routing=none
