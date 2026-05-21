#!/bin/bash
export PATH=/usr/local/go/bin:/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/network

ORGS=/home/kaan/bbg677/organizations
OCA="${ORGS}/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem"

echo "=== 1. Orderer ve peer'ları durdur ==="
cd /home/kaan/bbg677/network
docker compose -f docker-compose-test-net.yaml down --volumes 2>&1 | grep -E 'Remov|Stopp|Error'
sleep 3

echo ""
echo "=== 2. configtx.yaml'ı WSL'e kopyala ==="
cp /mnt/c/Users/power/bbg677/network/configtx.yaml /home/kaan/bbg677/network/configtx.yaml
echo "Yazarlar politikası kontrolü:"
grep "Writers:" /home/kaan/bbg677/network/configtx.yaml | head -5

echo ""
echo "=== 3. Yeni genesis blokları üret ==="
mkdir -p channel-artifacts
for CHANNEL_ID in ch-restricted ch-confidential ch-secret ch-topsecret; do
    case $CHANNEL_ID in
        ch-restricted)   PROFILE=RestrictedChannel ;;
        ch-confidential) PROFILE=ConfidentialChannel ;;
        ch-secret)       PROFILE=SecretChannel ;;
        ch-topsecret)    PROFILE=TopSecretChannel ;;
    esac
    configtxgen -profile "$PROFILE" \
        -outputBlock "channel-artifacts/${CHANNEL_ID}.block" \
        -channelID "$CHANNEL_ID" 2>&1 | grep -E 'Writing|FATA'
    [ -f "channel-artifacts/${CHANNEL_ID}.block" ] && echo "  [OK] ${CHANNEL_ID}.block" || echo "  [FAIL] ${CHANNEL_ID}"
done

echo ""
echo "=== 4. Orderer ve peer'ları başlat ==="
docker compose -f docker-compose-test-net.yaml up -d 2>&1 | grep -E 'Started|Error'
sleep 10

echo ""
echo "=== 5. Orderer'ı kanallara ekle ==="
ADMIN_TLS_KEY="${ORGS}/ordererOrganizations/bbg677.com/users/Admin@bbg677.com/tls/client.key"
ADMIN_TLS_CRT="${ORGS}/ordererOrganizations/bbg677.com/users/Admin@bbg677.com/tls/client.crt"
for CH in ch-restricted ch-confidential ch-secret ch-topsecret; do
    OUT=$(osnadmin channel join \
        --channelID "$CH" \
        --config-block "channel-artifacts/${CH}.block" \
        -o localhost:7053 \
        --ca-file "$OCA" \
        --client-cert "$ADMIN_TLS_CRT" \
        --client-key "$ADMIN_TLS_KEY" 2>&1)
    echo "$OUT" | grep -q '"status"' && echo "  [OK] $CH" || echo "  [FAIL] $CH: $OUT"
done
sleep 5

echo ""
echo "=== 6. Peer'ları kanallara ekle ==="
export FABRIC_CFG_PATH=/home/kaan/bbg677/config

join_peer() {
    local ORG=$1 PORT=$2 CH=$3
    local ORG_DIR="${ORGS}/peerOrganizations/org${ORG}.bbg677.com"
    export CORE_PEER_LOCALMSPID="Org${ORG}MSP"
    export CORE_PEER_ADDRESS="localhost:${PORT}"
    export CORE_PEER_MSPCONFIGPATH="${ORG_DIR}/users/Admin@org${ORG}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORG_DIR}/peers/peer0.org${ORG}.bbg677.com/tls/ca.crt"
    peer channel fetch 0 "/tmp/${CH}-org${ORG}.pb" -c "$CH" \
        -o localhost:7050 --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$OCA" 2>&1 | grep -E 'Received|Error'
    [ -f "/tmp/${CH}-org${ORG}.pb" ] || { echo "  [FAIL] fetch Org${ORG}→${CH}"; return; }
    OUT=$(peer channel join -b "/tmp/${CH}-org${ORG}.pb" 2>&1)
    echo "$OUT" | grep -qiE 'success|already' && echo "  [OK] Org${ORG}→${CH}" || echo "  [FAIL] Org${ORG}→${CH}: $OUT"
}

join_peer 1 7051 ch-restricted
join_peer 1 7051 ch-confidential; join_peer 2 8051 ch-confidential
join_peer 1 7051 ch-secret; join_peer 2 8051 ch-secret; join_peer 3 9051 ch-secret
join_peer 1 7051 ch-topsecret; join_peer 2 8051 ch-topsecret; join_peer 3 9051 ch-topsecret

