#!/bin/bash
# Mevcut HSM sürecini durdur
docker exec bbg677_hsm pkill -f kmip-server.js 2>/dev/null || true
docker exec bbg677_hsm pkill -f kmip-server-simple.js 2>/dev/null || true
sleep 2

# Basit HSM'i başlat (pkcs11 yerine Node.js crypto)
docker exec -d bbg677_hsm node /app/kmip-server-simple.js
sleep 3

# Test
echo "=== HSM Health ==="
curl -s http://localhost:3200/api/keys/health

echo ""
echo "=== DEK Test ==="
curl -s -X POST http://localhost:3200/api/keys/dek/generate \
  -H "Content-Type: application/json" \
  -d '{"orgName":"org1","fileID":"test-123","classLevel":3}'
