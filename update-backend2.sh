#!/bin/bash
echo "Dosyalar kopyalanıyor..."
cp /mnt/c/Users/power/bbg677/backend/src/services/zkp.service.js ~/bbg677/backend/src/services/
cp /mnt/c/Users/power/bbg677/backend/src/services/hsm.service.js ~/bbg677/backend/src/services/
cp /mnt/c/Users/power/bbg677/backend/src/services/fabric.service.js ~/bbg677/backend/src/services/
cp /mnt/c/Users/power/bbg677/backend/src/routes/files.routes.js ~/bbg677/backend/src/routes/
cp /mnt/c/Users/power/bbg677/backend/src/controllers/files.controller.js ~/bbg677/backend/src/controllers/
echo "Kopyalama tamam"

echo "Backend yeniden baslatiliyor..."
pkill -f "node src/server.js" 2>/dev/null || true
sleep 2

cd ~/bbg677/backend
nohup node src/server.js >> ~/bbg677/backend/logs/backend.log 2>&1 &
echo "Backend PID: $!"
sleep 6

echo "=== Saglik kontrol ==="
curl -s http://localhost:4000/health

echo ""
echo "=== Upload testi ==="
echo "BBG677 Test Belgesi" > /tmp/test.txt
RESULT=$(curl -s -w "\nHTTP:%{http_code}" \
  -X POST http://localhost:4000/api/files/upload \
  -H 'X-Identity: {"mspId":"Org1MSP","userId":"org1-muhendis","clearance":"GIZLI"}' \
  -F "file=@/tmp/test.txt" \
  -F "classLevel=1" \
  -F "ownerID=org1-muhendis")
echo "$RESULT"
rm -f /tmp/test.txt

echo ""
echo "=== Dosya listesi ==="
curl -s "http://localhost:4000/api/files?ownerID=org1-muhendis&classLevel=1" \
  -H 'X-Identity: {"mspId":"Org1MSP","userId":"org1-muhendis","clearance":"GIZLI"}'
