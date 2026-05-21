#!/bin/bash
# Channel Writers politikasını AND→OR yapıp chaincode'u tüm kanallara deploy eder
export PATH=/usr/local/go/bin:/home/kaan/bbg677/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export FABRIC_CFG_PATH=/home/kaan/bbg677/config

ORGS=/home/kaan/bbg677/organizations
OCA="${ORGS}/ordererOrganizations/bbg677.com/tlsca/tlsca.bbg677.com-cert.pem"
WORK=/tmp/channel-update
mkdir -p $WORK

set_peer() {
    local n=$1 p=$2
    export CORE_PEER_LOCALMSPID="Org${n}MSP"
    export CORE_PEER_ADDRESS="localhost:${p}"
    export CORE_PEER_MSPCONFIGPATH="${ORGS}/peerOrganizations/org${n}.bbg677.com/users/Admin@org${n}.bbg677.com/msp"
    export CORE_PEER_TLS_ENABLED=true
    export CORE_PEER_TLS_ROOTCERT_FILE="${ORGS}/peerOrganizations/org${n}.bbg677.com/peers/peer0.org${n}.bbg677.com/tls/ca.crt"
}

# ── Kanal politikasını güncelle ─────────────────────────────────────────
update_channel_writers() {
    local CH=$1
    echo ""
    echo "=== $CH: Writers politikası güncelleniyor ==="

    # 1. Mevcut config blok al
    set_peer 1 7051
    peer channel fetch config "${WORK}/${CH}_config.pb" \
        -c "$CH" -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$OCA" 2>&1 | grep -v INFO

    # 2. Proto → JSON
    configtxlator proto_decode \
        --input "${WORK}/${CH}_config.pb" \
        --type common.Block \
        --output "${WORK}/${CH}_config_block.json" 2>/dev/null

    # Config kısmını çıkar
    python3 -c "
import json, sys
with open('${WORK}/${CH}_config_block.json') as f:
    block = json.load(f)
config = block['data']['data'][0]['payload']['data']['config']
with open('${WORK}/${CH}_config.json', 'w') as f:
    json.dump(config, f)
"

    # 3. Writers politikasını OR olarak değiştir
    python3 << PYEOF
import json, copy

with open('${WORK}/${CH}_config.json') as f:
    config = json.load(f)

modified = copy.deepcopy(config)
app_policies = modified['channel_group']['groups']['Application']['policies']

# Mevcut Writers politikasını bul ve OR'a çevir
writers = app_policies.get('Writers', {})
policy_type = writers.get('policy', {}).get('type', 0)

if policy_type == 3:  # ImplicitMetaPolicy
    # ImplicitMeta → ANY (OR ile eşdeğer)
    writers['policy']['value']['rule'] = 'ANY'
    print(f"  ImplicitMeta Writers → ANY")
else:
    # Signature policy → ImplicitMeta ANY olarak değiştir
    writers['policy'] = {
        'type': 3,
        'value': {
            'rule': 'ANY',
            'sub_policy': 'Writers'
        }
    }
    print(f"  Writers → ImplicitMeta ANY")

modified['channel_group']['groups']['Application']['policies']['Writers'] = writers

with open('${WORK}/${CH}_modified.json', 'w') as f:
    json.dump(modified, f)
print("  Modifikasyon OK")
PYEOF

    # 4. JSON → Proto (modified)
    configtxlator proto_encode \
        --input "${WORK}/${CH}_config.json" \
        --type common.Config \
        --output "${WORK}/${CH}_config_orig.pb" 2>/dev/null

    configtxlator proto_encode \
        --input "${WORK}/${CH}_modified.json" \
        --type common.Config \
        --output "${WORK}/${CH}_config_modified.pb" 2>/dev/null

    # 5. Delta hesapla
    configtxlator compute_update \
        --channel_id "$CH" \
        --original "${WORK}/${CH}_config_orig.pb" \
        --updated "${WORK}/${CH}_config_modified.pb" \
        --output "${WORK}/${CH}_update.pb" 2>/dev/null

    UPDATE_SIZE=$(wc -c < "${WORK}/${CH}_update.pb" 2>/dev/null || echo 0)
    if [ "$UPDATE_SIZE" -lt 10 ]; then
        echo "  Değişiklik yok veya zaten OR politikası var — atlanıyor"
        return 0
    fi

    # 6. Update'i envelope'a sar
    python3 -c "
import json
update = open('${WORK}/${CH}_update.pb', 'rb').read()
import base64
payload = {
    'payload': {
        'header': {
            'channel_header': {
                'channel_id': '${CH}',
                'type': 2
            }
        },
        'data': {
            'config_update': base64.b64encode(update).decode()
        }
    }
}
" 2>/dev/null

    # configtxlator ile envelope oluştur
    echo '{}' > "${WORK}/${CH}_update_envelope.json"
    python3 << PYEOF2
import json, base64
with open('${WORK}/${CH}_update.pb', 'rb') as f:
    update_bytes = f.read()
envelope = {
    'payload': {
        'header': {
            'channel_header': {
                'channel_id': '${CH}',
                'type': 2
            }
        },
        'data': {
            'config_update': base64.b64encode(update_bytes).decode()
        }
    }
}
with open('${WORK}/${CH}_update_envelope.json', 'w') as f:
    json.dump(envelope, f)
PYEOF2

    configtxlator proto_encode \
        --input "${WORK}/${CH}_update_envelope.json" \
        --type common.Envelope \
        --output "${WORK}/${CH}_update_envelope.pb" 2>/dev/null

    # 7. Org1 imzala
    set_peer 1 7051
    peer channel signconfigtx -f "${WORK}/${CH}_update_envelope.pb" 2>&1 | grep -v INFO

    # 8. Gerekli org imzaları ekle (CH'ye göre)
    case "$CH" in
        ch-confidential)
            set_peer 2 8051
            peer channel signconfigtx -f "${WORK}/${CH}_update_envelope.pb" 2>&1 | grep -v INFO
            ;;
        ch-secret|ch-topsecret)
            set_peer 2 8051
            peer channel signconfigtx -f "${WORK}/${CH}_update_envelope.pb" 2>&1 | grep -v INFO
            set_peer 3 9051
            peer channel signconfigtx -f "${WORK}/${CH}_update_envelope.pb" 2>&1 | grep -v INFO
            ;;
    esac

    # 9. Güncellemeyi gönder
    set_peer 1 7051
    peer channel update \
        -f "${WORK}/${CH}_update_envelope.pb" \
        -c "$CH" \
        -o localhost:7050 \
        --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$OCA" 2>&1 | grep -v INFO
    echo "  Politika güncelleme exit: $?"
}

