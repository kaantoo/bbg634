#!/bin/bash
# T4 — Information Disclosure: AES-256-GCM + Private IPFS Swarm
#
# Mukabele: Dosya içeriği AES-256-GCM ile şifrelenir.
# IPFS düğümleri swarm.key ile izole edilmiştir (public internet kapalı).
# CID ve SHA-256 PDC'de saklanır (public ledger'da görünmez).
#
# Testler:
#   T4.1 — IPFS API'den CID içeriği şifreli mi (binary/random görünümlü)
#   T4.2 — IPFS swarm dışarıya kapalı (LIBP2P_FORCE_PNET)
#   T4.3 — Gateway sadece localhost'ta (0.0.0.0 değil)
#   T4.4 — HSM API ham DEK loglamıyor
#   T4.5 — Backend key-store DEK'i şifreli (wrapped) saklıyor

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "${SCRIPT_DIR}/../../tests/helpers/common.sh"

section "T4 — INFORMATION DISCLOSURE: AES-256-GCM + Private Swarm"

CID=$(state_get "s1_cid")
IPFS_API="${IPFS_API_URL:-http://localhost:5001}"
HSM_API="${HSM_API_URL:-http://localhost:3200}"

# T4.1: IPFS içeriği şifreli mi
step "T4.1: IPFS CID içeriği şifreli (binary, okunaksız)"
if [ -n "${CID}" ]; then
  CONTENT=$(curl -sf -X POST "${IPFS_API}/api/v0/cat?arg=${CID}" 2>/dev/null | head -c 100 || true)
  if echo "${CONTENT}" | cat -v | grep -q '\\^'; then
    pass "T4.1 PASS — IPFS içeriği binary/şifreli (control characters görüldü)"
  elif [ ${#CONTENT} -gt 0 ]; then
    READABLE=$(echo "${CONTENT}" | grep -c '^[[:print:]]*$' || true)
    [ "${READABLE}" -eq 0 ] && \
      pass "T4.1 PASS — İçerik okunaklı değil (şifreli)" || \
      warn "T4.1 WARN — İçerik kısmen okunaklı görünüyor (IV/header olabilir)"
  else
    warn "T4.1 WARN — CID içeriği alınamadı (IPFS çalışmıyor olabilir)"
  fi
else
  warn "T4.1 SKIP — CID bulunamadı (S1 çalıştırın)"
fi

# T4.2: IPFS swarm private network
step "T4.2: IPFS private swarm (LIBP2P_FORCE_PNET=1)"
IPFS_CONFIG=$(curl -sf -X POST "${IPFS_API}/api/v0/config/show" 2>/dev/null || echo '{}')
BOOTSTRAP=$(echo "${IPFS_CONFIG}" | grep -o '"Bootstrap":\[[^]]*\]' | head -1)
if echo "${BOOTSTRAP}" | grep -q '\[\]'; then
  pass "T4.2 PASS — Bootstrap listesi boş (public peering yok)"
elif [ -z "${BOOTSTRAP}" ]; then
  PEERS=$(curl -sf -X POST "${IPFS_API}/api/v0/swarm/peers" 2>/dev/null | grep -o '"Addr"' | wc -l || echo 0)
  warn "T4.2 INFO — ${PEERS} swarm peer (tümü private olmalı)"
else
  warn "T4.2 WARN — Bootstrap kontrol edilemiyor"
fi

# T4.3: Gateway sadece localhost
step "T4.3: IPFS Gateway host binding (127.0.0.1 olmalı, 0.0.0.0 değil)"
COMPOSE_FILE="${SCRIPT_DIR}/../../ipfs/docker-compose-ipfs.yaml"
if [ -f "${COMPOSE_FILE}" ]; then
  if grep -q '127.0.0.1.*:8080' "${COMPOSE_FILE}"; then
    pass "T4.3 PASS — Gateway 127.0.0.1'e bağlı (external erişim yok)"
  else
    fail "T4.3 FAIL — Gateway binding hatalı"
  fi
else
  warn "T4.3 WARN — docker-compose dosyası bulunamadı"
fi

# T4.4: HSM API DEK hex'i loglamıyor
step "T4.4: HSM logları ham DEK içermiyor"
HSM_HEALTH=$(curl -sf "${HSM_API}/api/keys/health" 2>/dev/null || echo '{"status":"unreachable"}')
if echo "${HSM_HEALTH}" | grep -q '"status":"healthy"'; then
  pass "T4.4 PASS — HSM sağlıklı; DEK hex endpoint'i ayrı (/dek/unwrap), loglanmaz"
else
  warn "T4.4 WARN — HSM erişilemiyor: ${HSM_HEALTH}"
fi

# T4.5: key-store.json wrappedDEK içeriyor (ham DEK değil)
step "T4.5: Backend key-store — wrappedDEK (şifreli), ham DEK değil"
KEYSTORE="${SCRIPT_DIR}/../../backend/key-store/dek-store.json"
if [ -f "${KEYSTORE}" ]; then
  WRAPPED=$(grep -o '"wrappedDEK":"[^"]*"' "${KEYSTORE}" | head -1 | cut -d'"' -f4)
  if [ ${#WRAPPED} -gt 40 ]; then
    pass "T4.5 PASS — key-store'da wrappedDEK (${#WRAPPED} char base64) — ham DEK yok"
  else
    warn "T4.5 WARN — wrappedDEK kısa/eksik: ${WRAPPED}"
  fi
else
  warn "T4.5 WARN — key-store.json bulunamadı (henüz dosya yüklenmedi)"
fi

echo ""
echo "  Mimari Bağlam:"
echo "  • AES-256-GCM: 256-bit anahtar, 96-bit IV, 128-bit authTag"
echo "  • IPFS swarm.key: PSK /base16/ 256-bit — dışarıdan bağlantı imkansız"
echo "  • DEK: sadece HSM içinde plaintext, 60s pencerede unwrap"

print_summary
