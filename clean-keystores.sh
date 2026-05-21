#!/bin/bash
ORGS_DIR=/home/kaan/bbg677/organizations
DOMAIN=bbg677.com

clean_keystore() {
    local KEYSTORE_DIR=$1
    local FILES=($(ls "$KEYSTORE_DIR" 2>/dev/null))
    if [ ${#FILES[@]} -le 1 ]; then
        return
    fi
    # Keep only the newest file
    local NEWEST=$(ls -t "$KEYSTORE_DIR" | head -1)
    for f in "${FILES[@]}"; do
        if [ "$f" != "$NEWEST" ]; then
            rm -f "${KEYSTORE_DIR}/${f}"
            echo "  Removed old key: $f from $KEYSTORE_DIR"
        fi
    done
}

echo "=== Cleaning keystores ==="
for ORG_NUM in 1 2 3; do
    ORG_DOMAIN="org${ORG_NUM}.${DOMAIN}"
    ORG_DIR="${ORGS_DIR}/peerOrganizations/${ORG_DOMAIN}"
    for USER_DIR in "${ORG_DIR}/users"/*/; do
        KS="${USER_DIR}msp/keystore"
        if [ -d "$KS" ]; then
            COUNT=$(ls "$KS" 2>/dev/null | wc -l)
            if [ "$COUNT" -gt 1 ]; then
                echo "Cleaning ${KS} ($COUNT keys)..."
                clean_keystore "$KS"
            fi
        fi
    done
done

echo ""
echo "=== Verify org1-muhendis ==="
ls ~/bbg677/organizations/peerOrganizations/org1.${DOMAIN}/users/org1-muhendis@org1.${DOMAIN}/msp/keystore/
