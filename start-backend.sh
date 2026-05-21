#!/bin/bash
pkill -f "node src/server.js" 2>/dev/null || true
sleep 2

cd ~/bbg677/backend
node src/server.js >> ~/bbg677/backend/logs/backend.log 2>&1 &
echo "PID: $!"

sleep 8
curl -s http://localhost:4000/health
echo ""

echo "=== Upload test ==="
echo "Test dosya" > /tmp/test.txt
curl -s -w "\nHTTP:%{http_code}" \
  -X POST http://localhost:4000/api/files/upload \
  -H 'X-Identity: {"mspId":"Org1MSP","userId":"org1-muhendis","clearance":"GIZLI"}' \
  -F "file=@/tmp/test.txt" \
  -F "classLevel=1" \
  -F "ownerID=org1-muhendis"
rm -f /tmp/test.txt
echo ""

echo "=== Recent logs ==="
tail -15 ~/bbg677/backend/logs/backend.log
