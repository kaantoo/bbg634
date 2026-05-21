#!/bin/bash
echo "=== SoftHSM Lib ==="
ls /usr/lib/softhsm/libsofthsm2.so 2>/dev/null || find / -name "libsofthsm2.so" 2>/dev/null | head -3

echo "=== Tüm Tokenlar ==="
softhsm2-util --show-slots | grep -E "Label|Initialized"

echo "=== ENV ==="
echo "ROOT_LABEL=$HSM_ROOT_TOKEN_LABEL"
echo "ORG1_LABEL=$HSM_ORG1_TOKEN_LABEL"
echo "ORG1_USER_PIN=$HSM_ORG1_USER_PIN"
