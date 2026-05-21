#!/bin/bash
# Node.js + Go + Proje + Fabric kurulumu

echo "→ Node.js kuruluyor..."
curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash - > /dev/null 2>&1
sudo apt-get install -y nodejs > /dev/null 2>&1
echo "✓ Node.js: $(node --version)"

echo "→ Go kuruluyor..."
if [ ! -f /usr/local/go/bin/go ]; then
    wget -q https://go.dev/dl/go1.21.0.linux-amd64.tar.gz -O /tmp/go.tar.gz
    sudo tar -C /usr/local -xzf /tmp/go.tar.gz
    rm /tmp/go.tar.gz
fi
export PATH=$PATH:/usr/local/go/bin
grep -q '/usr/local/go/bin' ~/.bashrc || echo 'export PATH=$PATH:/usr/local/go/bin' >> ~/.bashrc
echo "✓ Go: $(go version)"

echo "→ jq, make, git kuruluyor..."
sudo apt-get install -y jq make git > /dev/null 2>&1
echo "✓ Araçlar hazır"

echo "→ Proje kopyalanıyor..."
if [ ! -d ~/bbg677 ]; then
    cp -r /mnt/c/Users/power/bbg677 ~/bbg677
    echo "✓ Proje kopyalandı"
else
    echo "✓ Proje zaten mevcut"
fi

echo "→ Fabric 2.5 binary indiriliyor (2-3 dk)..."
cd ~/bbg677
if [ ! -f ~/bbg677/bin/peer ]; then
    curl -sSL https://bit.ly/2ysbOFE | bash -s -- 2.5.0 1.5.0 -d -s
fi
export PATH=~/bbg677/bin:$PATH
grep -q 'bbg677/bin' ~/.bashrc || echo 'export PATH=~/bbg677/bin:$PATH' >> ~/.bashrc
echo "✓ Fabric: $(peer version 2>&1 | head -1)"

echo "→ Env dosyaları hazırlanıyor..."
cd ~/bbg677
[ ! -f hsm/hsm.env ] && cp hsm/hsm.env.example hsm/hsm.env
[ ! -f backend/backend.env ] && cp backend/backend.env.example backend/backend.env
grep -q 'FABRIC_CA_ADMIN_SECRET' backend/backend.env || echo 'FABRIC_CA_ADMIN_SECRET=adminpw' >> backend/backend.env
echo "✓ Env dosyaları hazır"

echo "→ Docker network oluşturuluyor..."
sudo service docker start > /dev/null 2>&1
docker network create bbg677_network 2>/dev/null || true
echo "✓ Docker network hazır"

echo ""
echo "╔══════════════════════════════════════════╗"
echo "║         KURULUM TAMAMLANDI ✓             ║"
echo "╚══════════════════════════════════════════╝"
echo ""
echo "Şimdi çalıştır:"
echo "  cd ~/bbg677 && bash demo.sh"
