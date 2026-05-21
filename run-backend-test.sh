#!/bin/bash
pkill -f "node src/server.js" 2>/dev/null || true
sleep 2

cd ~/bbg677/backend
nohup node src/server.js >> ~/bbg677/backend/logs/backend.log 2>&1 &
echo "PID: $!"

sleep 12
echo "=== Health ==="
curl -s http://localhost:4000/health

echo ""
echo "=== File list ==="
curl -s "http://localhost:4000/api/files?ownerID=org1-muhendis&classLevel=1" \
  -H 'X-Identity: {"mspId":"Org1MSP","userId":"org1-muhendis","clearance":"GIZLI"}'

echo ""
echo "=== Second upload test ==="
echo "Ikinci test dosya" > /tmp/test2.txt
curl -s -w "\nHTTP:%{http_code}" \
  -X POST http://localhost:4000/api/files/upload \
  -H 'X-Identity: {"mspId":"Org1MSP","userId":"org1-muhendis","clearance":"GIZLI"}' \
  -F "file=@/tmp/test2.txt" \
  -F "classLevel=1" \
  -F "ownerID=org1-muhendis"
rm -f /tmp/test2.txt
