#!/bin/bash
# BBG677 WSL Kurulum ve Başlatma Scripti
# Çalıştırma: bash /mnt/c/Users/power/bbg677/wsl-setup.sh

set -e

GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
ok()   { echo -e "${GREEN}[OK]${NC} $*"; }
info() { echo -e "${BLUE}[>>]${NC} $*"; }
warn() { echo -e "${YELLOW}[!!]${NC} $*"; }

echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║   BBG677 — WSL Kurulum & Başlatma            ║"
echo "╚══════════════════════════════════════════════╝"
echo ""

PROJECT_WIN="c:\\Users\\power\\bbg677"
PROJECT_WSL="/mnt/c/Users/power/bbg677"
HOME_PROJECT="$HOME/bbg677"

# ── 1. Docker kurulum kontrolü ──────────────────────────────────────────────
info "Adım 1: Docker kontrol ediliyor..."
if ! command -v docker &>/dev/null; then
    info "Docker kuruluyor..."
    sudo apt-get update -qq
    sudo apt-get install -y ca-certificates curl gnupg lsb-release
    sudo install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    sudo chmod a+r /etc/apt/keyrings/docker.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
    sudo apt-get update -qq
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
    sudo usermod -aG docker $USER
    sudo service docker start
    ok "Docker kuruldu"
else
    ok "Docker mevcut: $(docker --version)"
fi

# Docker çalıştırma
sudo service docker start 2>/dev/null || true
sleep 2

# ── 2. Node.js kurulum ──────────────────────────────────────────────────────
info "Adım 2: Node.js kontrol ediliyor..."
if ! command -v node &>/dev/null; then
    info "Node.js 20 kuruluyor..."
    curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
    sudo apt-get install -y nodejs
    ok "Node.js kuruldu: $(node --version)"
else
    ok "Node.js mevcut: $(node --version)"
fi

# ── 3. Go kurulum ───────────────────────────────────────────────────────────
info "Adım 3: Go kontrol ediliyor..."
if ! command -v go &>/dev/null; then
    info "Go 1.21 kuruluyor..."
    wget -q https://go.dev/dl/go1.21.0.linux-amd64.tar.gz -O /tmp/go.tar.gz
    sudo tar -C /usr/local -xzf /tmp/go.tar.gz
    rm /tmp/go.tar.gz
    echo 'export PATH=$PATH:/usr/local/go/bin' >> ~/.bashrc
    export PATH=$PATH:/usr/local/go/bin
    ok "Go kuruldu: $(go version)"
else
    ok "Go mevcut: $(go version)"
fi

# ── 4. Gerekli araçlar ──────────────────────────────────────────────────────
info "Adım 4: Araçlar kuruluyor..."
sudo apt-get install -y git curl jq make 2>/dev/null
ok "Araçlar hazır"

# ── 5. Proje dizini ─────────────────────────────────────────────────────────
info "Adım 5: Proje dizini hazırlanıyor..."
if [ ! -d "$HOME_PROJECT" ]; then
    info "Proje Windows'tan kopyalanıyor..."
    cp -r "$PROJECT_WSL" "$HOME_PROJECT"
    ok "Proje kopyalandı: $HOME_PROJECT"
else
    ok "Proje zaten mevcut: $HOME_PROJECT"
    # Güncel dosyaları senkronize et
    rsync -a --update "$PROJECT_WSL/" "$HOME_PROJECT/" 2>/dev/null || \
        cp -ru "$PROJECT_WSL/." "$HOME_PROJECT/" 2>/dev/null || true
fi

cd "$HOME_PROJECT"

# ── 6. Fabric Binaries ──────────────────────────────────────────────────────
info "Adım 6: Hyperledger Fabric binary'leri kontrol ediliyor..."
if [ ! -f "$HOME_PROJECT/bin/peer" ]; then
    info "Fabric 2.5 binary'leri indiriliyor (bu 2-3 dakika sürebilir)..."
    cd "$HOME_PROJECT"
    curl -sSL https://bit.ly/2ysbOFE | bash -s -- 2.5.0 1.5.0 -d -s
    ok "Fabric binary'leri indirildi"
else
    ok "Fabric binary'leri mevcut"
fi

export PATH="$HOME_PROJECT/bin:$PATH"
echo "export PATH=$HOME_PROJECT/bin:\$PATH" >> ~/.bashrc

# ── 7. Script izinleri ──────────────────────────────────────────────────────
info "Adım 7: Script izinleri ayarlanıyor..."
find "$HOME_PROJECT" -name "*.sh" -exec chmod +x {} \; 2>/dev/null
ok "Script izinleri ayarlandı"

# ── 8. Env dosyaları ────────────────────────────────────────────────────────
info "Adım 8: Env dosyaları hazırlanıyor..."
cd "$HOME_PROJECT"
[ ! -f "hsm/hsm.env" ] && cp hsm/hsm.env.example hsm/hsm.env && ok "hsm.env oluşturuldu"
[ ! -f "backend/backend.env" ] && cp backend/backend.env.example backend/backend.env
# CA admin şifresini yaz
grep -q "FABRIC_CA_ADMIN_SECRET=adminpw" backend/backend.env 2>/dev/null || \
    echo "FABRIC_CA_ADMIN_SECRET=adminpw" >> backend/backend.env
ok "Env dosyaları hazır"

# ── 9. Docker network ───────────────────────────────────────────────────────
info "Adım 9: Docker network oluşturuluyor..."
docker network create bbg677_network 2>/dev/null && ok "bbg677_network oluşturuldu" || ok "bbg677_network zaten var"

# ── 10. Durum özeti ─────────────────────────────────────────────────────────
echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║            KURULUM TAMAMLANDI                ║"
echo "╚══════════════════════════════════════════════╝"
echo ""
echo "  Proje dizini: $HOME_PROJECT"
echo ""
echo "  Sonraki adımlar:"
echo ""
echo "  1. Fabric ağını başlat:"
echo "     cd ~/bbg677/network && ./network.sh up"
echo ""
echo "  2. Kanalları oluştur:"
echo "     ./network.sh create-channel"
echo ""
echo "  3. IPFS başlat:"
echo "     cd ~/bbg677/ipfs && docker compose -f docker-compose-ipfs.yaml up -d"
echo ""
echo "  4. HSM başlat:"
echo "     cd ~/bbg677/hsm && docker compose -f docker-compose-hsm.yaml up -d"
echo "     docker exec bbg677_hsm bash /app/scripts/init-hsm.sh"
echo ""
echo "  5. Backend başlat:"
echo "     cd ~/bbg677/backend && npm install && node src/server.js &"
echo ""
echo "  6. Frontend başlat:"
echo "     cd ~/bbg677/frontend && npm install && npm run dev &"
echo ""
echo "  VEYA hepsini otomatik:"
echo "     cd ~/bbg677 && bash demo.sh"
echo ""
