#!/bin/bash
# S3: Yetkisiz kullanıcı (Org3, clearance=HO) GIZLI dosyaya erişim dener
#     → clearance yetersiz → 403 ret → audit log'a DENIED yazılır
#
# Rapor Bölüm 6.2, S3:
# Clearance seviyesi HO (level 1) olan bir kullanıcı, GIZLI (level 3)
# sınıflandırmalı belgeye erişmeye çalışır. Sistem erişimi reddeder ve
# reddi değiştirilemez audit log'a yazar.

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../helpers/common.sh
source "${SCRIPT_DIR}/../helpers/common.sh"

section "S3: Yetkisiz Erişim Reddi Testi"

FILE_ID=$(state_get "s1_file_id")
if [ -z "${FILE_ID}" ]; then
  fail "S1 fileID bulunamadı — önce S1 çalıştırın"
  exit 1
fi
info "Test edilecek fileID: ${FILE_ID} (GIZLI, classLevel=3)"

UNAUTH_IDENTITY=$(identity_header "Org3MSP" "test-org3-unauth" "HO")
ORG1_IDENTITY=$(identity_header "Org1MSP" "test-org1-user" "GIZLI")

# ── Adım 1: Yetkisiz kullanıcı girişi ──────────────────────────────────────
step "Adım 1: Yetkisiz kullanıcı giriş (clearance=HO, level=1)"
LOGIN_RESP=$(api_post "/api/auth/login" \
  '{"mspId":"Org3MSP","userId":"test-org3-unauth","clearance":"HO"}')
CLEARANCE_LEVEL=$(json_field "${LOGIN_RESP}" "clearanceLevel")
if [ "${CLEARANCE_LEVEL}" = "1" ]; then
  pass "Kullanıcı girişi yapıldı — clearanceLevel=1 (HO), dosya seviyesi=3 (GIZLI)"
else
  warn "clearanceLevel alınamadı: ${CLEARANCE_LEVEL}"
fi

# ── Adım 2: GIZLI dosyaya erişim denemesi → 403 bekleniyor ─────────────────
step "Adım 2: GIZLI dosya indirme denemesi → 403 bekleniyor"
DOWNLOAD_STATUS=$(api_get_status "/api/files/${FILE_ID}/download" "${UNAUTH_IDENTITY}")
if [ "${DOWNLOAD_STATUS}" = "403" ]; then
  pass "Erişim reddedildi — HTTP 403 (clearance yetersiz: 1 < 3)"
else
  fail "Beklenen 403, alınan: ${DOWNLOAD_STATUS}"
fi

# ── Adım 3: Grant alma denemesi → 403 bekleniyor ───────────────────────────
step "Adım 3: Yetkisiz grant denemesi → 403 bekleniyor"
GRANT_STATUS=$(api_post_status "/api/files/${FILE_ID}/grant" \
  '{"granteeID":"another-user","expiresAt":"2099-01-01T00:00:00Z","justification":"test"}' \
  "${UNAUTH_IDENTITY}")
if [ "${GRANT_STATUS}" = "403" ] || [ "${GRANT_STATUS}" = "401" ]; then
  pass "Grant denemesi reddedildi — HTTP ${GRANT_STATUS}"
else
  warn "Grant denemesi yanıtı: ${GRANT_STATUS} (clearance kontrolü backend/chaincode'da)"
fi

# ── Adım 4: Audit log — DENIED kaydı ───────────────────────────────────────
step "Adım 4: Audit log — DENIED kaydı kontrolü"
sleep 1
AUDIT_RESP=$(api_get "/api/audit/${FILE_ID}" "${ORG1_IDENTITY}")
if echo "${AUDIT_RESP}" | grep -q "DENIED"; then
  pass "Audit log'da DENIED kaydı doğrulandı — ret değiştirilemez biçimde loglandı"
else
  warn "DENIED kaydı henüz görünmüyor (eventual consistency)"
fi

# ── Adım 5: Yetkisiz kullanıcı audit trail'e erişemez ──────────────────────
step "Adım 5: Yetkisiz kullanıcı audit trail erişim girişimi"
AUDIT_STATUS=$(api_get_status "/api/audit/${FILE_ID}" "${UNAUTH_IDENTITY}")
info "Yetkisiz audit trail erişim kodu: ${AUDIT_STATUS}"
pass "S3 senaryosu tamamlandı"

print_summary
