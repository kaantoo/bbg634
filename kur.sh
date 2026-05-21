#!/bin/bash
# BBG677 Tek Adım Kurulum
# WSL terminalinde çalıştır: bash /mnt/c/Users/power/bbg677/kur.sh

set -e
GREEN='\033[0;32m'; BLUE='\033[0;34m'; NC='\033[0m'
ok()   { echo -e "${GREEN}✓ $*${NC}"; }
info() { echo -e "${BLUE}→ $*${NC}"; }

echo "╔══════════════════════════════╗"
echo "║   BBG677 Kurulum Başlıyor    ║"
echo "╚══════════════════════════════╝"

# ── Docker ──────────────────────────────────────────────────────────────────
info "Docker kuruluyor..."
sudo apt-get update -qq
sudo apt-get install -y ca-certificates curl gnupg

sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | \
    sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg --yes
sudo chmod a+r /etc/apt/keyrings/docker.gpg

CODENAME=$(lsb_release -cs)
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.gpg] \
https://download.docker.com/linux/ubuntu ${CODENAME} stable" | \
    sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt-get update -qq
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
sudo usermod -aG docker "$USER"
sudo service docker start
ok "Docker: $(docker --version)"

# ── Node.js ─────────────────────────────────────────────────────────────────
info "Node.js 20 kuruluyor..."
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash - > /dev/null 2>&1
sudo apt-get install -y nodejs > /dev/null 2>&1
ok "Node.js: $(node --version)"

# ── Go ──────────────────────────────────────────────────────────────────────
info "Go 1.21 kuruluyor..."
if [ ! -f /usr/local/go/bin/go ]; then
    wget -q https://go.dev/dl/go1.21.0.linux-amd64.tar.gz -O /tmp/go.tar.gz
    sudo tar -C /usr/local -xzf /tmp/go.tar.gz
    rm /tmp/go.tar.gz
fi
export PATH=$PATH:/usr/local/go/bin
grep -q '/usr/local/go/bin' ~/.bashrc || echo 'export PATH=$PATH:/usr/local/go/bin' >> ~/.bashrc
ok "Go: $(go version)"

# ── Proje ───────────────────────────────────────────────────────────────────
info "Proje kopyalanıyor..."
if [ ! -d ~/bbg677 ]; then
    cp -r /mnt/c/Users/power/bbg677 ~/bbg677
fi
ok "Proje: ~/bbg677"

# ── Fabric binaries ─────────────────────────────────────────────────────────
info "Fabric 2.5 binary'leri indiriliyor (2-3 dk)..."
cd ~/bbg677
if [ ! -f ~/bbg677/bin/peer ]; then
    curl -sSL https://bit.ly/2ysbOFE | bash -s -- 2.5.0 1.5.0 -d -s
fi
export PATH=~/bbg677/bin:$PATH
grep -q 'bbg677/bin' ~/.bashrc || echo 'export PATH=~/bbg677/bin:$PATH' >> ~/.bashrc
ok "Fabric: $(peer version 2>&1 | head -1)"

# ── Diğer araçlar ────────────────────────────────────────────────────────────
sudo apt-get install -y jq make git > /dev/null 2>&1
ok "jq, make, git hazır"

# ── Env dosyaları ────────────────────────────────────────────────────────────
cd ~/bbg677
[ ! -f hsm/hsm.env ]        && cp hsm/hsm.env.example hsm/hsm.env
[ ! -f backend/backend.env ] && cp backend/backend.env.example backend/backend.env
grep -q 'FABRIC_CA_ADMIN_SECRET' backend/backend.env || \
    echo 'FABRIC_CA_ADMIN_SECRET=adminpw' >> backend/backend.env

# ── Docker network ───────────────────────────────────────────────────────────
docker network create bbg677_network 2>/dev/null || true
ok "Docker network hazır"

# ── Sonuç ────────────────────────────────────────────────────────────────────
echo ""
echo "╔══════════════════════════════════════════╗"
echo "║         KURULUM TAMAMLANDI ✓             ║"
echo "╚══════════════════════════════════════════╝"
echo ""
echo "Şimdi şunu çalıştır:"
echo ""
echo "  cd ~/bbg677"
echo "  bash demo.sh"
echo ""
