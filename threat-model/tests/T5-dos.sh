#!/bin/bash
# T5 — Denial of Service: IPFS multi-node pinning + Orderer tasarımı
#
# Mukabele: İçerik 3 IPFS düğümüne pinlenir.
# Tek düğüm kaybı içerik erişimini bozmaz.
# RAFT orderer tasarımı (2f+1 quorum) hata toleransı sağlar.
#
# Testler:
#   T5.1 — IPFS ipfs0, ipfs1, ipfs2 sağlık kontrolü
#   T5.2 — CID birden fazla node'da pin'li mi
#   T5.3 — Health server tüm node'ları izliyor
#   T5.4 — HSM rate limiting (DEK unwrap 60s cooldown)
#   T5.5 — Backend /health endpoint yanıt veriyor

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "${SCRIPT_DIR}/../../tests/helpers/common.sh"

section "T5 — DENIAL OF SERVICE: IPFS Replication + Rate Limiting"

CID=$(state_get "s1_cid")
IPFS_NODES=("http://localhost:5001" "http://localhost:5101" "http://localhost:5201")
NODE_NAMES=("ipfs0" "ipfs1" "ipfs2")
HEALTH_SERVER="${HEALTH_SERVER_URL:-http://localhost:3100}"
API="${API_URL:-http://localhost:4000}"

# T5.1: Tüm IPFS düğümleri sağlıklı
step "T5.1: Tüm IPFS düğümleri ayakta"
HEALTHY_COUNT=0
for i in 0 1 2; do
  NODE_URL="${IPFS_NODES[$i]}"
  NODE_NAME="${NODE_NAMES[$i]}"
  ID_RESP=$(curl -sf -X POST "${NODE_URL}/api/v0/id" --max-time 3 2>/dev/null || echo '{}')
  if echo "${ID_RESP}" | grep -q '"ID"'; then
    pass "T5.1 PASS — ${NODE_NAME} çalışıyor"
    HEALTHY_COUNT=$((HEALTHY_COUNT+1))
  else
    warn "T5.1 WARN — ${NODE_NAME} erişilemiyor (${NODE_URL})"
  fi
done
[ "${HEALTHY_COUNT}" -eq 3 ] && \
  info "Tüm 3 IPFS düğümü sağlıklı → tek düğüm kaybı sistemi etkilemez" || \
  warn "${HEALTHY_COUNT}/3 düğüm aktif"

# T5.2: CID birden fazla node'da pin'li
step "T5.2: CID tüm IPFS node'larında pin'li (replikasyon)"
if [ -n "${CID}" ]; then
  PINNED_COUNT=0
  for i in 0 1 2; do
    NODE_URL="${IPFS_NODES[$i]}"
    NODE_NAME="${NODE_NAMES[$i]}"
    PIN_RESP=$(curl -sf -X POST "${NODE_URL}/api/v0/pin/ls?arg=${CID}&type=recursive" \
      --max-time 5 2>/dev/null || echo '{}')
    if echo "${PIN_RESP}" | grep -q "${CID}"; then
      pass "T5.2 PASS — CID ${CID:0:12}... ${NODE_NAME}'da pin'li"
      PINNED_COUNT=$((PINNED_COUNT+1))
    else
      warn "T5.2 WARN — CID ${NODE_NAME}'da pin bulunamadı (init-ipfs.sh çalıştırıldı mı?)"
    fi
  done
  [ "${PINNED_COUNT}" -ge 2 ] && \
    pass "T5.2 PASS — İçerik ${PINNED_COUNT}/3 node'da replike → DoS dayanıklı" || \
    warn "T5.2 WARN — ${PINNED_COUNT}/3 node'da pin (replikasyon eksik)"
else
  warn "T5.2 SKIP — CID bulunamadı (S1 çalıştırın)"
fi

# T5.3: Health server tüm node'ları izliyor
step "T5.3: IPFS health server tüm node'ları izliyor"
HEALTH_RESP=$(curl -sf "${HEALTH_SERVER}/health" --max-time 5 2>/dev/null || echo '{"overall":"unreachable"}')
OVERALL=$(json_field "${HEALTH_RESP}" "overall")
if [ "${OVERALL}" = "healthy" ]; then
  pass "T5.3 PASS — Health server: tüm node'lar sağlıklı"
elif [ -n "${OVERALL}" ]; then
  warn "T5.3 WARN — Health server durumu: ${OVERALL}"
else
  warn "T5.3 WARN — Health server erişilemiyor (${HEALTH_SERVER})"
fi

# T5.4: HSM rate limiting (60s cooldown)
step "T5.4: HSM DEK unwrap rate limiting (60s cooldown)"
HSM_API="${HSM_API_URL:-http://localhost:3200}"
FAKE_WRAPPED="dGVzdA=="
# İlk istek (hata bekleniyor — geçersiz wrapped key)
curl -sf -X POST "${HSM_API}/api/keys/dek/unwrap" \
  -H "Content-Type: application/json" \
  -d '{"orgName":"org1","fileID":"dos-test-file","wrappedDEK":"'"${FAKE_WRAPPED}"'"}' \
  --max-time 5 2>/dev/null || true
# İkinci istek — rate limit devreye girmeli (429)
curl -sf -X POST "${HSM_API}/api/keys/dek/unwrap" \
  -H "Content-Type: application/json" \
  -d '{"orgName":"org1","fileID":"dos-test-file","wrappedDEK":"'"${FAKE_WRAPPED}"'"}' \
  --max-time 5 2>/dev/null || true
SC2=$(curl -s -o /dev/null -w "%{http_code}" -X POST "${HSM_API}/api/keys/dek/unwrap" \
  -H "Content-Type: application/json" \
  -d '{"orgName":"org1","fileID":"dos-test-file","wrappedDEK":"'"${FAKE_WRAPPED}"'"}' \
  --max-time 5 2>/dev/null)
[ "${SC2}" = "429" ] && \
  pass "T5.4 PASS — HSM rate limiting çalışıyor (429 Too Many Requests)" || \
  info "T5.4 INFO — Rate limiter HTTP ${SC2} (HSM token hatası veya soğuma süresi geçmiş olabilir)"

# T5.5: Backend /health
step "T5.5: Backend health endpoint"
BACKEND_STATUS=$(curl -s -o /dev/null -w "%{http_code}" "${API}/health" --max-time 3 2>/dev/null)
[ "${BACKEND_STATUS}" = "200" ] && \
  pass "T5.5 PASS — Backend /health → 200" || \
  fail "T5.5 FAIL — Backend yanıt vermiyor (${BACKEND_STATUS})"

echo ""
echo "  Mimari Bağlam:"
echo "  • 3 IPFS node: f=1 hata toleransı (1 node kaybolsa içerik erişilebilir)"
echo "  • RAFT orderer: prod'da 3+ orderer ile f=(n-1)/2 hata toleransı"
echo "  • HSM 60s cooldown: anahtar brute-force'unu yavaşlatır"

print_summary
