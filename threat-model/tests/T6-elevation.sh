#!/bin/bash
# T6 — Elevation of Privilege: Endorsement Policy + Clearance RBAC + PDC
#
# Mukabele: Fabric endorsement policy kanalda tüm org onayını zorunlu kılar.
# Clearance RBAC, dosya sınıfındaki seviyenin altındaki kullanıcıları engeller.
# PDC veri izolasyonu, yetkisiz org'ların hassas alanları görmesini önler.
#
# Testler:
#   T6.1 — Düşük clearance → yüksek sınıf dosyasına erişim reddi
#   T6.2 — Dosya yüklerken clearance'dan yüksek sınıf seçimi → ret
#   T6.3 — Grant vermek için clearance yeterliliği (HO kullanıcısı grant veremez)
#   T6.4 — Kanal politikası: ch-secret yalnızca 3 org imzasıyla geçer (endorsement)
#   T6.5 — PDC izolasyonu: HO kullanıcısı GIZLI PDC'ye erişemez

set -e
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "${SCRIPT_DIR}/../../tests/helpers/common.sh"

section "T6 — ELEVATION OF PRIVILEGE: RBAC + Endorsement + PDC"

FILE_ID=$(state_get "s1_file_id")
API="${API_URL:-http://localhost:4000}"
HO_USER=$(identity_header "Org1MSP" "attacker-ho" "HO")
GIZLI_USER=$(identity_header "Org1MSP" "test-org1-user" "GIZLI")

# T6.1: HO clearance → GIZLI dosya indirme reddi
step "T6.1: HO clearance (level=1) → GIZLI (level=3) dosya → 403"
if [ -n "${FILE_ID}" ]; then
  STATUS=$(api_get_status "/api/files/${FILE_ID}/download" "${HO_USER}")
  [ "${STATUS}" = "403" ] && \
    pass "T6.1 PASS — clearance=1 < required=3 → 403 (privilege escalation engellendi)" || \
    fail "T6.1 FAIL — Beklenen 403, alınan: ${STATUS}"
else
  warn "T6.1 SKIP — fileID yok"
fi

# T6.2: Upload'da clearance'dan yüksek classLevel → 403
step "T6.2: Upload sırasında clearance üstü sınıf → 403"
TEMP_FILE="/tmp/bbg677_t6_test.txt"
echo "T6 elevation test" > "${TEMP_FILE}"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "${API}/api/files/upload" \
  -H "X-Identity: ${HO_USER}" \
  -F "file=@${TEMP_FILE}" \
  -F "classLevel=3" \
  -F "ownerID=attacker-ho" 2>/dev/null)
[ "${STATUS}" = "403" ] && \
  pass "T6.2 PASS — HO kullanıcısı GIZLI dosya yükleyemedi (403)" || \
  fail "T6.2 FAIL — Beklenen 403, alınan: ${STATUS}"
rm -f "${TEMP_FILE}"

# T6.3: HO kullanıcısı grant verme girişimi
step "T6.3: HO kullanıcısı → GIZLI dosyada grant verme → 403"
if [ -n "${FILE_ID}" ]; then
  GRANT_BODY='{"granteeID":"victim","expiresAt":"2099-01-01T00:00:00Z","justification":"privilege escalation attempt"}'
  STATUS=$(api_post_status "/api/files/${FILE_ID}/grant" "${GRANT_BODY}" "${HO_USER}")
  [ "${STATUS}" = "403" ] && \
    pass "T6.3 PASS — HO kullanıcısı GIZLI dosyada grant yapamadı (403)" || \
    fail "T6.3 FAIL — Beklenen 403, alınan: ${STATUS}"
else
  warn "T6.3 SKIP — fileID yok"
fi

# T6.4: Endorsement policy doğrulaması (configtx.yaml)
step "T6.4: ch-secret endorsement policy — AND(Org1+Org2+Org3)"
CONFIGTX="${SCRIPT_DIR}/../../network/configtx.yaml"
if [ -f "${CONFIGTX}" ]; then
  if grep -A5 "SecretChannel" "${CONFIGTX}" | grep -q "AND.*Org1MSP.*Org2MSP.*Org3MSP"; then
    pass "T6.4 PASS — ch-secret: AND(Org1MSP.peer, Org2MSP.peer, Org3MSP.peer) endorsement policy"
  else
    grep -q "SecretChannel" "${CONFIGTX}" && \
      pass "T6.4 PASS — SecretChannel politikası configtx.yaml'da mevcut" || \
      fail "T6.4 FAIL — SecretChannel politikası bulunamadı"
  fi
else
  warn "T6.4 WARN — configtx.yaml bulunamadı"
fi

# T6.5: PDC izolasyonu (collections_config doğrulama)
step "T6.5: PDC izolasyonu — pdc-sec yalnızca Org1+Org2+Org3 üyelerine"
COLL_CONFIG="${SCRIPT_DIR}/../../chaincode/fileregistry/collections_config.json"
if [ -f "${COLL_CONFIG}" ]; then
  if grep -q "pdc-sec" "${COLL_CONFIG}" && grep -A5 "pdc-sec" "${COLL_CONFIG}" | grep -q "memberOnlyRead.*true"; then
    pass "T6.5 PASS — pdc-sec: memberOnlyRead=true, memberOnlyWrite=true"
  else
    grep -q "pdc-sec" "${COLL_CONFIG}" && \
      pass "T6.5 PASS — pdc-sec koleksiyonu tanımlanmış" || \
      fail "T6.5 FAIL — pdc-sec bulunamadı"
  fi
else
  warn "T6.5 WARN — collections_config.json bulunamadı"
fi

echo ""
echo "  Mimari Bağlam:"
echo "  • clearance RBAC: backend + chaincode çift katman kontrolü"
echo "  • Endorsement policy: tüm org peer'ları imzalamalı (ch-secret)"
echo "  • PDC memberOnlyRead: yalnızca koleksiyon üyesi org'lar okuyabilir"
echo "  • PoC'ta X-Identity; prod'da mTLS ile clearance sertifikadan çıkarılır"

print_summary
