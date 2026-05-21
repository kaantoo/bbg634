# BBG677 Test Senaryolari — Rapor Bölüm 6.2

## Senaryo Listesi

| # | Senaryo | Açıklama |
|---|---------|----------|
| S1 | Gizli Dosya Kayıt | Org1 → GIZLI dosya yükle → endorsement(Org1+Org2+SSB) → ledger kaydı |
| S2 | Yetkili İndirme | Org2 → ZKP clearance kanıtıyla indirme → DOWNLOAD audit |
| S3 | Yetkisiz Erişim | Org3 (HO) → GIZLI dosyaya erişim → 403 ret → DENIED audit |
| S4 | Bütünlük İhlali | SHA-256 uyumsuzluğu → VerifyIntegrity false |
| S5 | Erişim İptali | Org1 → Org2 grant'i iptal et → REVOKE audit |

## Çalıştırma

```bash
cd ~/bbg677/tests
chmod +x run-all.sh scenarios/*.sh

# Tüm senaryolar (S1 → S2 → S3 → S4 → S5)
./run-all.sh

# Belirli senaryolar
./run-all.sh s1 s4

# Farklı backend
API_URL=http://192.168.1.10:4000 ./run-all.sh
```

## Gereksinimler

- Backend çalışıyor olmalı: `cd backend && node src/server.js`
- Fabric ağı ayakta olmalı: `cd network && ./network.sh up`
- IPFS swarm ayakta: `cd ipfs && docker compose up -d`
- HSM servisi: `cd hsm && docker compose up -d`

## Test Durumu ve Bağımlılıklar

Senaryolar birbirine bağımlıdır: **S1 → S2, S3, S4, S5**

S1'den üretilen `fileID`, `results/test-state.json` dosyasına kaydedilir
ve S2–S5 tarafından okunur. S1 atlanırsa sonraki senaryolar çıkış yapar.

## Test Kullanıcıları

| Kullanıcı | MSP | clearance | Level |
|-----------|-----|-----------|-------|
| test-org1-user | Org1MSP | GIZLI | 3 |
| test-org2-user | Org2MSP | GIZLI | 3 |
| test-org3-unauth | Org3MSP | HO | 1 |

## Dizin Yapısı

```
tests/
├── run-all.sh                     # Ana koşturucu
├── README.md                      # Bu dosya
├── helpers/
│   └── common.sh                  # Paylaşılan yardımcı fonksiyonlar
├── scenarios/
│   ├── s1-register-secret.sh      # S1: Dosya kayıt
│   ├── s2-authorized-download.sh  # S2: Yetkili indirme
│   ├── s3-unauthorized-access.sh  # S3: Yetkisiz erişim reddi
│   ├── s4-integrity-tamper.sh     # S4: Bütünlük ihlali
│   └── s5-revoke-access.sh        # S5: Erişim iptali
└── results/
    ├── test-state.json            # Senaryo arası paylaşılan durum
    └── test-run-YYYYMMDD-HHMMSS.log  # Koşturma logları
```

## API Kimlik Doğrulama

Tüm API istekleri `X-Identity` başlığı ile kimlik taşır:

```json
{"mspId":"Org1MSP","userId":"test-org1-user","clearance":"GIZLI"}
```

Backend URL varsayılan: `http://localhost:4000`  
Ortam değişkeniyle değiştirilebilir: `export API_URL=http://...`
