#!/bin/bash
echo "=== HSM durumu ==="
curl -s http://localhost:3200/api/keys/health

echo ""
echo "=== Backend yeniden başlatılıyor ==="
pkill -f "node src/server.js" 2>/dev/null || true
sleep 2

cd ~/bbg677/backend
nohup node src/server.js >> ~/bbg677/backend/logs/backend.log 2>&1 &
echo "Backend PID: $!"
sleep 5

echo "=== Backend sağlık ==="
curl -s http://localhost:4000/health

echo ""
echo "=== Upload testi ==="
echo "test" > /tmp/test.txt
curl -s -w "\nHTTP:%{http_code}" \
  -X POST http://localhost:4000/api/files/upload \
  -H 'X-Identity: {"mspId":"Org1MSP","userId":"org1-muhendis","clearance":"GIZLI"}' \
  -F "file=@/tmp/test.txt" \
  -F "classLevel=1" \
  -F "ownerID=org1-muhendis"
rm /tmp/test.txt
