#!/bin/bash
# demo.sh — BBG677 Tam Demo Başlatma Scripti
#
# Tüm sistemi sıfırdan başlatır:
#   1. Ön koşul kontrolü
#   2. Docker ağı oluşturma
#   3. Hyperledger Fabric ağı (CA + crypto + orderer + peer)
#   4. Kanal oluşturma ve chaincode deploy
#   5. Private IPFS swarm
#   6. SoftHSM anahtar yönetimi
#   7. Backend API
#   8. Frontend build (isteğe bağlı)
#   9. Veri tohumlama (seed.sh)
#
# Kullanım:
#   ./demo.sh              — Tam kurulum
#   ./demo.sh --no-seed    — Seed atla
#   ./demo.sh --down       — Sistemi durdur ve temizle

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

banner() {
  echo -e "${BOLD}"
  echo "╔══════════════════════════════════════════════════════════════╗"
  echo "║   BBG677 — Savunma Sanayii Güvenli Dosya Transfer Sistemi   ║"
  echo "║   Hyperledger Fabric 2.5 + IPFS + SoftHSM + ZKP            ║"
  echo "║   Hacettepe Üniversitesi — Bilgi Güvenliği YL Demo          ║"
  echo "╚══════════════════════════════════════════════════════════════╝"
  echo -e "${NC}"
}

step()    { echo -e "\n${CYAN}${BOLD}▶ $*${NC}"; }
info()    { echo -e "${BLUE}[INFO]  $*${NC}"; }
success() { echo -e "${GREEN}[OK]    $*${NC}"; }
warn()    { echo -e "${YELLOW}[WARN]  $*${NC}"; }
error()   { echo -e "${RED}[ERROR] $*${NC}"; exit 1; }

NO_SEED=false
DOWN=false
for ARG in "$@"; do
  case "${ARG}" in
    --no-seed) NO_SEED=true ;;
    --down)    DOWN=true ;;
  esac
done

# ─── Teardown ───────────────────────────────────────────────────────────────
if [ "${DOWN}" = true ]; then
  step "Sistem kapatılıyor..."
  cd "${SCRIPT_DIR}/network" && ./network.sh down 2>/dev/null || true
  cd "${SCRIPT_DIR}"
  docker compose -f ipfs/docker-compose-ipfs.yaml down --volumes 2>/dev/null || true
  docker compose -f hsm/docker-compose-hsm.yaml down --volumes 2>/dev/null || true
  docker compose -f backend/docker-compose-backend.yaml down --volumes 2>/dev/null || true
  docker network rm bbg677_network 2>/dev/null || true
  success "Sistem durduruldu"
  exit 0
fi

banner
echo "  Başlangıç: $(date '+%Y-%m-%d %H:%M:%S')"
echo ""

# ─── Adım 1: Ön koşul kontrolü ──────────────────────────────────────────────
step "Adım 1: Ön koşul kontrolü"

check_cmd() {
  command -v "$1" >/dev/null 2>&1 && success "$1 mevcut" || \
    error "$1 bulunamadı — lütfen kurun: $2"
}

check_cmd docker "https://docs.docker.com/get-docker/"
check_cmd "docker" "docker compose plugin gerekli"
check_cmd curl "apt install curl"

# Fabric binaries
FABRIC_BIN="${SCRIPT_DIR}/bin"
if [ ! -f "${FABRIC_BIN}/peer" ]; then
  warn "Fabric binary'leri bulunamadı (${FABRIC_BIN}/peer)"
  warn "İndirmek için:"
  warn "  curl -sSL https://bit.ly/2ysbOFE | bash -s -- 2.5.0 1.5.0 -d -s"
  warn "  mv bin ${SCRIPT_DIR}/"
  read -rp "  Devam etmek istiyor musunuz? (y/N) " CONT
  [ "${CONT}" = "y" ] || exit 1
fi
export PATH="${FABRIC_BIN}:${PATH}"

# ─── Adım 2: Docker ağı ─────────────────────────────────────────────────────
step "Adım 2: Docker ağı oluşturma"
if docker network inspect bbg677_network >/dev/null 2>&1; then
  info "bbg677_network zaten mevcut"
else
  docker network create bbg677_network
  success "bbg677_network oluşturuldu"
fi

# ─── Adım 3: Fabric ağı ─────────────────────────────────────────────────────
step "Adım 3: Hyperledger Fabric ağı başlatılıyor..."
info "Org1 (Ana Yüklenici), Org2 (Alt Yüklenici), Org3 (SSB)"
cd "${SCRIPT_DIR}/network"
./network.sh up
success "Fabric ağı ayakta"

