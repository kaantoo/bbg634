#!/bin/bash
echo "=== Login Test ==="
curl -s -w "\nHTTP:%{http_code}\n" \
  -X POST http://localhost:4000/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"mspId":"Org1MSP","userId":"org1-muhendis","clearance":"GIZLI"}'

echo ""
echo "=== Backend Log Son 10 Satir ==="
tail -10 /tmp/backend.log 2>/dev/null
