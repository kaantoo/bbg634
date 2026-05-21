#!/bin/bash
# S1: Org1 → GIZLI dosya yükle → endorsement(Org1+Org2+SSB) → ledger kaydı doğrula
#
# Rapor Bölüm 6.2, S1:
# Ana yüklenici (Org1) GIZLI sınıflandırmalı bir belgeyi sisteme yükler.
# Endorsement politikası AND(Org1MSP.peer, Org2MSP.peer, Org3MSP.peer) gereği
# ch-secret kanalında 3 org onayı alınır. Ledger kaydı doğrulanır.

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../helpers/common.sh
source "${SCRIPT_DIR}/../helpers/common.sh"

section "S1: GIZLI Dosya Kayıt Testi"

ORG1_IDENTITY=$(identity_header "Org1MSP" "test-org1-user" "GIZLI")
TEST_CONTENT="BBG677 S1 Test Belgesi — GIZLI — $(date '+%Y-%m-%dT%H:%M:%SZ')"
TEST_FILE="/tmp/bbg677_s1_test.txt"
echo "${TEST_CONTENT}" > "${TEST_FILE}"
ORIGINAL_SHA256=$(sha256sum "${TEST_FILE}" | cut -d' ' -f1)

# ── Adım 1: Backend sağlık kontrolü ─────────────────────────────────────────
step "Adım 1: Backend bağlantısı"
check_backend
pass "Backend erişilebilir"

# ── Adım 2: Org1 kimlik doğrulama ───────────────────────────────────────────
step "Adım 2: Org1 giriş"
LOGIN_RESP=$(api_post "/api/auth/login" \
  '{"mspId":"Org1MSP","userId":"test-org1-user","clearance":"GIZLI"}')
CLEARANCE_LEVEL=$(json_field "${LOGIN_RESP}" "clearanceLevel")
if [ "${CLEARANCE_LEVEL}" = "3" ]; then
  pass "Org1 girişi başarılı — clearanceLevel=${CLEARANCE_LEVEL} (GIZLI)"
else
  fail "Org1 girişi başarısız — beklenen clearanceLevel=3, alınan=${CLEARANCE_LEVEL}"
  print_summary; exit 1
fi

# ── Adım 3: GIZLI dosya yükleme ─────────────────────────────────────────────
step "Adım 3: GIZLI dosya yükleme (classLevel=3, ch-secret kanalı)"
info "Dosya boyutu: $(wc -c < "${TEST_FILE}") byte, SHA-256: ${ORIGINAL_SHA256:0:16}..."
UPLOAD_RESP=$(api_upload_file "${TEST_FILE}" "3" "test-org1-user" "${ORG1_IDENTITY}")

if [ -z "${UPLOAD_RESP}" ]; then
  fail "Yükleme yanıtı boş — backend veya chaincode hatası"
  print_summary; exit 1
fi

FILE_ID=$(json_field "${UPLOAD_RESP}" "fileID")
CID=$(json_field "${UPLOAD_RESP}" "cid")
CLASS_LABEL=$(json_field "${UPLOAD_RESP}" "classLabel")
ELAPSED=$(json_field "${UPLOAD_RESP}" "elapsedMs")

if [ -n "${FILE_ID}" ]; then
  pass "Dosya ledger'a kaydedildi — fileID=${FILE_ID:0:8}..."
else
  fail "fileID alınamadı — yanıt: ${UPLOAD_RESP}"
  print_summary; exit 1
fi

[ -n "${CID}" ] && pass "IPFS CID alındı: ${CID:0:16}..." || fail "CID eksik"
[ "${CLASS_LABEL}" = "GIZLI" ] && \
  pass "Sınıflandırma etiketi doğru: ${CLASS_LABEL}" || \
  fail "Sınıflandırma etiketi yanlış: ${CLASS_LABEL}"
[ -n "${ELAPSED}" ] && \
  pass "Uçtan uca süre: ${ELAPSED} ms" || \
  warn "Süre bilgisi alınamadı"

# ── Adım 4: Bütünlük doğrulama ──────────────────────────────────────────────
step "Adım 4: SHA-256 bütünlük doğrulama"
VERIFY_RESP=$(api_get "/api/files/${FILE_ID}/verify?hash=${ORIGINAL_SHA256}" "${ORG1_IDENTITY}")
INTEGRITY=$(json_bool "${VERIFY_RESP}" "integrityMatch")
if [ "${INTEGRITY}" = "true" ]; then
  pass "Bütünlük doğrulandı — hash eşleşiyor"
else
  fail "Bütünlük kontrolü başarısız — yanıt: ${VERIFY_RESP}"
fi

# ── Adım 5: Audit log kontrolü ──────────────────────────────────────────────
step "Adım 5: Audit log kontrolü"
AUDIT_RESP=$(api_get "/api/audit/${FILE_ID}" "${ORG1_IDENTITY}")
if echo "${AUDIT_RESP}" | grep -q "REGISTER"; then
  pass "Audit log'da REGISTER kaydı bulundu"
else
  fail "Audit log'da REGISTER kaydı bulunamadı"
fi

# ── Sonuç ────────────────────────────────────────────────────────────────────
state_set "s1_file_id" "${FILE_ID}"
state_set "s1_cid" "${CID}"
state_set "s1_sha256" "${ORIGINAL_SHA256}"
info "Test durumu kaydedildi → ${STATE_FILE}"
info "fileID: ${FILE_ID}"
info "CID: ${CID}"

rm -f "${TEST_FILE}"
print_summary
