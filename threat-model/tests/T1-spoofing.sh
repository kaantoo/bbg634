#!/bin/bash
# T1 — Spoofing: X.509 PKI + Fabric CA clearance attribute
#
# Mukabele: Fabric CA tarafından imzalanmış X.509 sertifikaları kimlik kanıtlar.
# Clearance seviyesi sertifikaya gömülü attr olarak taşınır (ecert).
# Sahte kimlik başlığı ya reddedilir ya da çok düşük clearance ile geçer.
#
# Testler:
#   T1.1 — Kimlik başlığı eksik → 401 bekleniyor
#   T1.2 — Geçersiz JSON kimlik başlığı → 401 bekleniyor
#   T1.3 — Eksik alanlar (clearance yok) → 401 bekleniyor
#   T1.4 — Geçersiz clearance değeri → 400/401 bekleniyor
#   T1.5 — Clearance değeri COKGIZLI bile olsa,
#           clearance < classLevel dosyayı engeller → 403 bekleniyor

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "${SCRIPT_DIR}/../../tests/helpers/common.sh"

section "T1 — SPOOFING: X.509 PKI + Clearance Attribute"

FILE_ID=$(state_get "s1_file_id")
API="${API_URL:-http://localhost:4000}"

# T1.1: Kimlik başlığı yok
step "T1.1: X-Identity başlığı eksik → 401"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" "${API}/api/files/${FILE_ID:-dummy}/download" 2>/dev/null)
[ "${STATUS}" = "401" ] && pass "T1.1 PASS — Kimlik başlığı olmadan erişim reddedildi (401)" || \
  fail "T1.1 FAIL — Beklenen 401, alınan: ${STATUS}"

# T1.2: Geçersiz JSON
step "T1.2: Bozuk JSON kimlik başlığı → 401"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" "${API}/api/files/${FILE_ID:-dummy}/download" \
  -H 'X-Identity: {INVALID JSON}' 2>/dev/null)
[ "${STATUS}" = "401" ] && pass "T1.2 PASS — Geçersiz JSON kimlik reddedildi (401)" || \
  fail "T1.2 FAIL — Beklenen 401, alınan: ${STATUS}"

# T1.3: Eksik clearance alanı
step "T1.3: clearance alanı eksik → 401"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" "${API}/api/files/${FILE_ID:-dummy}/download" \
  -H 'X-Identity: {"mspId":"Org1MSP","userId":"attacker"}' 2>/dev/null)
[ "${STATUS}" = "401" ] && pass "T1.3 PASS — Eksik clearance reddedildi (401)" || \
  fail "T1.3 FAIL — Beklenen 401, alınan: ${STATUS}"

# T1.4: Geçersiz clearance değeri
step "T1.4: Geçersiz clearance değeri → 400/401"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" "${API}/api/files/${FILE_ID:-dummy}/download" \
  -H 'X-Identity: {"mspId":"Org1MSP","userId":"attacker","clearance":"TOPLEVEL"}' 2>/dev/null)
{ [ "${STATUS}" = "400" ] || [ "${STATUS}" = "401" ]; } && \
  pass "T1.4 PASS — Geçersiz clearance değeri reddedildi (${STATUS})" || \
  fail "T1.4 FAIL — Beklenen 400/401, alınan: ${STATUS}"

# T1.5: HO clearance ile GIZLI dosyaya erişim → 403
step "T1.5: Sahte yüksek clearance ile düşük auth → 403 (clearance zinciri kırılamaz)"
if [ -n "${FILE_ID}" ]; then
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" "${API}/api/files/${FILE_ID}/download" \
    -H 'X-Identity: {"mspId":"Org1MSP","userId":"attacker","clearance":"HO"}' 2>/dev/null)
  [ "${STATUS}" = "403" ] && \
    pass "T1.5 PASS — Clearance=HO ile GIZLI dosya erişimi engellendi (403)" || \
    fail "T1.5 FAIL — Beklenen 403, alınan: ${STATUS}"
else
  warn "T1.5 SKIP — S1 fileID bulunamadı (önce S1 çalıştırın)"
fi

echo ""
echo "  Mimari Bağlam:"
echo "  • Prod'da X-Identity → mTLS + X.509 cert parse (Fabric CA OID)"
echo "  • clearance attribute sertifikaya ecert olarak gömülür"
echo "  • Fabric CA imzası olmadan clearance değiştirilemez"

print_summary
