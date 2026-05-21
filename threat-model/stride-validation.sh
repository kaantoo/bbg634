#!/bin/bash
# stride-validation.sh — BBG677 STRIDE Tehdit Modeli Doğrulama Koşturucusu
# Rapor Bölüm 5.7 — STRIDE metodolojisi
#
# Kullanım:
#   ./stride-validation.sh              — Tüm STRIDE kategorileri
#   ./stride-validation.sh T1 T3 T6    — Seçili kategoriler
#   API_URL=http://... ./stride-validation.sh

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RESULTS_DIR="${SCRIPT_DIR}/../tests/results"
export STATE_DIR="${RESULTS_DIR}"
export API_URL="${API_URL:-http://localhost:4000}"
export IPFS_API_URL="${IPFS_API_URL:-http://localhost:5001}"
export HSM_API_URL="${HSM_API_URL:-http://localhost:3200}"
export HEALTH_SERVER_URL="${HEALTH_SERVER_URL:-http://localhost:3100}"

LOG_FILE="${RESULTS_DIR}/stride-$(date '+%Y%m%d-%H%M%S').log"
mkdir -p "${RESULTS_DIR}"

BOLD='\033[1m'
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${BOLD}"
echo "╔══════════════════════════════════════════════════════════════╗"
echo "║   BBG677 — STRIDE Tehdit Modeli Doğrulaması                  ║"
printf "║   Rapor Bölüm 5.7 — %-38s ║\n" "$(date '+%Y-%m-%d %H:%M:%S')"
echo "╚══════════════════════════════════════════════════════════════╝"
echo -e "${NC}"

echo "  S — Spoofing        → X.509 PKI + Fabric CA clearance attr"
echo "  T — Tampering       → SHA-256 + Fabric immutable ledger"
echo "  R — Repudiation     → On-chain audit log + TxID"
echo "  I — Info Disclosure → AES-256-GCM + private IPFS swarm"
echo "  D — DoS             → IPFS multi-node pinning + rate limiting"
echo "  E — Elevation       → Endorsement policy + RBAC + PDC"
echo ""
echo "  API: ${API_URL}  |  Log: ${LOG_FILE}"
echo ""

declare -A CATEGORIES
CATEGORIES["T1"]="Spoofing        | X.509 + Clearance"
CATEGORIES["T2"]="Tampering       | SHA-256 + Immutable"
CATEGORIES["T3"]="Repudiation     | Audit Log + TxID"
CATEGORIES["T4"]="Info Disclosure | AES-256-GCM + Swarm"
CATEGORIES["T5"]="DoS             | Replication + Rate"
CATEGORIES["T6"]="Elevation       | RBAC + Endorsement"

SELECTED=("T1" "T2" "T3" "T4" "T5" "T6")
if [ $# -gt 0 ]; then
  SELECTED=("$@")
fi

TOTAL_PASS=0
TOTAL_FAIL=0
TOTAL_CATS=0
declare -A CAT_STATUS

for CAT in "${SELECTED[@]}"; do
  SCRIPT_GLOB="${SCRIPT_DIR}/tests/${CAT}-*.sh"
  SCRIPT=$(ls ${SCRIPT_GLOB} 2>/dev/null | head -1)
  if [ -z "${SCRIPT}" ]; then
    echo -e "${YELLOW}[SKIP] ${CAT} — script bulunamadı${NC}"
    continue
  fi

  TOTAL_CATS=$((TOTAL_CATS+1))
  echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${BOLD}${CYAN}  [${CAT}] ${CATEGORIES[${CAT}]:-${CAT}}${NC}"
  echo ""

  set +e
  bash "${SCRIPT}" 2>&1 | tee -a "${LOG_FILE}"
  EXIT_CODE=${PIPESTATUS[0]}
  set -e

  if [ "${EXIT_CODE}" -eq 0 ]; then
    TOTAL_PASS=$((TOTAL_PASS+1))
    CAT_STATUS["${CAT}"]="DOGRULANDI"
    echo -e "\n${GREEN}${BOLD}  [${CAT}] DOGRULANDI${NC}"
  else
    TOTAL_FAIL=$((TOTAL_FAIL+1))
    CAT_STATUS["${CAT}"]="BASARISIZ"
    echo -e "\n${RED}${BOLD}  [${CAT}] DOGRULANAMADI${NC}"
  fi
  echo ""
done

# Final STRIDE matrisi
echo ""
echo -e "${BOLD}╔════════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BOLD}║              STRIDE DOGRULAMA MATRISI                          ║${NC}"
echo -e "${BOLD}╚════════════════════════════════════════════════════════════════╝${NC}"
echo ""
printf "  %-6s %-18s %-35s %s\n" "KAT." "TEHDIT" "MUKABELE" "DURUM"
echo "  ──────────────────────────────────────────────────────────────"
printf "  %-6s %-18s %-35s %s\n" "S" "Spoofing" "X.509 PKI + clearance ecert" "Test T1"
printf "  %-6s %-18s %-35s %s\n" "T" "Tampering" "SHA-256 + Fabric append-only" "Test T2"
printf "  %-6s %-18s %-35s %s\n" "R" "Repudiation" "On-chain audit + TxID" "Test T3"
printf "  %-6s %-18s %-35s %s\n" "I" "Info Disclosure" "AES-256-GCM + private swarm" "Test T4"
printf "  %-6s %-18s %-35s %s\n" "D" "DoS" "IPFS replikasyon + rate limit" "Test T5"
printf "  %-6s %-18s %-35s %s\n" "E" "Elevation" "RBAC + endorsement + PDC" "Test T6"
echo ""
echo "  ──────────────────────────────────────────────────────────────"
echo "  Toplam kategori  : ${TOTAL_CATS}"
echo -e "  ${GREEN}Dogrulanan       : ${TOTAL_PASS}${NC}"
echo -e "  ${RED}Basarisiz        : ${TOTAL_FAIL}${NC}"
echo "  Log dosyasi      : ${LOG_FILE}"
echo ""

if [ "${TOTAL_FAIL}" -eq 0 ] && [ "${TOTAL_CATS}" -gt 0 ]; then
  echo -e "${GREEN}${BOLD}  Tum STRIDE kategorileri dogrulandi! BBG677 tehdit modeli gecerli.${NC}"
else
  echo -e "${RED}${BOLD}  ${TOTAL_FAIL} kategori dogrulanamadi. Detaylar icin log inceleyiniz.${NC}"
fi

echo ""
echo "  Rapor Referansi: BBG677 Boelum 5.7 — STRIDE Tehdit Modeli"
echo "  Metodoloji: Microsoft STRIDE (Spoofing/Tampering/Repudiation/"
echo "              Information Disclosure/Denial of Service/Elevation)"
echo ""

exit "${TOTAL_FAIL}"
