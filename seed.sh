#!/bin/bash
# seed.sh — BBG677 Demo Veri Tohumlama
#
# Kullanıcılar (Rapor Tablo 8.1):
#   Org1 (Ana Yüklenici):
#     org1-proje-mdr    → COKGIZLI (Proje Müdürü)
#     org1-muhendis     → GIZLI    (Mühendis)
#   Org2 (Alt Yüklenici):
#     org2-sorumlu      → GIZLI    (Proje Sorumlusu)
#     org2-teknisyen    → OZEL     (Teknisyen)
#   Org3 (SSB):
#     org3-denetci      → GIZLI    (Denetçi)
#     org3-gorevli      → HO       (Görevli)
#
# Örnek dosyalar:
#   teknik-sartname.txt   → HIZMETE-OZEL (classLevel=1)
#   sistem-analizi.txt    → OZEL         (classLevel=2)
#   proje-raporu.txt      → GIZLI        (classLevel=3)
#   gizli-tasarim.txt     → COK-GIZLI    (classLevel=4)

set -e

API="${SEED_API_URL:-http://localhost:4000}"
BLUE='\033[0;34m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

info()    { echo -e "${BLUE}[SEED]  $*${NC}"; }
success() { echo -e "${GREEN}[SEED]  $*${NC}"; }
warn()    { echo -e "${YELLOW}[SEED]  $*${NC}"; }

TMPDIR_SEED="/tmp/bbg677_seed_$$"
mkdir -p "${TMPDIR_SEED}"
cleanup() { rm -rf "${TMPDIR_SEED}"; }
trap cleanup EXIT

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  BBG677 Demo Veri Tohumlama"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Backend sağlık kontrolü
HEALTH=$(curl -s -o /dev/null -w "%{http_code}" "${API}/health" 2>/dev/null)
[ "${HEALTH}" != "200" ] && { warn "Backend erişilemiyor (${API})"; exit 1; }
info "Backend hazır: ${API}"

# ─── Kullanıcı Kaydı ────────────────────────────────────────────────────────

register_user() {
  local MSP=$1 USER_ID=$2 CLEARANCE=$3 ROLE=$4
  info "Kayıt: ${USER_ID} (${MSP}, ${CLEARANCE}) — ${ROLE}"
  RESP=$(curl -sf -X POST "${API}/api/auth/login" \
    -H "Content-Type: application/json" \
    -d "{\"mspId\":\"${MSP}\",\"userId\":\"${USER_ID}\",\"clearance\":\"${CLEARANCE}\"}" \
    2>/dev/null || echo '{}')
  echo "${RESP}" | grep -q "clearanceLevel" && \
    success "  ✓ ${USER_ID} hazır" || warn "  ✗ ${USER_ID} kayıt başarısız"
}

info "━━ Kullanıcı kaydı ━━"
register_user "Org1MSP" "org1-proje-mdr"   "COKGIZLI" "Proje Müdürü"
register_user "Org1MSP" "org1-muhendis"    "GIZLI"    "Mühendis"
register_user "Org2MSP" "org2-sorumlu"     "GIZLI"    "Proje Sorumlusu"
register_user "Org2MSP" "org2-teknisyen"   "OZEL"     "Teknisyen"
register_user "Org3MSP" "org3-denetci"     "GIZLI"    "SSB Denetçisi"
register_user "Org3MSP" "org3-gorevli"     "HO"       "SSB Görevlisi"

# ─── Örnek Dosya Oluşturma ──────────────────────────────────────────────────

upload_file() {
  local MSP=$1 USER=$2 CLEARANCE=$3 CLASS_LEVEL=$4 FILE_NAME=$5 CONTENT=$6
  local FILE_PATH="${TMPDIR_SEED}/${FILE_NAME}"
  echo "${CONTENT}" > "${FILE_PATH}"
  IDENTITY="{\"mspId\":\"${MSP}\",\"userId\":\"${USER}\",\"clearance\":\"${CLEARANCE}\"}"
  info "Yükleme: ${FILE_NAME} (classLevel=${CLASS_LEVEL})"
  RESP=$(curl -sf -X POST "${API}/api/files/upload" \
    -H "X-Identity: ${IDENTITY}" \
    -F "file=@${FILE_PATH}" \
    -F "classLevel=${CLASS_LEVEL}" \
    -F "ownerID=${USER}" \
    2>/dev/null || echo '{}')
  FILE_ID=$(echo "${RESP}" | grep -o '"fileID":"[^"]*"' | cut -d'"' -f4)
  [ -n "${FILE_ID}" ] && \
    success "  ✓ ${FILE_NAME} → fileID=${FILE_ID:0:8}..." || \
    warn "  ✗ ${FILE_NAME} yükleme başarısız"
  echo "${FILE_ID}"
}

echo ""
info "━━ Örnek dosya yükleme ━━"

