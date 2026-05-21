#!/bin/bash
mkdir -p ~/hsm-simple
cp /mnt/c/Users/power/bbg677/hsm/api/kmip-server-simple.js ~/hsm-simple/

cat > ~/hsm-simple/package.json << 'PKGJSON'
{
  "name": "hsm-simple",
  "version": "1.0.0",
  "main": "kmip-server-simple.js",
  "dependencies": {
    "express": "^4.18.2",
    "winston": "^3.11.0"
  }
}
PKGJSON

cd ~/hsm-simple
npm install --silent 2>&1 | tail -2

# Eski HSM sürecini kapat
pkill -f kmip-server 2>/dev/null || true
sleep 2

# Yeni basit HSM başlat
nohup node kmip-server-simple.js > /tmp/hsm-simple.log 2>&1 &
echo "HSM PID: $!"
sleep 4

echo "=== Health Check ==="
curl -s http://localhost:3200/api/keys/health

echo ""
echo "=== DEK Test ==="
curl -s -X POST http://localhost:3200/api/keys/dek/generate \
  -H "Content-Type: application/json" \
  -d '{"orgName":"org1","fileID":"demo-test","classLevel":3}'