update_channel_writers ch-confidential
update_channel_writers ch-secret
update_channel_writers ch-topsecret

# ── Chaincode deploy ──────────────────────────────────────────────────
echo ""
echo "=== Chaincode deploy başlıyor ==="

CC_PKG=/tmp/fileregistry.tar.gz
CC_NAME=fileregistry
CC_VER=1.0
CC_SEQ=1

# Paketle
cd /home/kaan/bbg677/chaincode/fileregistry
peer lifecycle chaincode package $CC_PKG \
    --path /home/kaan/bbg677/chaincode/fileregistry \
    --lang golang --label fileregistry_1.0 2>&1 | grep -v INFO
echo "Paket: $(ls -lh $CC_PKG 2>&1 | awk '{print $5}')"

# Org2 ve Org3'e kur
set_peer 2 8051
peer lifecycle chaincode install $CC_PKG 2>&1 | grep -E 'Installed|Error'
set_peer 3 9051
peer lifecycle chaincode install $CC_PKG 2>&1 | grep -E 'Installed|Error'

# Package ID al
set_peer 1 7051
PKGID=$(peer lifecycle chaincode queryinstalled 2>&1 | grep "Package ID:" | awk '{print $3}' | tr -d ',')
echo "Package ID: $PKGID"
[ -z "$PKGID" ] && { echo "HATA: Package ID alınamadı"; exit 1; }

approve_and_commit() {
    local CH=$1; shift
    local ORGS_PORTS=("$@")

    echo ""
    echo "--- $CH ---"

    # Her org için approve
    local i=0
    while [ $i -lt ${#ORGS_PORTS[@]} ]; do
        local ORG=${ORGS_PORTS[$i]}
        local PORT=${ORGS_PORTS[$((i+1))]}
        set_peer $ORG $PORT
        peer lifecycle chaincode approveformyorg \
            -o localhost:7050 --ordererTLSHostnameOverride orderer.bbg677.com \
            --tls --cafile "$OCA" \
            --channelID "$CH" --name $CC_NAME --version $CC_VER \
            --package-id "$PKGID" --sequence $CC_SEQ 2>&1 | grep -E 'committed|Error|FORB'
        echo "  Approve Org${ORG}→${CH}: $?"
        i=$((i+2))
    done

    # Commit
    local pargs=()
    i=0
    while [ $i -lt ${#ORGS_PORTS[@]} ]; do
        local ORG=${ORGS_PORTS[$i]}
        local PORT=${ORGS_PORTS[$((i+1))]}
        pargs+=(--peerAddresses "localhost:${PORT}")
        pargs+=(--tlsRootCertFiles "${ORGS}/peerOrganizations/org${ORG}.bbg677.com/peers/peer0.org${ORG}.bbg677.com/tls/ca.crt")
        i=$((i+2))
    done

    set_peer 1 7051
    peer lifecycle chaincode commit \
        -o localhost:7050 --ordererTLSHostnameOverride orderer.bbg677.com \
        --tls --cafile "$OCA" \
        --channelID "$CH" --name $CC_NAME --version $CC_VER --sequence $CC_SEQ \
        "${pargs[@]}" 2>&1 | grep -E 'committed|Error'
    echo "  Commit ${CH}: $?"
}

approve_and_commit ch-confidential 1 7051 2 8051
approve_and_commit ch-secret       1 7051 2 8051 3 9051
approve_and_commit ch-topsecret    1 7051 2 8051 3 9051

echo ""
echo "=== Sonuç ==="
set_peer 1 7051
for CH in ch-restricted ch-confidential ch-secret ch-topsecret; do
    R=$(peer lifecycle chaincode querycommitted --channelID "$CH" --name fileregistry 2>&1 | grep "Version:")
    [ -n "$R" ] && echo "  [OK] $CH" || echo "  [FAIL] $CH"
done