# Hizmete Özel (level=1) — Org1 mühendis
HO_FILE=$(upload_file "Org1MSP" "org1-muhendis" "GIZLI" 1 \
  "teknik-sartname.txt" \
  "BBG677 Teknik Şartname v1.0
Tarih: $(date '+%Y-%m-%d')
Hazırlayan: Org1 Mühendislik
Konu: Sistem gereksinimleri ve teknik özellikler.
Sınıflandırma: HİZMETE ÖZEL
Bu belge kamuya açık değildir.")

# Özel (level=2) — Org1 mühendis
OZEL_FILE=$(upload_file "Org1MSP" "org1-muhendis" "GIZLI" 2 \
  "sistem-analizi.txt" \
  "BBG677 Sistem Analiz Raporu v2.1
Tarih: $(date '+%Y-%m-%d')
Hazırlayan: Org1 Mühendislik
Konu: Alt sistem entegrasyon analizi ve risk değerlendirmesi.
Sınıflandırma: ÖZEL
Yalnızca yetkili personel erişebilir.")

# Gizli (level=3) — Org1 proje müdürü
GIZLI_FILE=$(upload_file "Org1MSP" "org1-proje-mdr" "COKGIZLI" 3 \
  "proje-raporu.txt" \
  "BBG677 Proje Durum Raporu — GİZLİ
Tarih: $(date '+%Y-%m-%d')
Hazırlayan: Proje Müdürü
Konu: Üçüncü çeyrek teknik ilerleme ve savunma sistem entegrasyonu.
Sınıflandırma: GİZLİ
Bu belge 3'üncü şahıslara açıklanamaz.")

# Çok Gizli (level=4) — Org1 proje müdürü
TS_FILE=$(upload_file "Org1MSP" "org1-proje-mdr" "COKGIZLI" 4 \
  "gizli-tasarim.txt" \
  "BBG677 Gizli Tasarım Dokümanı — ÇOK GİZLİ
Tarih: $(date '+%Y-%m-%d')
Hazırlayan: Org1 Üst Yönetim
Konu: Savunma sistemi mimarisi ve kritik bileşen detayları.
Sınıflandırma: ÇOK GİZLİ
Yalnızca onaylı bireylerin erişimine açıktır.")

# ─── Erişim Yetkilendirme ────────────────────────────────────────────────────

grant_access() {
  local GRANTOR_MSP=$1 GRANTOR=$2 GRANTOR_CLR=$3
  local FILE_ID=$4 GRANTEE=$5 JUSTIFICATION=$6
  [ -z "${FILE_ID}" ] && return
  IDENTITY="{\"mspId\":\"${GRANTOR_MSP}\",\"userId\":\"${GRANTOR}\",\"clearance\":\"${GRANTOR_CLR}\"}"
  EXPIRES=$(date -u -d '+7 days' '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || echo "2099-12-31T23:59:59Z")
  info "Grant: ${GRANTOR} → ${GRANTEE} (${FILE_ID:0:8}...)"
  RESP=$(curl -sf -X POST "${API}/api/files/${FILE_ID}/grant" \
    -H "Content-Type: application/json" \
    -H "X-Identity: ${IDENTITY}" \
    -d "{\"granteeID\":\"${GRANTEE}\",\"expiresAt\":\"${EXPIRES}\",\"justification\":\"${JUSTIFICATION}\"}" \
    2>/dev/null || echo '{}')
  echo "${RESP}" | grep -q "true\|success" && \
    success "  ✓ Grant verildi" || warn "  ✗ Grant başarısız"
}

echo ""
info "━━ Erişim yetkilendirme ━━"
grant_access "Org1MSP" "org1-proje-mdr" "COKGIZLI" \
  "${GIZLI_FILE}" "org2-sorumlu" \
  "Entegrasyon testi için Alt Yüklenici'ye geçici erişim"
grant_access "Org1MSP" "org1-proje-mdr" "COKGIZLI" \
  "${GIZLI_FILE}" "org3-denetci" \
  "SSB denetim prosedürü gereği zorunlu erişim"
grant_access "Org1MSP" "org1-muhendis" "GIZLI" \
  "${OZEL_FILE}" "org2-teknisyen" \
  "Teknik koordinasyon için Alt Yüklenici teknisyen erişimi"

# ─── Özet ───────────────────────────────────────────────────────────────────
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
success "Demo veri tohumlama tamamlandı!"
echo ""
echo "  Kullanıcılar (6):"
echo "    Org1: org1-proje-mdr (ÇOK GİZLİ), org1-muhendis (GİZLİ)"
echo "    Org2: org2-sorumlu (GİZLİ), org2-teknisyen (ÖZEL)"
echo "    Org3: org3-denetci (GİZLİ), org3-gorevli (HİZMETE ÖZEL)"
echo ""
echo "  Dosyalar (4):"
echo "    teknik-sartname.txt → HİZMETE ÖZEL"
echo "    sistem-analizi.txt  → ÖZEL"
echo "    proje-raporu.txt    → GİZLİ"
echo "    gizli-tasarim.txt   → ÇOK GİZLİ"
echo ""
echo "  Erişim (3 grant):"
echo "    Proje Müdürü → Alt Yüklenici Sorumlu (GİZLİ proje raporu)"
echo "    Proje Müdürü → SSB Denetçisi (GİZLİ proje raporu)"
echo "    Mühendis     → Teknisyen (ÖZEL sistem analizi)"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
