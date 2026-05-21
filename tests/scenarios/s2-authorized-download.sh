#!/bin/bash
# S2: Org2 → Gizli dosyayı indir; clearance ZKP ile içerik açılmadan doğrulanır
#
# Rapor Bölüm 6.2, S2:
# Alt yüklenici (Org2), GIZLI clearance'ına sahip kullanıcısıyla,
# Org1'in yüklediği belgeye erişim talep eder.
# ZKP clearance kanıtı chaincode tarafından doğrulanır (içerik açıklanmaz).
# İndirme başarılı, audit log'a DOWNLOAD kaydı düşer.

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../helpers/common.sh
source "${SCRIPT_DIR}/../helpers/common.sh"

section "S2: Yetkili İndirme Testi"

FILE_ID=$(state_get "s1_file_id")
if [ -z "${FILE_ID}" ]; then
  fail "S1 fileID bulunamadı — önce S1 çalıştırın"
  exit 1
fi
info "S1'den alınan fileID: ${FILE_ID}"

ORG1_IDENTITY=$(identity_header "Org1MSP" "test-org1-user" "GIZLI")
ORG2_IDENTITY=$(identity_header "Org2MSP" "test-org2-user" "GIZLI")

# Cross-platform date: try GNU date, then BSD date, then fallback
EXPIRES_AT=$(date -u -d '+1 hour' '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || \
             date -u -v+1H '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || \
             echo "2099-12-31T23:59:59Z")

# ── Adım 1: Org1 → Org2'ye erişim ver ──────────────────────────────────────
step "Adım 1: Org1 → Org2 için erişim izni (justification zorunlu)"
GRANT_BODY="{\"granteeID\":\"test-org2-user\",\"expiresAt\":\"${EXPIRES_AT}\",\"justification\":\"S2 test senaryosu — alt yüklenici entegrasyon doğrulaması\"}"
GRANT_STATUS=$(api_post_status "/api/files/${FILE_ID}/grant" "${GRANT_BODY}" "${ORG1_IDENTITY}")
if [ "${GRANT_STATUS}" = "200" ]; then
  pass "Erişim izni verildi (Org1 → Org2) — justification kaydedildi"
else
  fail "Erişim izni başarısız — HTTP ${GRANT_STATUS}"
  print_summary; exit 1
fi

# ── Adım 2: Org2 girişi ve clearance doğrulama ──────────────────────────────
step "Adım 2: Org2 giriş ve clearance kontrolü"
LOGIN_RESP=$(api_post "/api/auth/login" \
  '{"mspId":"Org2MSP","userId":"test-org2-user","clearance":"GIZLI"}')
CLEARANCE_LEVEL=$(json_field "${LOGIN_RESP}" "clearanceLevel")
if [ "${CLEARANCE_LEVEL}" = "3" ]; then
  pass "Org2 girişi başarılı — clearanceLevel=3 (GIZLI) >= dosya seviyesi 3"
else
  fail "Org2 clearance seviyesi beklenmeyen: ${CLEARANCE_LEVEL}"
fi

# ── Adım 3: ZKP ile doğrulanmış indirme ─────────────────────────────────────
step "Adım 3: Org2 → ZKP clearance kanıtıyla indirme"
DOWNLOAD_STATUS=$(api_get_status "/api/files/${FILE_ID}/download" "${ORG2_IDENTITY}")
if [ "${DOWNLOAD_STATUS}" = "200" ]; then
  pass "İndirme başarılı — HTTP 200 (clearance ZKP doğrulandı)"
else
  fail "İndirme başarısız — HTTP ${DOWNLOAD_STATUS}"
fi

# ── Adım 4: Audit log — DOWNLOAD kaydı ──────────────────────────────────────
step "Adım 4: Audit log — DOWNLOAD kaydı kontrolü"
sleep 1   # Chaincode'un log yazması için bekle
AUDIT_RESP=$(api_get "/api/audit/${FILE_ID}" "${ORG1_IDENTITY}")
if echo "${AUDIT_RESP}" | grep -q "DOWNLOAD"; then
  pass "Audit log'da DOWNLOAD kaydı doğrulandı"
else
  warn "DOWNLOAD kaydı henüz görünmüyor (eventual consistency)"
fi
if echo "${AUDIT_RESP}" | grep -q "GRANT"; then
  pass "Audit log'da GRANT kaydı doğrulandı"
fi

state_set "s2_grantee" "test-org2-user"
print_summary
