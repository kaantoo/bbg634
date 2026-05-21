#!/bin/bash
# health-check.sh — Check SoftHSM and KMIP API health
set -e

HSM_API_URL="${HSM_API_URL:-http://localhost:3200}"
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'

echo ""
echo "═══════════════════════════════════════════"
echo "  BBG677 HSM Health Check — $(date '+%Y-%m-%d %H:%M:%S')"
echo "═══════════════════════════════════════════"
echo ""

# 1. Docker container status
echo "Container Status:"
if docker inspect bbg677_hsm --format '{{.State.Status}}' 2>/dev/null | grep -q "running"; then
    echo -e "  ${GREEN}[RUNNING]${NC}  bbg677_hsm"
else
    echo -e "  ${RED}[NOT RUNNING]${NC}  bbg677_hsm"
fi

# 2. KMIP API health endpoint
echo ""
echo "KMIP API Health:"
HEALTH=$(curl -sf "${HSM_API_URL}/api/keys/health" 2>/dev/null || echo '{"status":"unreachable"}')
STATUS=$(echo "${HEALTH}" | grep -o '"status":"[^"]*"' | cut -d'"' -f4)
if [ "${STATUS}" = "healthy" ]; then
    echo -e "  ${GREEN}[HEALTHY]${NC}  ${HSM_API_URL}/api/keys/health"
else
    echo -e "  ${RED}[${STATUS^^}]${NC}  ${HSM_API_URL}/api/keys/health"
    echo "  Response: ${HEALTH}"
fi

# 3. Token status from inside container
echo ""
echo "SoftHSM Token Status:"
docker exec bbg677_hsm softhsm2-util --show-slots 2>/dev/null | grep -E "Slot|Label|Initialized" || \
    echo -e "  ${YELLOW}[WARN]${NC}  Cannot read token list (container not running?)"

# 4. Key hierarchy info
echo ""
echo "Key Hierarchy:"
HIERARCHY=$(curl -sf "${HSM_API_URL}/api/keys/hierarchy" 2>/dev/null | \
    grep -o '"label":"[^"]*"' | cut -d'"' -f4 | tr '\n' ', ' || echo "N/A")
echo "  Keys: ${HIERARCHY}"

echo ""
echo "═══════════════════════════════════════════"