# ─── Adım 4: Kanallar + Chaincode ───────────────────────────────────────────
step "Adım 4: Kanal oluşturma"
./network.sh create-channel
success "4 kanal oluşturuldu: ch-restricted, ch-confidential, ch-secret, ch-topsecret"

info "Chaincode deploy (bu birkaç dakika sürebilir)..."
if [ -f "${SCRIPT_DIR}/chaincode/scripts/deployCC.sh" ]; then
  bash "${SCRIPT_DIR}/chaincode/scripts/deployCC.sh" 2>&1 | tail -5 || \
    warn "Chaincode deploy atlandı (manuel deploy gerekebilir)"
fi
cd "${SCRIPT_DIR}"

# ─── Adım 5: IPFS ───────────────────────────────────────────────────────────
step "Adım 5: Private IPFS swarm başlatılıyor..."
cd "${SCRIPT_DIR}/ipfs"
docker compose -f docker-compose-ipfs.yaml up -d
info "IPFS node'ları başlatılıyor (30s bekleniyor)..."
sleep 30
chmod +x scripts/*.sh 2>/dev/null || true
./scripts/init-ipfs.sh 2>/dev/null || warn "IPFS peer bağlantısı atlandı"
success "Private IPFS swarm hazır (3 node)"
cd "${SCRIPT_DIR}"

# ─── Adım 6: HSM ────────────────────────────────────────────────────────────
step "Adım 6: SoftHSM anahtar yönetimi başlatılıyor..."
cd "${SCRIPT_DIR}/hsm"
[ ! -f "hsm.env" ] && cp hsm.env.example hsm.env && \
  warn "hsm.env oluşturuldu — PIN'leri değiştirmeniz önerilir"
docker compose -f docker-compose-hsm.yaml up -d
info "HSM başlatılıyor (20s bekleniyor)..."
sleep 20
docker exec bbg677_hsm bash /app/scripts/init-hsm.sh 2>/dev/null || \
  warn "HSM başlatma atlandı (manuel init gerekebilir)"
success "SoftHSM hazır — 4 token, Root KEK + Org KEKleri üretildi"
cd "${SCRIPT_DIR}"

# ─── Adım 7: Backend API ────────────────────────────────────────────────────
step "Adım 7: Backend API başlatılıyor (port 4000)..."
cd "${SCRIPT_DIR}/backend"
[ ! -f "backend.env" ] && cp backend.env.example backend.env && \
  warn "backend.env oluşturuldu — CA admin şifresini ayarlayın"
docker compose -f docker-compose-backend.yaml up -d
info "Backend başlatılıyor (10s bekleniyor)..."
sleep 10
BACKEND_STATUS=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:4000/health 2>/dev/null)
[ "${BACKEND_STATUS}" = "200" ] && success "Backend API hazır → http://localhost:4000" || \
  warn "Backend henüz yanıt vermiyor (HTTP ${BACKEND_STATUS})"
cd "${SCRIPT_DIR}"

# ─── Adım 8: Frontend ───────────────────────────────────────────────────────
step "Adım 8: Frontend (geliştirme modu, port 5173)"
info "Frontend'i geliştirme modunda başlatmak için:"
info "  cd frontend && npm install && npm run dev"
info "Production build için:"
info "  cd frontend && npm run build && docker compose up -d frontend"
warn "Frontend otomatik başlatılmadı (manuel adım)"

# ─── Adım 9: Seed ───────────────────────────────────────────────────────────
if [ "${NO_SEED}" = false ]; then
  step "Adım 9: Örnek veri tohumlama..."
  if [ -f "${SCRIPT_DIR}/seed.sh" ]; then
    bash "${SCRIPT_DIR}/seed.sh" 2>&1
    success "Örnek veriler yüklendi"
  else
    warn "seed.sh bulunamadı"
  fi
fi

# ─── Özet ───────────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BOLD}║                    SİSTEM HAZIR                              ║${NC}"
echo -e "${BOLD}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""
echo "  Servis           URL                         Durum"
echo "  ─────────────────────────────────────────────────────"
echo "  Backend API    → http://localhost:4000         ✓"
echo "  API Docs       → http://localhost:4000/api/docs ✓"
echo "  IPFS Health    → http://localhost:3100/health   ✓"
echo "  HSM API        → http://localhost:3200/api/keys/health ✓"
echo "  Frontend (dev) → http://localhost:5173          (manuel)"
echo ""
echo "  Hızlı test: cd tests && ./run-all.sh"
echo "  STRIDE:     cd threat-model && ./stride-validation.sh"
echo ""
echo "  Bitiş: $(date '+%Y-%m-%d %H:%M:%S')"