echo ""
echo "=== 7. Chaincode paketini hazırla ==="
export FABRIC_CFG_PATH=/home/kaan/bbg677/config
export GOPATH=/home/kaan/go
cd /home/kaan/bbg677/chaincode/fileregistry
peer lifecycle chaincode package /tmp/fileregistry.tar.gz \
    --path /home/kaan/bbg677/chaincode/fileregistry \
    --lang golang --label fileregistry_1.0 2>&1 | grep -v INFO
echo "Paket: $(ls -lh /tmp/fileregistry.tar.gz | awk '{print $5}')"

echo ""
echo "=== 8. Tüm peer'lara kur ==="
for ORG_PORT in "1:7051" "2:8051" "3:9051"; do
    ORG=${ORG_PORT%%:*}; PORT=${ORG_PORT##*:}
    local ORG_DIR="${ORGS}/peerOrganizations/org${ORG}.bbg677.com"
    export CORE_PEER_LOCALMSPID="Org${ORG}MSP"
    export CORE_PEER_ADDRESS="localhost:${PORT}"
    export CORE_PEER_MSPCONFIGPATH="${ORG_DIR}/users/Admin@org${ORG}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORG_DIR}/peers/peer0.org${ORG}.bbg677.com/tls/ca.crt"
    peer lifecycle chaincode install /tmp/fileregistry.tar.gz 2>&1 | grep -E 'Installed|Error'
done

set_peer() {
    local n=$1 p=$2
    local ORG_DIR="${ORGS}/peerOrganizations/org${n}.bbg677.com"
    export CORE_PEER_LOCALMSPID="Org${n}MSP"
    export CORE_PEER_ADDRESS="localhost:${p}"
    export CORE_PEER_MSPCONFIGPATH="${ORG_DIR}/users/Admin@org${n}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORG_DIR}/peers/peer0.org${n}.bbg677.com/tls/ca.crt"
}

set_peer 1 7051
PKGID=$(peer lifecycle chaincode queryinstalled 2>&1 | grep "Package ID:" | awk '{print $3}' | tr -d ',')
echo "Package ID: $PKGID"

echo ""
echo "=== 9. Approve ve commit ==="
approve() {
    local n=$1 p=$2 ch=$3
    set_peer $n $p
    peer lifecycle chaincode approveformyorg \
        -o localhost:7050 --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$OCA" \
        --channelID "$ch" --name fileregistry --version 1.0 \
        --package-id "$PKGID" --sequence 1 2>&1 | grep -E 'committed|Error|FORB'
    echo "  Approve Org${n}→${ch}: $?"
}

commit() {
    local ch=$1; shift
    set_peer 1 7051
    local pargs=()
    while [ $# -gt 0 ]; do
        pargs+=(--peerAddresses "localhost:$2")
        pargs+=(--tlsRootCertFiles "${ORGS}/peerOrganizations/org${1}.bbg677.com/peers/peer0.org${1}.bbg677.com/tls/ca.crt")
        shift 2
    done
    peer lifecycle chaincode commit \
        -o localhost:7050 --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$OCA" \
        --channelID "$ch" --name fileregistry --version 1.0 --sequence 1 \
        "${pargs[@]}" 2>&1 | grep -E 'committed|Error'
    echo "  Commit ${ch}: $?"
}

approve 1 7051 ch-restricted
commit ch-restricted 1 7051

approve 1 7051 ch-confidential; approve 2 8051 ch-confidential
commit ch-confidential 1 7051 2 8051

approve 1 7051 ch-secret; approve 2 8051 ch-secret; approve 3 9051 ch-secret
commit ch-secret 1 7051 2 8051 3 9051

approve 1 7051 ch-topsecret; approve 2 8051 ch-topsecret; approve 3 9051 ch-topsecret
commit ch-topsecret 1 7051 2 8051 3 9051

echo ""
echo "=== SONUÇ ==="
set_peer 1 7051
for CH in ch-restricted ch-confidential ch-secret ch-topsecret; do
    R=$(peer lifecycle chaincode querycommitted --channelID "$CH" --name fileregistry 2>&1 | grep "Version:")
    [ -n "$R" ] && echo "  [OK] $CH" || echo "  [FAIL] $CH"
done

echo ""
echo "=== Backend yeniden başlat ==="
pkill -f "node src/server.js" 2>/dev/null || true
sleep 2
cd /home/kaan/bbg677/backend
nohup node src/server.js >> /home/kaan/bbg677/backend/logs/backend.log 2>&1 &
echo "Backend PID: $!"
sleep 8
curl -s http://localhost:4000/health
