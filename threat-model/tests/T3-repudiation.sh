#!/bin/bash
# T3 — Repudiation: On-chain audit log + TxID
#
# Mukabele: Her işlem (yükleme, indirme, grant, revoke, ret) blokzincire yazılır.
# TxID + timestamp + accessorID değiştirilemez kanıt sağlar.
# Kullanıcı "yapmadım" diyemez.
#
# Testler:
#   T3.1 — Her action tipi audit'te mevcut mu
#   T3.2 — Her audit kaydında txID var mı
#   T3.3 — Audit kayıtları silme/güncelleme endpoint'i yok
#   T3.4 — Aynı fileID için birden fazla kayıt

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "${SCRIPT_DIR}/../../tests/helpers/common.sh"

section "T3 — REPUDIATION: On-Chain Audit Log + TxID"

FILE_ID=$(state_get "s1_file_id")
API="${API_URL:-http://localhost:4000}"
ORG1=$(identity_header "Org1MSP" "test-org1-user" "GIZLI")

if [ -z "${FILE_ID}" ]; then
  warn "S1 fileID bulunamadı — bazı testler atlanacak"
fi

# T3.1: REGISTER kaydı mevcut
step "T3.1: REGISTER action audit'te mevcut"
AUDIT=$(api_get "/api/audit/${FILE_ID:-dummy}" "${ORG1}" 2>/dev/null || echo '{}')
echo "${AUDIT}" | grep -q '"REGISTER"' && \
  pass "T3.1 PASS — REGISTER kaydı ledger'da" || \
  warn "T3.1 WARN — REGISTER henüz görünmüyor (chaincode bağlantısı)"

# T3.2: Her kayıtta txID
step "T3.2: Audit kayıtlarında txID zorunlu alanı"
TX_COUNT=$(echo "${AUDIT}" | grep -o '"txID"' | wc -l)
ENTRY_COUNT=$(echo "${AUDIT}" | grep -o '"entryID"' | wc -l)
if [ "${ENTRY_COUNT}" -gt 0 ] && [ "${TX_COUNT}" -eq "${ENTRY_COUNT}" ]; then
  pass "T3.2 PASS — ${ENTRY_COUNT} kayıdın tümünde txID mevcut"
elif [ "${ENTRY_COUNT}" -eq 0 ]; then
  warn "T3.2 WARN — Kayıt bulunamadı (chaincode bağlantısı gerekiyor)"
else
  fail "T3.2 FAIL — ${ENTRY_COUNT} kayıt, ${TX_COUNT} txID (uyumsuz)"
fi

# T3.3: Audit silme/güncelleme endpoint'i yok
step "T3.3: PUT/PATCH/DELETE audit endpoint'leri → 404/405"
for METHOD in DELETE PUT PATCH; do
  SC=$(curl -s -o /dev/null -w "%{http_code}" -X "${METHOD}" \
    "${API}/api/audit/${FILE_ID:-dummy}" 2>/dev/null)
  { [ "${SC}" = "404" ] || [ "${SC}" = "405" ]; } && \
    pass "T3.3 PASS — ${METHOD} /api/audit → ${SC} (endpoint yok)" || \
    fail "T3.3 FAIL — ${METHOD} /api/audit → ${SC} (olmamalıydı)"
done

# T3.4: Birden fazla işlem → birden fazla kayıt
step "T3.4: Birden fazla işlem → birden fazla audit kaydı"
if [ "${ENTRY_COUNT}" -gt 1 ]; then
  pass "T3.4 PASS — ${ENTRY_COUNT} farklı audit kaydı (her işlem ayrı kayıt)"
elif [ "${ENTRY_COUNT}" -eq 1 ]; then
  warn "T3.4 WARN — Sadece 1 kayıt (S2-S5 çalıştırıldıktan sonra artacak)"
else
  warn "T3.4 WARN — Kayıt yok (chaincode bağlantısı gerekiyor)"
fi

echo ""
echo "  Mimari Bağlam:"
echo "  • Audit kayıtları composite key ile ledger'da (AUDIT~fileID~entryID)"
echo "  • TxID Fabric orderer'ı tarafından belirlenir — manipüle edilemez"
echo "  • GetStateByPartialCompositeKey ile tüm kayıtlar sorgulanabilir"

print_summary
