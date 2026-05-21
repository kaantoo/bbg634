#!/bin/bash
# run-all.sh — BBG677 Test Senaryolari S1-S5 Ana Kosturucu
# Rapor Bölüm 6.2 ile birebir test senaryolari
#
# Kullanim:
#   ./run-all.sh              — Tüm senaryolar
#   ./run-all.sh s1 s3        — Sadece belirtilen senaryolar
#   API_URL=http://... ./run-all.sh  — Farkli backend URL

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RESULTS_DIR="${SCRIPT_DIR}/results"
STATE_FILE="${RESULTS_DIR}/test-state.json"
LOG_FILE="${RESULTS_DIR}/test-run-$(date '+%Y%m%d-%H%M%S').log"

mkdir -p "${RESULTS_DIR}"
export STATE_DIR="${RESULTS_DIR}"
export API_URL="${API_URL:-http://localhost:4000}"

# Color codes
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; BOLD='\033[1m'; NC='\033[0m'

echo -e "${BOLD}"
echo "+======================================================+"
echo "|   BBG677 -- Entegrasyon Test Senaryolari S1-S5       |"
echo "|   Rapor Bölüm 6.2 -- $(date '+%Y-%m-%d %H:%M:%S')         |"
echo "+======================================================+"
echo -e "${NC}"
echo "  Backend: ${API_URL}"
echo "  Log:     ${LOG_FILE}"
echo ""

# Verify backend is reachable before running any scenarios
HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" "${API_URL}/health" 2>/dev/null || echo "000")
if [ "${HTTP_STATUS}" != "200" ]; then
  echo -e "${RED}[ERROR] Backend erişilemiyor: ${API_URL} (HTTP ${HTTP_STATUS})${NC}"
  echo "        Backend baslatın: cd backend && node src/server.js"
  exit 1
fi
echo -e "${BLUE}[INFO]${NC} Backend erişilebilir (HTTP ${HTTP_STATUS})"
echo ""

# Reset shared state for a full fresh run (no args = run all)
if [ $# -eq 0 ]; then
  rm -f "${STATE_FILE}"
  echo -e "${YELLOW}Test durumu sıfırlandı (tam koşturma)${NC}"
  echo ""
fi

# Ordered scenario list
SCENARIOS=("s1" "s2" "s3" "s4" "s5")

# If specific scenarios were requested, override the list
if [ $# -gt 0 ]; then
  SCENARIOS=("$@")
fi

TOTAL_PASS=0
TOTAL_FAIL=0
TOTAL_SCENARIOS=0

for SC in "${SCENARIOS[@]}"; do
  # Find the matching script file (glob)
  SC_FILE=""
  for F in "${SCRIPT_DIR}/scenarios/${SC}-"*.sh; do
    [ -f "${F}" ] && SC_FILE="${F}" && break
  done

  if [ -z "${SC_FILE}" ]; then
    echo -e "${YELLOW}[SKIP] ${SC} — script bulunamadı (${SCRIPT_DIR}/scenarios/${SC}-*.sh)${NC}"
    continue
  fi

  TOTAL_SCENARIOS=$((TOTAL_SCENARIOS + 1))
  echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${BOLD}Senaryo: $(basename "${SC_FILE}")${NC}"
  echo ""

  # Run scenario — capture output to log AND stdout; check exit code
  if bash "${SC_FILE}" 2>&1 | tee -a "${LOG_FILE}"; then
    TOTAL_PASS=$((TOTAL_PASS + 1))
    echo -e "\n${GREEN}${BOLD}[${SC^^}] TAMAMLANDI${NC}"
  else
    TOTAL_FAIL=$((TOTAL_FAIL + 1))
    echo -e "\n${RED}${BOLD}[${SC^^}] BASARISIZ${NC}"
  fi
  echo ""
done

# ── Genel Özet ───────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}+======================================================+${NC}"
echo -e "${BOLD}|                   GENEL SONUÇ                        |${NC}"
echo -e "${BOLD}+======================================================+${NC}"
echo ""
echo "  Çalıştırılan senaryo : ${TOTAL_SCENARIOS}"
echo -e "  ${GREEN}Başarılı             : ${TOTAL_PASS}${NC}"
echo -e "  ${RED}Başarısız            : ${TOTAL_FAIL}${NC}"
echo ""
echo "  Log dosyası: ${LOG_FILE}"
echo ""

if [ "${TOTAL_FAIL}" -eq 0 ]; then
  echo -e "${GREEN}${BOLD}Tüm test senaryolari başarıyla tamamlandı!${NC}"
else
  echo -e "${RED}${BOLD}${TOTAL_FAIL} senaryo başarısız!${NC}"
fi

exit "${TOTAL_FAIL}"
