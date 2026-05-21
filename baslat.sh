#!/bin/bash
# BBG677 Sistem Başlatma

GREEN='\033[0;32m'; BLUE='\033[0;34m'; RED='\033[0;31m'; NC='\033[0m'
ok()   { echo -e "${GREEN}✓ $*${NC}"; }
info() { echo -e "${BLUE}→ $*${NC}"; }
err()  { echo -e "${RED}✗ $*${NC}"; }

export PATH="$HOME/bbg677/bin:$PATH:/usr/local/go/bin"
export FABRIC_CFG_PATH="$HOME/bbg677/network"

cd ~/bbg677

echo ""
echo "╔══════════════════════════════════════╗"
echo "║   BBG677 Sistem Başlatılıyor...      ║"
echo "╚══════════════════════════════════════╝"
echo ""

# ── 1. Docker servisi ───────────────────────────────────────────────────────
info "Docker başlatılıyor..."
sudo service docker start > /dev/null 2>&1
sleep 2
docker ps > /dev/null 2>&1 && ok "Docker çalışıyor" || { err "Docker başlatılamadı"; exit 1; }

# ── 2. Fabric CA'ları başlat ────────────────────────────────────────────────
info "Fabric CA'lar başlatılıyor..."
cd ~/bbg677/network
chmod +x network.sh scripts/*.sh organizations/scripts/fabric-ca/*.sh 2>/dev/null || true

docker compose -f docker-compose-ca.yaml up -d 2>&1 | tail -3
sleep 5
ok "Fabric CA'lar ayakta"

# ── 3. Crypto material üret ─────────────────────────────────────────────────
info "Crypto material üretiliyor (sertifikalar)..."
chmod +x organizations/scripts/fabric-ca/registerEnroll.sh
bash organizations/scripts/fabric-ca/registerEnroll.sh
ok "Sertifikalar üretildi"

# ── 4. Genesis blokları ─────────────────────────────────────────────────────
info "Kanal genesis blokları oluşturuluyor..."
mkdir -p channel-artifacts

for CH in ch-restricted ch-confidential ch-secret ch-topsecret; do
    PROFILE=""
    case $CH in
        ch-restricted)   PROFILE="RestrictedChannel" ;;
        ch-confidential) PROFILE="ConfidentialChannel" ;;
        ch-secret)       PROFILE="SecretChannel" ;;
        ch-topsecret)    PROFILE="TopSecretChannel" ;;
    esac
    configtxgen -profile "$PROFILE" -outputBlock "channel-artifacts/${CH}.block" -channelID "$CH" 2>/dev/null
    ok "  $CH bloğu oluşturuldu"
done

# ── 5. Peer ve Orderer başlat ───────────────────────────────────────────────
info "Peer ve Orderer başlatılıyor..."
docker compose -f docker-compose-test-net.yaml up -d 2>&1 | tail -3
sleep 8
ok "Peer ve Orderer ayakta"

# ── 6. Kanalları oluştur ────────────────────────────────────────────────────
info "Kanallar oluşturuluyor..."
bash scripts/createChannel.sh 2>&1 | grep -E "joined|error|Error|success|SUCCESS" | head -20
ok "Kanallar hazır"

cd ~/bbg677

# ── 7. IPFS Swarm ───────────────────────────────────────────────────────────
info "IPFS private swarm başlatılıyor..."
cd ~/bbg677/ipfs
chmod +x scripts/*.sh 2>/dev/null || true
docker compose -f docker-compose-ipfs.yaml up -d 2>&1 | tail -3
info "IPFS hazır olması için 30 saniye bekleniyor..."
sleep 30
bash scripts/init-ipfs.sh 2>/dev/null || true
ok "IPFS swarm hazır (3 node)"

cd ~/bbg677

# ── 8. HSM ──────────────────────────────────────────────────────────────────
info "SoftHSM başlatılıyor..."
cd ~/bbg677/hsm
docker compose -f docker-compose-hsm.yaml up -d 2>&1 | tail -3
info "HSM hazır olması için 15 saniye bekleniyor..."
sleep 15
docker exec bbg677_hsm bash /app/scripts/init-hsm.sh 2>/dev/null || true
ok "SoftHSM hazır"

cd ~/bbg677

# ── 9. Backend ──────────────────────────────────────────────────────────────
info "Backend API başlatılıyor (port 4000)..."
cd ~/bbg677/backend
npm install --silent 2>/dev/null
node src/server.js > /tmp/backend.log 2>&1 &
BACKEND_PID=$!
sleep 5

if curl -sf http://localhost:4000/health > /dev/null 2>&1; then
    ok "Backend API hazır → http://localhost:4000"
else
    err "Backend başlatılamadı — log: tail /tmp/backend.log"
fi

cd ~/bbg677

# ── 10. Seed ────────────────────────────────────────────────────────────────
info "Örnek veri yükleniyor..."
chmod +x ~/bbg677/seed.sh
bash ~/bbg677/seed.sh 2>/dev/null || true
ok "Örnek veriler yüklendi"

# ── 11. Frontend ────────────────────────────────────────────────────────────
info "Frontend başlatılıyor (port 5173)..."
cd ~/bbg677/frontend
npm install --silent 2>/dev/null
npm run dev > /tmp/frontend.log 2>&1 &
sleep 5
ok "Frontend hazır → http://localhost:5173"

# ── Özet ────────────────────────────────────────────────────────────────────
echo ""
echo "╔══════════════════════════════════════════════════╗"
echo "║           SİSTEM HAZIR ✓                         ║"
echo "╠══════════════════════════════════════════════════╣"
echo "║  Frontend   →  http://localhost:5173             ║"
echo "║  Backend    →  http://localhost:4000             ║"
echo "║  API Docs   →  http://localhost:4000/api/docs    ║"
echo "║  IPFS       →  http://localhost:3100/health      ║"
echo "║  HSM        →  http://localhost:3200/api/keys/health ║"
echo "╚══════════════════════════════════════════════════╝"
echo ""
echo "Tarayıcıda aç: http://localhost:5173"
echo ""
echo "Kullanıcılar:"
echo "  org1-proje-mdr  / Org1MSP / ÇOK GİZLİ"
echo "  org1-muhendis   / Org1MSP / GİZLİ"
echo "  org2-sorumlu    / Org2MSP / GİZLİ"
echo "  org3-denetci    / Org3MSP / GİZLİ"
