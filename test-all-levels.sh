#!/bin/bash
echo "test" > /tmp/t.txt
for LEVEL in 1 2 3 4; do
    if [ "$LEVEL" -eq 4 ]; then
        USER="org1-admin"; CLEARANCE="COKGIZLI"
    else
        USER="org1-muhendis"; CLEARANCE="GIZLI"
    fi
    R=$(curl -s -w "\nHTTP:%{http_code}" \
      -X POST http://localhost:4000/api/files/upload \
      -H "X-Identity: {\"mspId\":\"Org1MSP\",\"userId\":\"${USER}\",\"clearance\":\"${CLEARANCE}\"}" \
      -F "file=@/tmp/t.txt" \
      -F "classLevel=$LEVEL" \
      -F "ownerID=${USER}")
    echo -n "  (user: $USER) "
    HTTP=$(echo "$R" | grep "HTTP:" | cut -d: -f2)
    FILEID=$(echo "$R" | grep -o '"fileID":"[^"]*"' | cut -d'"' -f4)
    if [ "$HTTP" = "201" ]; then
        echo "  classLevel=$LEVEL → [OK] HTTP 201 — fileID: $FILEID"
    else
        echo "  classLevel=$LEVEL → [FAIL] HTTP $HTTP — $(echo "$R" | grep -o '"error":"[^"]*"')"
    fi
done
rm -f /tmp/t.txt
