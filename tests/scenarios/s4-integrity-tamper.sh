#!/bin/bash
# S4: Bütünlük ihlali testi
#     Doğru hash → VerifyIntegrity true
#     Değiştirilmiş içerik hash → VerifyIntegrity false
#
# Rapor Bölüm 6.2, S4:
# IPFS'teki içerik byte seviyesinde değiştirildiği simüle edilir.
# Değiştirilmiş içeriğin SHA-256 hash'i, on-chain kayıtlı hash ile
# eşleşmeyeceğinden VerifyIntegrity false döner.

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../helpers/common.sh
source "${SCRIPT_DIR}/../helpers/common.sh"

section "S4: Bütünlük İhlali Testi"

FILE_ID=$(state_get "s1_file_id")
ORIGINAL_SHA256=$(state_get "s1_sha256")

if [ -z "${FILE_ID}" ] || [ -z "${ORIGINAL_SHA256}" ]; then
  fail "S1 verileri bulunamadı — önce S1 çalıştırın"
  exit 1
fi

ORG1_IDENTITY=$(identity_header "Org1MSP" "test-org1-user" "GIZLI")
info "fileID: ${FILE_ID}"
info "Orijinal SHA-256: ${ORIGINAL_SHA256}"

# ── Adım 1: Doğru hash ile bütünlük doğrulama → true bekleniyor ─────────────
step "Adım 1: Doğru hash ile VerifyIntegrity → true bekleniyor"
VERIFY_RESP=$(api_get "/api/files/${FILE_ID}/verify?hash=${ORIGINAL_SHA256}" "${ORG1_IDENTITY}")
INTEGRITY=$(json_bool "${VERIFY_RESP}" "integrityMatch")
if [ "${INTEGRITY}" = "true" ]; then
  pass "VerifyIntegrity(doğru hash) = true — bütünlük sağlam"
else
  fail "VerifyIntegrity(doğru hash) = ${INTEGRITY} — beklenen true"
fi

# ── Adım 2: Değiştirilmiş içerik hash'i oluştur ─────────────────────────────
step "Adım 2: Değiştirilmiş içerik simülasyonu (byte tamper)"
TAMPERED_CONTENT="TAMPERED: bu içerik değiştirilmiştir — $(date '+%s')"
TAMPERED_FILE="/tmp/bbg677_s4_tampered.txt"
echo "${TAMPERED_CONTENT}" > "${TAMPERED_FILE}"
TAMPERED_SHA256=$(sha256sum "${TAMPERED_FILE}" | cut -d' ' -f1)
info "Orijinal SHA-256:      ${ORIGINAL_SHA256}"
info "Değiştirilmiş SHA-256: ${TAMPERED_SHA256}"
if [ "${TAMPERED_SHA256}" != "${ORIGINAL_SHA256}" ]; then
  pass "Hash'ler farklı — byte değişikliği simüle edildi"
else
  fail "Hash'ler aynı — test geçersiz (farklı içerik bekleniyor)"
fi

# ── Adım 3: Değiştirilmiş hash ile VerifyIntegrity → false bekleniyor ────────
step "Adım 3: Değiştirilmiş hash ile VerifyIntegrity → false bekleniyor"
TAMPER_RESP=$(api_get "/api/files/${FILE_ID}/verify?hash=${TAMPERED_SHA256}" "${ORG1_IDENTITY}")
TAMPER_RESULT=$(json_bool "${TAMPER_RESP}" "integrityMatch")
if [ "${TAMPER_RESULT}" = "false" ]; then
  pass "VerifyIntegrity(değiştirilmiş hash) = false — bütünlük ihlali tespit edildi"
else
  fail "VerifyIntegrity(değiştirilmiş hash) = ${TAMPER_RESULT} — beklenen false"
fi

# ── Adım 4: Rastgele hash ile doğrulama ─────────────────────────────────────
step "Adım 4: Rastgele hash ile VerifyIntegrity → false bekleniyor"
RANDOM_SHA256="deadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeef"
RANDOM_RESP=$(api_get "/api/files/${FILE_ID}/verify?hash=${RANDOM_SHA256}" "${ORG1_IDENTITY}")
RANDOM_RESULT=$(json_bool "${RANDOM_RESP}" "integrityMatch")
if [ "${RANDOM_RESULT}" = "false" ]; then
  pass "VerifyIntegrity(rastgele hash) = false"
else
  fail "VerifyIntegrity(rastgele hash) = ${RANDOM_RESULT} — beklenen false"
fi

# ── Adım 5: Audit log — VERIFY kayıtları ────────────────────────────────────
step "Adım 5: Audit log — VERIFY kayıtları"
AUDIT_RESP=$(api_get "/api/audit/${FILE_ID}" "${ORG1_IDENTITY}")
VERIFY_COUNT=$(echo "${AUDIT_RESP}" | grep -o "VERIFY" | wc -l | tr -d ' ')
info "Audit log'da ${VERIFY_COUNT} VERIFY kaydı"
if [ "${VERIFY_COUNT}" -ge 1 ]; then
  pass "VERIFY audit kayıtları mevcut"
else
  warn "VERIFY kayıtları henüz görünmüyor (eventual consistency)"
fi

rm -f "${TAMPERED_FILE}"
print_summary
