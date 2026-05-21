# BBG677 — Blokzincir Tabanlı Gizli Belge Yönetim Sistemi

**Hacettepe Üniversitesi · Bilgisayar Mühendisliği Yüksek Lisans**  
**Ders:** Bilgi Güvenliği  
**Konu:** Savunma Sanayii için Blokzincir Tabanlı Gizlenmiş Belge Yönetimi

---

## İçindekiler

1. [Proje Özeti](#1-proje-özeti)
2. [Motivasyon ve Problem Tanımı](#2-motivasyon-ve-problem-tanımı)
3. [Sistem Mimarisi](#3-sistem-mimarisi)
4. [Teknoloji Yığını](#4-teknoloji-yığını)
5. [Güvenlik Katmanları](#5-güvenlik-katmanları)
6. [Blokzincir Tasarımı](#6-blokzincir-tasarımı)
7. [Akıllı Kontrat (Chaincode)](#7-akıllı-kontrat-chaincode)
8. [Veri Modeli](#8-veri-modeli)
9. [Özel Veri Koleksiyonları (PDC)](#9-özel-veri-koleksiyonları-pdc)
10. [API Referansı](#10-api-referansı)
11. [Kurulum ve Çalıştırma](#11-kurulum-ve-çalıştırma)
12. [Kullanıcı Rehberi](#12-kullanıcı-rehberi)
13. [Güvenlik Analizi](#13-güvenlik-analizi)
14. [Sınırlılıklar ve Gelecek Çalışmalar](#14-sınırlılıklar-ve-gelecek-çalışmalar)

---

## 1. Proje Özeti

BBG677, savunma sanayiindeki gizli belgelerin yaşam döngüsünü — oluşturma, depolama, paylaşım ve denetim — blokzincir teknolojisi ile güvence altına alan bir **Proof-of-Concept (PoC)** sistemidir.

Sistem beş temel güvenlik garantisini kriptografik olarak sağlar:

| Güvenlik Özelliği | Mekanizma |
|---|---|
| **Gizlilik** | AES-256-GCM şifreleme + SoftHSM anahtar yönetimi |
| **Bütünlük** | SHA-256 özeti → Hyperledger Fabric blokzincir kaydı |
| **İnkar Edilemezlik** | Değiştirilemez denetim izi → blokzincir transaction'ları |
| **Erişim Kontrolü** | STANAG 4774 sınıflandırma + X.509 sertifika tabanlı yetki |
| **Gizlilik İspatı** | Groth16 Sıfır Bilgi İspatı (ZKP) |

---

## 2. Motivasyon ve Problem Tanımı

### 2.1 Mevcut Sistemlerin Zafiyetleri

Geleneksel merkezi belge yönetim sistemlerinde üç kritik sorun bulunmaktadır:

**Tek Nokta Güveni (Single Point of Trust)**  
Tüm erişim kontrol kararları ve kayıtlar merkezi bir sunucuda tutulmaktadır. Bu sunucunun ele geçirilmesi, ihlal edilmesi veya yöneticinin kötü niyetle hareket etmesi durumunda sistem bütünlüğü kaybolmaktadır.

**Kayıt Manipülasyonu**  
Merkezi log sistemleri, yeterli yetkiye sahip bir saldırgan tarafından silinebilir veya değiştirilebilir. "Kim neye baktı" sorusu teknik olarak kanıtlanamamaktadır.

**Belge Bütünlüğü**  
Bir belgenin iletim veya depolama sürecinde değiştirilip değiştirilmediğini sonradan ispat edecek kriptografik mekanizma bulunmamaktadır.

### 2.2 Blokzincirin Sunduğu Çözüm

Hyperledger Fabric'in **dağıtık güven modeli**, yukarıdaki sorunları şu şekilde çözmektedir:

- Hiçbir tek organizasyon sistemi tek başına kontrol edemez
- Kayıtlar birden fazla organizasyonun peer'ı tarafından doğrulanır ve saklanır
- Akıllı kontrat kuralları değiştirilemez kodla uygulanır
- Tüm işlemler kriptografik imzayla bağlanır

---

## 3. Sistem Mimarisi

```
┌─────────────────────────────────────────────────────────────┐
│                    KULLANICI KATMANI                        │
│              React Frontend (Vite + TypeScript)             │
│                     localhost:5173                          │
└───────────────────────┬─────────────────────────────────────┘
                        │ HTTP / REST
┌───────────────────────▼─────────────────────────────────────┐
│                   UYGULAMA KATMANI                          │
│              Node.js Backend (Express.js)                   │
│                     localhost:4000                          │
│                                                             │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌───────────────┐  │
│  │  Auth    │ │  Files   │ │  Audit   │ │  Crypto/HSM   │  │
│  │Middleware│ │Controller│ │Controller│ │   Service     │  │
│  └──────────┘ └──────────┘ └──────────┘ └───────────────┘  │
└──────┬─────────────────┬───────────────────────────────────┘
       │                 │
       │ gRPC            │ HTTP
       │                 │
┌──────▼──────┐   ┌──────▼──────────────────────────────────┐
│  FABRIC     │   │          IPFS KATMANI                   │
│  GATEWAY    │   │   Özel IPFS Düğümü (localhost:5001)     │
│  SDK        │   │   Şifreli içerik depolama               │
└──────┬──────┘   └─────────────────────────────────────────┘
       │
┌──────▼──────────────────────────────────────────────────────┐
│               BLOKZINCIR KATMANI                            │
│                  Hyperledger Fabric 2.5                     │
│                                                             │
│  ┌─────────────┐ ┌───────────────┐ ┌─────────────────────┐  │
│  │ch-restricted│ │ch-confidential│ │ch-secret            │  │
│  │  (Org1)     │ │  (Org1+2)     │ │ch-topsecret (1+2+3) │  │
│  └─────────────┘ └───────────────┘ └─────────────────────┘  │
│                                                             │
│  ┌───────────────────────────────────────────────────────┐  │
│  │           fileregistry Chaincode (Go)                 │  │
│  └───────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────┘
```

### 3.1 Organizasyon Yapısı

| Organizasyon | MSP ID | Peer Portu | CA Portu | Rol |
|---|---|---|---|---|
| Org1 (Ana Yüklenici) | Org1MSP | 7051 | 7054 | Tüm kanallar |
| Org2 (Alt Yüklenici) | Org2MSP | 8051 | 8054 | ch-confidential, ch-secret, ch-topsecret |
| Org3 (Denetleyici) | Org3MSP | 9051 | 9054 | ch-secret, ch-topsecret |
| OrdererOrg | OrdererMSP | 7050 | — | Tüm kanallar |

---

## 4. Teknoloji Yığını

### 4.1 Blokzincir Katmanı

| Bileşen | Versiyon | Açıklama |
|---|---|---|
| Hyperledger Fabric | 2.5.x | İzinli dağıtık defter altyapısı |
| Go (Chaincode) | 1.21.12 | Akıllı kontrat geliştirme dili |
| fabric-contract-api-go | v1.2.2 | Chaincode SDK |
| Raft Consensus | — | Orderer consensus mekanizması (etcdraft) |
| Channel Participation API | — | Sistem kanalı olmadan kanal yönetimi |

### 4.2 Backend

| Bileşen | Versiyon | Açıklama |
|---|---|---|
| Node.js | 18+ | Uygulama çalışma ortamı |
| Express.js | 4.18.x | HTTP framework |
| @hyperledger/fabric-gateway | 1.4.x | Fabric ağ iletişimi |
| snarkjs | 0.7.x | Groth16 ZKP doğrulama |
| multer | 1.4.x | Dosya yükleme işleme |
| winston | 3.11.x | Yapılandırılmış log sistemi |
| node-fetch | 3.3.x | IPFS HTTP iletişimi |

### 4.3 Frontend

| Bileşen | Versiyon | Açıklama |
|---|---|---|
| React | 18.3.x | UI framework |
| TypeScript | 5.4.x | Tip güvenli geliştirme |
| Vite | 5.2.x | Build aracı ve geliştirme sunucusu |
| Tailwind CSS | 3.4.x | Utility-first CSS framework |
| React Router | 6.23.x | İstemci taraflı yönlendirme |

### 4.4 Güvenlik Bileşenleri

| Bileşen | Açıklama |
|---|---|
| IPFS (Kubo) | Dağıtık, içerik adresli şifreli depolama |
| SoftHSM v2 | Yazılım tabanlı Donanım Güvenlik Modülü — anahtar yönetimi |
| Fabric CA | X.509 sertifika yönetim otoritesi |
| AES-256-GCM | Kimlik doğrulamalı simetrik şifreleme |
| Groth16 ZKP | Sıfır bilgi ispatı — yetkiyi içeriği açıklamadan ispatlama |

---

## 5. Güvenlik Katmanları

### 5.1 Kimlik ve Yetkilendirme

Her kullanıcı Fabric CA tarafından verilen X.509 sertifikasıyla tanımlanır. Sertifikalara özel STANAG 4774 uyumlu gizlilik yetkisi (`clearance`) attribute'u işlenir:

```
clearance = HO       → Seviye 1 (Hizmete Özel)
clearance = OZEL     → Seviye 2 (Özel)
clearance = GIZLI    → Seviye 3 (Gizli)
clearance = COKGIZLI → Seviye 4 (Çok Gizli)
```

Chaincode'da `getClearanceLevel()` fonksiyonu, transaction gönderen kullanıcının sertifikasından bu attribute'u okuyarak yetkisini belirler. Yetki seviyesi yetersiz olan işlemler chaincode seviyesinde reddedilir ve DENIED audit kaydı oluşturulur.

### 5.2 Dosya Şifreleme Akışı

```
YÜKLEME:
Plaintext
  → SHA-256 hesapla
  → AES-256-GCM ile şifrele (HSM'den DEK üret)
  → Şifreli içeriği özel IPFS'e yükle → CID al
  → ZKP üret (Groth16)
  → Blockchain'e kaydet: CID + SHA256 + ZKP + metadata

İNDİRME:
Blockchain'den FileRecord al
  → IPFS'ten şifreli içerik al (CID ile)
  → HSM'den DEK çöz
  → AES-256-GCM ile deşifrele
  → Plaintext kullanıcıya gönder
```

**DEK (Data Encryption Key) Yönetimi:**  
Her dosya için benzersiz bir DEK üretilir. DEK, SoftHSM'de saklanan organizasyon anahtarıyla şifrelenip (wrap) saklanır. Dosya içeriği hiçbir zaman şifresiz iletilmez veya saklanmaz.

### 5.3 Sıfır Bilgi İspatı (ZKP)

Groth16 protokolü kullanılarak kullanıcı, gizlilik yetkisini açıklamadan "belirli bir seviyeye erişim hakkım var" iddiasını matematiksel olarak ispatlayabilir. Bu ispat `RegisterFile` işleminde chaincode'a iletilir ve doğrulanır.

> **Not:** Mevcut PoC'da ZKP doğrulaması yapısal stub modunda çalışmaktadır (`DEMO_BYPASS`). Gerçek Groth16 circuit tanımlanmış olmakla birlikte production doğrulaması gelecek çalışma kapsamındadır.

### 5.4 Özel Veri Koleksiyonları (PDC)

Dosyaların CID ve SHA-256 bilgileri hassas veri olarak değerlendirilir; seviye 2–4 dosyalar için bu veriler özel veri koleksiyonlarında (PDC) saklanır. PDC verileri yalnızca yetkili organizasyonların peer'larında tutulur; diğer organizasyonlar bu verilerin hash'ini görebilir ancak içeriğine erişemez.

---

## 6. Blokzincir Tasarımı

### 6.1 Kanal Yapısı

Sistem, **ayrı kanalların fiziksel izolasyon sağlaması** prensibine dayanmaktadır:

| Kanal | Sınıf | Üyeler | Kullanım Amacı |
|---|---|---|---|
| `ch-restricted` | Hizmete Özel (1) | Org1 | Org1'e özel iç belgeler |
| `ch-confidential` | Özel (2) | Org1 + Org2 | Yükleniciler arası belgeler |
| `ch-secret` | Gizli (3) | Org1 + Org2 + Org3 | Denetleyici dahil belgeler |
| `ch-topsecret` | Çok Gizli (4) | Org1 + Org2 + Org3 | En üst gizlilik belgeler |

**Kanal izolasyonunun önemi:** Her kanal kendi genesis bloğuna, kendi ledger'ına ve kendi chaincode instance'ına sahiptir. Hizmete Özel kanalındaki bir transaction, Gizli kanalına hiçbir şekilde sızmaz.

### 6.2 Onay Politikası (Endorsement Policy)

Tüm kanallar `OR` tabanlı onay politikası kullanır:

```yaml
# ch-secret örneği
Endorsement:
  Type: Signature
  Rule: "OR('Org1MSP.peer', 'Org2MSP.peer', 'Org3MSP.peer')"
```

### 6.3 Chaincode Yaşam Döngüsü

Fabric 2.x yeni lifecycle kullanılmıştır:

```
package → install (tüm peer'lar) → approveformyorg (her org) → commit (kanala)
```

Mevcut durum: `fileregistry` chaincode **sequence 6**, version `3.0` olarak tüm kanallarda aktiftir.

---

## 7. Akıllı Kontrat (Chaincode)

**Dosya:** `chaincode/fileregistry/chaincode/fileregistry.go`  
**Dil:** Go 1.21.12  
**Framework:** `fabric-contract-api-go v1.2.2`

### 7.1 İşlem Fonksiyonları

#### `RegisterFile(ctx, fileID, cid, sha256Hash, classLabel, ownerID, timestamp, zkProof)`
Yeni bir gizli belgeyi ledger'a kaydeder.

1. Tüm parametreleri doğrular (SHA-256 formatı, IPFS CID formatı, RFC3339 timestamp, STANAG 4774 classLabel)
2. İşlem yapanın gizlilik yetkisini X.509 sertifikasından okur
3. Yetki kontrolü: `callerLevel >= classLevel` — aksi hâlde DENIED audit kaydı + hata
4. Groth16 ZKP doğrulaması
5. Duplicate fileID ve CID kontrolü
6. `FileRecord`'u public state'e yazar (`FILE~<fileID>`)
7. `FilePrivateData`'yı (CID, SHA256, ZKP) uygun PDC'ye veya public state'e yazar
8. REGISTER denetim izi kaydı oluşturur

#### `GrantAccess(ctx, fileID, granteeID, expiresAt, justification)`
Belirli bir kullanıcıya süreli erişim yetkisi verir.

- `expiresAt` gelecekte RFC3339 formatında olmalı
- İşlem yapanın yetkisi `>= dosyanın sınıflandırma seviyesi`
- Aynı (fileID, granteeID) için aktif grant olmamalı
- GRANT denetim izi kaydı oluşturur

#### `RevokeAccess(ctx, fileID, granteeID, reason)`
Verilen erişim iznini iptal eder. Grant kaydı silinmez; `Revoked=true`, `RevokedAt` ve `RevokeReason` güncellenir. Bu yaklaşım denetim izinin bütünlüğünü korur.

#### `LogAccess(ctx, fileID, accessorID, action)`
Bir erişim olayını denetim izine kaydeder.  
Geçerli action değerleri: `REGISTER, READ, DOWNLOAD, DENIED, GRANT, REVOKE, VERIFY`

#### `VerifyIntegrity(ctx, fileID, providedHash) bool`
Dosyanın SHA-256 özetini blockchain'deki kayıtlı değerle karşılaştırır. Sonucu döner ve VERIFY denetim izi kaydı oluşturur.

### 7.2 Sorgulama Fonksiyonları

| Fonksiyon | Dönüş | Açıklama |
|---|---|---|
| `GetFile(fileID)` | `*FileRecord` | Tek dosyanın public metadata'sı |
| `QueryFilesByOwner(ownerID)` | `[]*FileQueryResult` | Sahibe göre dosya listesi |
| `QueryAuditTrail(fileID)` | `[]*AuditQueryResult` | Dosyanın tüm denetim kayıtları |

### 7.3 Denetim İzi Mekanizması

Her anlamlı işlem composite key kullanılarak ledger'a yazılır:

```go
key = CreateCompositeKey("AUDIT~", []string{fileID, entryID})
```

`GetStateByPartialCompositeKey("AUDIT~", []string{fileID})` ile belirli bir dosyanın tüm audit kayıtlarına erişilir. Bu kayıtlar blockchain transaction'larına gömülü olduğundan değiştirilemez.

---

## 8. Veri Modeli

### FileRecord (Public State)
```json
{
  "docType": "FILE",
  "fileID": "uuid-v4",
  "classLabel": "GIZLI",
  "classLevel": 3,
  "ownerID": "org1-muhendis",
  "timestamp": "2026-05-21T10:00:00Z",
  "registeredBy": "Org1MSP",
  "registeredAt": "2026-05-21T10:00:01Z"
}
```

### FilePrivateData (PDC veya Public State — Seviye 1)
```json
{
  "fileID": "uuid-v4",
  "cid": "bafkreib3fyy2noyg3sk2v22w2w2fcrklamrzfepzo4egg332t4d5ojvohy",
  "sha256": "a3b1c2d4e5f6...",
  "zkProof": "DEMO_BYPASS"
}
```

### AccessGrant (Public State)
```json
{
  "docType": "GRANT",
  "grantID": "uuid-v4",
  "fileID": "uuid-v4",
  "granteeID": "org2-muhendis",
  "grantedBy": "Org1MSP::org1-muhendis",
  "expiresAt": "2026-06-01T00:00:00Z",
  "justification": "Proje koordinasyonu için gereklidir",
  "grantedAt": "2026-05-21T10:05:00Z",
  "revoked": false
}
```

### AuditEntry (Public State — Composite Key)
```json
{
  "docType": "AUDIT",
  "entryID": "uuid-v4",
  "fileID": "uuid-v4",
  "accessorID": "Org1MSP::org1-muhendis",
  "action": "REGISTER",
  "timestamp": "2026-05-21T10:00:01Z",
  "txID": "a3b1c2...",
  "details": "GIZLI"
}
```

---

## 9. Özel Veri Koleksiyonları (PDC)

Hassas dosya verileri (CID, SHA-256) sınıflandırma seviyesine göre farklı PDC'lerde saklanır:

| Koleksiyon | Seviye | Üyeler | requiredPeerCount |
|---|---|---|---|
| Public State (`FILE_PD~`) | 1 — Hizmete Özel | Tümü | — |
| `pdc-conf` | 2 — Özel | Org1, Org2 | 1 |
| `pdc-sec` | 3 — Gizli | Org1, Org2, Org3 | 1 |
| `pdc-ts` | 4 — Çok Gizli | Org1, Org2, Org3 | 1 |

PDC'deki veriler yalnızca koleksiyona üye organizasyonların peer'larında fiziksel olarak tutulur. Diğer organizasyonlar yalnızca bu verilerin hash'ini (RWSET hash) görebilir; içeriğine erişemez.

---

## 10. API Referansı

Backend `localhost:4000` üzerinde çalışır. Tüm endpoint'ler `X-Identity` header'ı gerektirir:

```
X-Identity: {"mspId":"Org1MSP","userId":"org1-muhendis","clearance":"GIZLI"}
```

### Dosya İşlemleri

| Method | Endpoint | Açıklama |
|---|---|---|
| `POST` | `/api/files/upload` | Dosya yükleme (multipart/form-data) |
| `GET` | `/api/files?ownerID=X&classLevel=N` | Dosya listesi |
| `GET` | `/api/files/shared` | Paylaşılan dosyalar |
| `GET` | `/api/files/:id/download` | Dosya indirme |
| `GET` | `/api/files/:id/verify` | Bütünlük doğrulama |
| `POST` | `/api/files/:id/grant` | Erişim verme |
| `POST` | `/api/files/:id/revoke` | Erişim iptal |

### Denetim

| Method | Endpoint | Açıklama |
|---|---|---|
| `GET` | `/api/audit/:fileId?classLevel=N` | Dosya denetim izi |

### Sağlık

| Method | Endpoint | Açıklama |
|---|---|---|
| `GET` | `/health` | Sistem sağlık durumu |

---

## 11. Kurulum ve Çalıştırma

### 11.1 Gereksinimler

| Gereksinim | Versiyon |
|---|---|
| WSL2 (Ubuntu 22.04) | — |
| Docker + Docker Compose | 24.x+ |
| Go | 1.21.12 |
| Node.js | 18+ |
| Hyperledger Fabric binaries | 2.5.x |
| SoftHSM2 | 2.x |
| IPFS Kubo | 0.20+ |

### 11.2 Ağı Başlatma

```bash
# 1. Docker container'larını başlat
cd /home/kaan/bbg677/network
docker compose -f docker-compose-test-net.yaml up -d
sleep 10

# 2. Kanalları oluştur ve chaincode deploy et
./reset-channels-deploy.sh

# 3. Backend başlat
cd /home/kaan/bbg677/backend
nohup node src/server.js >> logs/backend.log 2>&1 &

# 4. Frontend başlat
cd /home/kaan/bbg677/frontend
npm run dev -- --host
```

Uygulama `http://localhost:5173` adresinde erişilebilir.

### 11.3 Tanımlı Kullanıcılar

Her organizasyon için dört gizlilik seviyesinde kullanıcı tanımlıdır:

| Kullanıcı | Organizasyon | Yetki | Seviye | Şifre |
|---|---|---|---|---|
| `org1-user-ho` | Org1MSP | Hizmete Özel | 1 | `userpw` |
| `org1-user-ozel` | Org1MSP | Özel | 2 | `userpw` |
| `org1-muhendis` | Org1MSP | Gizli | 3 | `userpw` |
| `org1-admin` | Org1MSP | Çok Gizli | 4 | `adminpw` |
| `org2-muhendis` | Org2MSP | Gizli | 3 | `userpw` |
| `org2-admin` | Org2MSP | Çok Gizli | 4 | `adminpw` |
| `org3-muhendis` | Org3MSP | Gizli | 3 | `userpw` |
| `org3-admin` | Org3MSP | Çok Gizli | 4 | `adminpw` |

---

## 12. Kullanıcı Rehberi

### Giriş
`http://localhost:5173` → User ID + Organizasyon + Gizlilik yetkisi seç → Giriş.

### Dosya Yükleme
"+ Dosya Yükle" → Dosya seç → Sınıflandırma seviyesi belirle → Yükle.  
Kullanıcı kendi yetki seviyesinin üstünde sınıflandırma yapamaz.

### Bütünlük Doğrulama
Dosya detayı → "Bütünlüğü Doğrula". Sistem SHA-256 özetini blockchain kaydıyla karşılaştırır.

### Erişim Yönetimi
Dosya detayı → "Erişim Yönet" → Kullanıcı ID + Son tarih + Gerekçe → "Erişim Ver".  
Yetki iptal için "Erişimi İptal Et" sekmesi kullanılır.

### Denetim İzi
Sol menü → "Denetim İzi" → Tüm erişim olayları kronolojik sırayla listelenir.

---

## 13. Güvenlik Analizi

### 13.1 Tehdit Modeli

| Tehdit | Karşı Önlem |
|---|---|
| Yetkisiz dosya erişimi | X.509 sertifika + chaincode seviyesinde yetki kontrolü |
| Gizlilik ihlali (içerik sızıntısı) | AES-256-GCM şifreleme; IPFS'te plaintext hiç bulunmaz |
| Denetim kaydı manipülasyonu | Blockchain kayıtları değiştirilemez; birden fazla peer doğrular |
| Anahtar çalınması | SoftHSM; üretimde fiziksel HSM ile ikame edilmeli |
| Tekrar saldırısı (Replay Attack) | Her transaction benzersiz Fabric txID ve ECDSA imzasıyla bağlıdır |
| Sybil saldırısı | İzinli blockchain; yeni üye eklemek çoğunluk onayı gerektirir |
| İçeriden tehdit (Insider Threat) | Çok taraflı onay; hiçbir organizasyon sistemi tek başına kontrol edemez |

### 13.2 Kriptografik Güvenceler

| Algoritma | Standart | Kullanım |
|---|---|---|
| AES-256-GCM | NIST FIPS 197 | Dosya şifreleme |
| SHA-256 | NIST FIPS 180-4 | Bütünlük özeti |
| ECDSA P-256 | NIST FIPS 186-4 | Kimlik doğrulama, transaction imzalama |
| TLS 1.3 | RFC 8446 | Peer-to-peer iletişim |
| Groth16 | Groth (2016) | Sıfır bilgi ispatı |

---

## 14. Sınırlılıklar ve Gelecek Çalışmalar

### 14.1 Mevcut Sınırlılıklar

**SoftHSM Kullanımı**  
Üretim ortamı FIPS 140-3 Level 3 sertifikalı fiziksel HSM donanımı gerektirir. SoftHSM yalnızca PoC amaçlıdır.

**ZKP Stub Modu**  
Groth16 circuit tanımlanmış olmakla birlikte doğrulama gerçek proof değerleriyle henüz test edilmemiştir. Mevcut implementasyon `DEMO_BYPASS` modu kullanmaktadır.

**Tek Backend Instance**  
Tüm organizasyonlar aynı Node.js backend'i kullanmaktadır. Gerçek ortamda her organizasyonun bağımsız backend instance'ı olmalıdır.

**DEK Store**  
Data Encryption Key'ler backend sunucusunun local filesystem'inde JSON formatında saklanmaktadır. Üretimde blockchain PDC veya fiziksel HSM'de saklanmalıdır.

### 14.2 Gelecek Çalışmalar

1. **Gerçek ZKP entegrasyonu:** Çalışan Groth16 circuit'ının production'a taşınması
2. **Fiziksel HSM:** Thales Luna veya AWS CloudHSM entegrasyonu
3. **Çok imzalı onay workflow:** Hassas belgelerin birden fazla yetkili imzasını gerektiren akış
4. **Attribute-Based Encryption (ABE):** Politika tabanlı şifreleme ile granüler erişim kontrolü
5. **Çapraz organizasyon PKI:** Gerçek organizasyon CA'larıyla entegrasyon
6. **GDPR uyumluluğu:** Cryptographic erasure — şifreli anahtar imhası ile "unutulma hakkı"
7. **Mobil istemci:** NATO standardı akıllı kart entegrasyonu
8. **Performans optimizasyonu:** CouchDB state database ve zengin sorgu desteği

---

## Dizin Yapısı

```
bbg677/
├── chaincode/fileregistry/
│   ├── chaincode/
│   │   ├── fileregistry.go    # Ana chaincode fonksiyonları
│   │   ├── models.go          # Veri yapıları ve sabitler
│   │   ├── identity.go        # X.509 sertifika okuma
│   │   ├── audit.go           # Denetim izi mekanizması
│   │   ├── pdc.go             # Özel veri koleksiyonu işlemleri
│   │   ├── validation.go      # Girdi doğrulama
│   │   └── zkp.go             # Sıfır bilgi ispatı
│   ├── go.mod
│   └── main.go
├── backend/src/
│   ├── app.js                 # Express uygulama kurulumu
│   ├── server.js              # HTTP sunucu
│   ├── controllers/           # İstek işleyiciler
│   └── services/
│       ├── fabric.service.js  # Hyperledger Fabric iletişimi
│       ├── ipfs.service.js    # IPFS dosya yönetimi
│       ├── hsm.service.js     # SoftHSM anahtar yönetimi
│       ├── crypto.service.js  # AES-256-GCM şifreleme
│       ├── zkp.service.js     # ZKP üretimi
│       └── keystore.service.js # Lokal DEK deposu
├── frontend/src/
│   ├── components/            # React bileşenleri
│   ├── api/client.ts          # Backend API istemcisi
│   ├── store/auth.store.tsx   # Kimlik doğrulama durumu
│   └── types/index.ts         # TypeScript tip tanımları
├── network/
│   ├── configtx.yaml          # Kanal ve organizasyon yapılandırması
│   └── docker-compose-test-net.yaml
└── organizations/             # Sertifika ve MSP dizinleri
```

---

## Referanslar

- Hyperledger Fabric Documentation v2.5 — https://hyperledger-fabric.readthedocs.io/
- STANAG 4774 — Metadata Binding for NATO Information, NATO Standardization Office, 2017
- STANAG 4778 — Metadata Binding Mechanism, NATO Standardization Office, 2018
- Groth, J. (2016). "On the Size of Pairing-based Non-interactive Arguments." EUROCRYPT 2016
- NIST FIPS 197 — Advanced Encryption Standard (AES), 2001
- NIST FIPS 180-4 — Secure Hash Standard (SHS), 2015
- NIST FIPS 186-4 — Digital Signature Standard (DSS), 2013
- Benet, J. (2014). "IPFS — Content Addressed, Versioned, P2P File System." arXiv:1407.3561

---

*Bu proje Hacettepe Üniversitesi Bilgisayar Mühendisliği Yüksek Lisans programı kapsamında akademik amaçlarla geliştirilmiştir.*
