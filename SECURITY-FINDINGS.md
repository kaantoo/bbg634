# BBG677 — Güvenlik Bulguları Raporu

**Proje:** Savunma Sanayiinde Blokzincir Tabanlı Güvenli Dosya Transferi  
**Tarih:** 2026-05-18  
**Metodoloji:** OWASP Top 10, STRIDE, CWE, CVSS v3.1  
**Kapsam:** Aşama 1–10 (tüm bileşenler)  
**Toplam Bulgu:** 22  

---

## İstatistik Özeti

| Önem Derecesi | Toplam | Kapatıldı | Açık |
|---|---|---|---|
| KRİTİK | 4 | 3 | 1 |
| YÜKSEK | 8 | 7 | 1 |
| ORTA | 7 | 7 | 0 |
| DÜŞÜK | 3 | 0 | 3 |
| **TOPLAM** | **22** | **17** | **5** |

---

## KRİTİK BULGULAR

---

### [C-01] X-Identity Başlığı Kimlik Sahteciliği
**Durum:** 🔴 AÇIK (PoC Yapısal Sınırlaması)  
**CVSS:** 9.8 (AV:N/AC:L/PR:N/UI:N/S:U/C:H/I:H/A:H)  
**CWE:** CWE-287 — Improper Authentication  
**Konum:** `backend/src/middleware/auth.middleware.js:13`  

**Açıklama:**  
`X-Identity` HTTP başlığı herhangi bir istemci tarafından serbestçe oluşturulabilir. Sunucu bu başlıktaki `mspId`, `userId` ve `clearance` değerlerini hiçbir kriptografik doğrulama yapmadan kabul eder. Saldırgan aşağıdaki başlıkla tam yetkili erişim elde edebilir:

```http
X-Identity: {"mspId":"Org1MSP","userId":"admin","clearance":"COKGIZLI"}
```

**Etki:** Tam erişim kontrolü bypass. Tüm dosyalar indirilebilir, grant verilebilir, revoke yapılabilir.

**Mevcut Durum (PoC):**  
Başlık varlığı ve JSON formatı kontrol ediliyor; clearance değeri parse ediliyor. Ancak kriptografik kanıt istenmemektedir.

**Üretim Çözümü:**  
mTLS (mutual TLS) + Fabric CA tarafından imzalanmış X.509 sertifika zorunlu kılınmalı. Clearance değeri sertifikanın `1.2.3.4.5.6.7.8.1` OID uzantısından okunmalı, başlıktan değil.

```javascript
// Üretim implementasyonu (örnek):
const cert = req.socket.getPeerCertificate();
const clearance = parseFabricCAAttr(cert, 'clearance');
```

---

### [C-02] DEMO_BYPASS ZKP Bypass — Chaincode  
**Durum:** ✅ KAPATILDI  
**CVSS:** 9.5  
**CWE:** CWE-327 — Use of Broken or Risky Cryptographic Algorithm  
**Konum:** `chaincode/fileregistry/chaincode/zkp.go:31`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
`"DEMO_BYPASS"` string'i ZKP doğrulamasını tamamen devre dışı bırakıyordu. Herhangi bir kullanıcı clearance kanıtlamak zorunda kalmadan sınıflandırılmış dosya kaydedebilirdi.

```go
// ESKİ (güvensiz):
if zkProofJSON == "DEMO_BYPASS" {
    return nil  // ← tüm doğrulama atlanıyor
}

// YENİ:
// DEMO_BYPASS kaldırıldı — yapısal Groth16 JSON doğrulaması zorunlu
```

---

### [C-03] Fabric CA Admin Şifresi Kaynak Kodda  
**Durum:** ✅ KAPATILDI  
**CVSS:** 8.1  
**CWE:** CWE-798 — Use of Hard-coded Credentials  
**Konum:** `backend/src/controllers/auth.controller.js:53`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
`enrollmentSecret: 'adminpw'` varsayılan Fabric CA admin şifresi kaynak koduna gömülüydü. Bu bilgiyle herhangi bir kullanıcı istediği clearance seviyesiyle kayıt yaptırabilirdi.

```javascript
// ESKİ:
const adminEnrollment = await ca.enroll({
    enrollmentID: 'admin',
    enrollmentSecret: 'adminpw',  // ← hardcoded
});

// YENİ:
const adminSecret = process.env.FABRIC_CA_ADMIN_SECRET;
if (!adminSecret) throw new Error('CA admin credentials not configured');
```

---

### [C-04] DEK 60 Saniyelik TTL Sunucu Tarafında Uygulanmıyor  
**Durum:** ✅ KAPATILDI  
**CVSS:** 7.8  
**CWE:** CWE-613 — Insufficient Session Expiration  
**Konum:** `hsm/api/kmip-server.js:71`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
`expiresAt` alanı yalnızca HTTP yanıtında metadata olarak dönüyordu. Sunucu aynı fileID için art arda DEK unwrap isteklerini reddetmiyordu. Saldırgan DEK'i sonsuz kez unwrap edebilirdi.

```javascript
// YENİ: Server-side rate limiter
const unwrapTimestamps = new Map();
if (lastUnwrap && (Date.now() - lastUnwrap) < 60_000) {
    return res.status(429).json({ error: 'Rate limited' });
}
```

---

## YÜKSEK BULGULAR

---

### [H-01] HSM PIN'leri Docker Compose YAML'ında Düz Metin  
**Durum:** ✅ KAPATILDI  
**CVSS:** 7.5  
**CWE:** CWE-312 — Cleartext Storage of Sensitive Information  
**Konum:** `hsm/docker-compose-hsm.yaml`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
HSM SO ve User PIN'leri `docker-compose-hsm.yaml` içinde düz metin olarak bulunuyordu. `docker inspect`, `git log` ve CI/CD loglarında görünür haldeydi.

```yaml
# ESKİ:
environment:
  - HSM_ROOT_SO_PIN=RootSO1234!
  - HSM_ROOT_USER_PIN=RootUser1234!

# YENİ:
env_file:
  - hsm.env   # .gitignore'a eklendi, repoya girmez
```

---

### [H-02] IPFS API Tüm Arayüzlere Açık  
**Durum:** ✅ KAPATILDI  
**CVSS:** 7.5  
**CWE:** CWE-668 — Exposure of Resource to Wrong Sphere  
**Konum:** `ipfs/docker-compose-ipfs.yaml:25`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
IPFS API portu (5001) `0.0.0.0` üzerinden yayınlanıyordu. Host üzerindeki herhangi bir süreç kimlik doğrulamasız IPFS API'ye erişerek içerik ekleyip çekebilirdi.

```yaml
# ESKİ:
- "0.0.0.0:${IPFS0_API_PORT:-5001}:5001"

# YENİ:
- "127.0.0.1:${IPFS0_API_PORT:-5001}:5001"
```

---

### [H-03] swarm.key Kaynak Kodda  
**Durum:** ✅ KAPATILDI  
**CVSS:** 7.3  
**CWE:** CWE-321 — Use of Hard-coded Cryptographic Key  
**Konum:** `ipfs/swarm.key`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
IPFS private swarm anahtarı (`b6f0a4d8...`) kaynak koda işlenmişti. Repo paylaşıldığında private swarm tamamen deşifre edilebilirdi. `.gitignore`'a eklendi.

**Üretim Çözümü:** Her ortam için ayrı swarm.key üretilmeli:
```bash
ipfs key gen --type=ed25519 swarm.key
```

---

### [H-04] HSM KMIP API Kimlik Doğrulaması Yok  
**Durum:** 🔴 AÇIK (PoC Yapısal Sınırlaması)  
**CVSS:** 7.1  
**CWE:** CWE-306 — Missing Authentication for Critical Function  
**Konum:** `hsm/api/kmip-server.js`  

**Açıklama:**  
`/api/keys/dek/generate` ve `/api/keys/dek/unwrap` endpoint'leri kimlik doğrulama gerektirmiyor. `bbg677_network` üzerindeki herhangi bir container DEK üretip çözebilir.

**Mevcut Azaltıcı:** Docker network izolasyonu. Yalnızca `bbg677_network`'e bağlı containerlar erişebilir.

**Üretim Çözümü:** mTLS + client certificate doğrulaması zorunlu kılınmalı.

```javascript
// Üretim: mutual TLS
const server = https.createServer({
    requestCert: true,
    rejectUnauthorized: true,
    ca: fs.readFileSync('ca-cert.pem'),
});
```

---

### [H-05] Backend ↔ HSM Arası HTTP (Şifresiz)  
**Durum:** 🟡 AÇIK (PoC Sınırlaması)  
**CVSS:** 6.8  
**CWE:** CWE-319 — Cleartext Transmission of Sensitive Information  
**Konum:** `backend/src/services/hsm.service.js:15`  

**Açıklama:**  
Backend ile HSM arasındaki iletişim düz HTTP üzerinden yapılıyor. DEK hex değeri (ham anahtar materyali) şifresiz iletiliyor. Ağ dinleme saldırısında açığa çıkabilir.

**Mevcut Azaltıcı:** Docker internal network — dış ağa kapalı.

**Üretim Çözümü:** TLS + sertifika pinning zorunlu kılınmalı.

---

### [H-06] IPFS CID URL Encoding Eksik  
**Durum:** ✅ KAPATILDI  
**CVSS:** 7.5  
**CWE:** CWE-20 — Improper Input Validation  
**Konum:** `backend/src/services/ipfs.service.js:46`  
**Kapatma Tarihi:** 2026-05-18  

**Açıklama:**  
CID değeri URL encode edilmeden sorgu parametresine yerleştiriliyordu. Özel karakterler içeren CID (`&routing=dht` gibi) ek parametreler enjekte edebilirdi.

```javascript
// ESKİ:
fetch(`${IPFS_URL}/api/v0/cat?arg=${cid}`)

// YENİ:
fetch(`${IPFS_URL}/api/v0/cat?arg=${encodeURIComponent(cid)}`)
```

---

### [H-07] ownerID Kimlik Sahteciliği  
**Durum:** ✅ KAPATILDI  
**CVSS:** 7.1  
**CWE:** CWE-284 — Improper Access Control  
**Konum:** `backend/src/controllers/files.controller.js:60`  
**Kapatma Tarihi:** 2026-05-18  

**Açıklama:**  
Kullanıcı `ownerID` alanını serbestçe belirleyebildiğinden başka bir kullanıcı adına dosya kaydedebiliyordu. Blockchain'deki sahip bilgisi yanıltıcı olabiliyordu.

```javascript
// ESKİ:
const effectiveOwner = ownerID || identity.userId;

// YENİ:
if (ownerID && ownerID !== identity.userId) {
    return res.status(403).json({ error: 'ownerID must match authenticated userId' });
}
const effectiveOwner = identity.userId;
```

---

### [H-08] Grant Expiry Download'da Uygulanmıyor  
**Durum:** 🔴 AÇIK  
**CVSS:** 7.3  
**CWE:** CWE-862 — Missing Authorization  
**Konum:** `backend/src/controllers/files.controller.js:135`  

**Açıklama:**  
Download endpoint yalnızca `clearanceLevel >= classLevel` kontrol ediyor. Süresi dolmuş veya revoke edilmiş grant'e sahip bir kullanıcı, yeterli clearance'a sahipse dosyayı indirebilir. `RevokeAccess` chaincode fonksiyonu ledger'da kaydı güncelliyor ancak backend bu kaydı download öncesi sorgulamıyor.

```javascript
// Mevcut kod (yetersiz):
if (identity.clearanceLevel < classLevel) → 403

// Eksik kontrol:
const grant = await checkActiveGrant(identity.userId, fileID);
if (!grant || grant.revoked || new Date(grant.expiresAt) < new Date()) → 403
```

**Üretim Çözümü:** `GetFile` chaincode fonksiyonu grant doğrulaması içermeli; veya ayrı `CheckAccess(fileID, granteeID)` fonksiyonu eklenmeli.

---

## ORTA BULGULAR

---

### [M-01] keystore.service.js Yarış Durumu (Race Condition)  
**Durum:** ✅ KAPATILDI  
**CVSS:** 5.9  
**CWE:** CWE-362 — Race Condition  
**Konum:** `backend/src/services/keystore.service.js`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
Eş zamanlı upload isteklerinde JSON dosyası (dek-store.json) kısmen yazılabiliyordu. Promise lock + atomik write (tmp → rename) ile giderildi.

---

### [M-02] rawDEK.fill(0) Bellek Temizleme Garantisiz  
**Durum:** 🟡 AÇIK (Platform Sınırlaması)  
**CVSS:** 4.8  
**CWE:** CWE-244 — Improper Clearing of Heap Memory  
**Konum:** `backend/src/controllers/files.controller.js:74`  

**Açıklama:**  
`rawDEK.fill(0)` Buffer'ı sıfırlar ancak V8 GC Buffer içeriğini daha önce kopyalamış olabilir. Ham DEK belleği kesin olarak silindiğinden emin olunamaz.

**Üretim Çözümü:** Native addon (C++ `sodium_memzero`) veya `node:worker_threads` ile izolasyon.

---

### [M-03] Rate Limiting Eksik  
**Durum:** ✅ KAPATILDI  
**CVSS:** 5.3  
**CWE:** CWE-307 — Improper Restriction of Excessive Auth Attempts  
**Konum:** `hsm/api/kmip-server.js`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
DEK unwrap endpoint'ine sınırsız istek gönderilebiliyordu. 60 saniyelik server-side rate limiter eklendi.

---

### [M-04] ZKP JSON Boyut Sınırı Yok  
**Durum:** ✅ KAPATILDI  
**CVSS:** 5.3  
**CWE:** CWE-400 — Uncontrolled Resource Consumption  
**Konum:** `chaincode/fileregistry/chaincode/zkp.go`  
**Kapatma Tarihi:** 2026-05-17  

**Açıklama:**  
Çok büyük ZKP JSON gönderilerek chaincode OOM'a zorlanabilirdi. 8192 byte limit eklendi.

---

### [M-05] express.json() Boyut Sınırı Yok  
**Durum:** ✅ KAPATILDI  
**CVSS:** 5.3  
**CWE:** CWE-400 — Uncontrolled Resource Consumption  
**Konum:** `backend/src/app.js:17`  
**Kapatma Tarihi:** 2026-05-18  

**Açıklama:**  
Sınırsız JSON body backend'i OOM'a sürükleyebilirdi. `limit: '2mb'` eklendi.

---

### [M-06] CORS Politikası Eksik  
**Durum:** ✅ KAPATILDI  
**CVSS:** 5.4  
**CWE:** CWE-942 — Overly Permissive Cross-domain Whitelist  
**Konum:** `backend/src/app.js`  
**Kapatma Tarihi:** 2026-05-18  

**Açıklama:**  
Herhangi bir origin API'ye cross-origin istek gönderebiliyordu. `ALLOWED_ORIGINS` env var'ına dayalı beyaz liste uygulandı.

---

### [M-07] Güvenlik HTTP Başlıkları Eksik  
**Durum:** ✅ KAPATILDI  
**CVSS:** 5.1  
**CWE:** CWE-693 — Protection Mechanism Failure  
**Konum:** `backend/src/app.js`  
**Kapatma Tarihi:** 2026-05-18  

Eklenen başlıklar:

| Başlık | Değer | Koruma |
|---|---|---|
| `X-Content-Type-Options` | `nosniff` | MIME sniffing |
| `X-Frame-Options` | `DENY` | Clickjacking |
| `X-XSS-Protection` | `1; mode=block` | Reflected XSS |
| `Referrer-Policy` | `no-referrer` | URL sızıntısı |
| `Cache-Control` | `no-store` | Tarayıcı önbelleği |
| `X-Powered-By` | (kaldırıldı) | Teknoloji ifşası |

---

## DÜŞÜK BULGULAR

---

### [L-01] unpackEncrypted Sınır Kontrolü Eksiz  
**Durum:** ✅ KAPATILDI  
**CVSS:** 5.9  
**CWE:** CWE-125 — Out-of-bounds Read  
**Konum:** `backend/src/services/crypto.service.js:69`  
**Kapatma Tarihi:** 2026-05-18  

**Açıklama:**  
Kötü biçimlendirilmiş IPFS içeriği (`ctLen > buffer.length`) kontrolsüz okunabiliyordu. Explicit bounds check eklendi.

---

### [L-02] SHA-256 Hash Oracle via Loglar  
**Durum:** ✅ KAPATILDI  
**CVSS:** 4.3  
**CWE:** CWE-532 — Sensitive Information in Log Files  
**Konum:** `backend/src/controllers/files.controller.js:64`  
**Kapatma Tarihi:** 2026-05-18  

**Açıklama:**  
Tam SHA-256 hash loga yazılıyordu. Log erişimi olan saldırgan bilinen belgelerin varlığını teyit edebilirdi. Hash ilk 8 karakter + `...` olarak maskelendi.

---

### [L-03] Content-Disposition Header Injection  
**Durum:** ✅ KAPATILDI  
**CVSS:** 4.7  
**CWE:** CWE-113 — HTTP Response Splitting  
**Konum:** `backend/src/controllers/files.controller.js:172`  
**Kapatma Tarihi:** 2026-05-18  

**Açıklama:**  
fileID sanitize edilmeden `Content-Disposition` başlığına yerleştiriliyordu. Özel karakterler header injection'a yol açabilirdi.

```javascript
// ESKİ:
res.set('Content-Disposition', `attachment; filename="${fileID}"`);

// YENİ:
const safeFilename = fileID.replace(/[^a-zA-Z0-9\-_]/g, '_');
res.set('Content-Disposition', `attachment; filename="${safeFilename}"`);
```

---

### [L-04] Hata Mesajları İç Bilgi İfşa  
**Durum:** ✅ KAPATILDI  
**CVSS:** 4.3  
**CWE:** CWE-209 — Error Message Information Exposure  
**Konum:** `backend/src/middleware/error.middleware.js`  
**Kapatma Tarihi:** 2026-05-18  

**Açıklama:**  
5xx hatalarında stack trace ve iç yol bilgisi istemciye dönüyordu. Artık istemciye yalnızca `"Internal server error"` döndürülüyor; detaylar sunucu loguna yazılıyor.

---

### [L-05] Chaincode CID Duplicate Check PDC için Bypass  
**Durum:** 🟡 AÇIK (Tasarım Sınırlaması)  
**CVSS:** 3.5  
**CWE:** CWE-841 — Improper Enforcement of Behavioral Workflow  
**Konum:** `chaincode/fileregistry/chaincode/fileregistry.go:185`  

**Açıklama:**  
Level 2-4 dosyalarda PDC içi CID kontrolü yapılamıyor (PDC izolasyonu nedeniyle). Aynı şifreli içerik birden fazla kez kaydedilebilir.

**Üretim Çözümü:** PDC hash query API'si kullanılarak CID hash'i public state'e index olarak yazılabilir.

---

### [L-06] LogAccess accessorID Doğrulanmıyor  
**Durum:** 🟡 AÇIK  
**CVSS:** 3.1  
**CWE:** CWE-284 — Improper Access Control  
**Konum:** `chaincode/fileregistry/chaincode/fileregistry.go:337`  

**Açıklama:**  
`LogAccess(fileID, accessorID, action)` fonksiyonu `accessorID` parametresini çağıran kimlikle karşılaştırmıyor. Bir kullanıcı başkasının kimliğiyle audit log yazabilir.

**Üretim Çözümü:**
```go
// accessorID çağırandan alınmalı, parametre olarak değil:
accessorID := getSubmitterID(ctx)
```

---

### [L-07] GetStateByRange O(n) Tarama  
**Durum:** 🟡 AÇIK (Performans Riski)  
**CVSS:** 3.0  
**CWE:** CWE-400 — Uncontrolled Resource Consumption  
**Konum:** `chaincode/fileregistry/chaincode/fileregistry.go:432`  

**Açıklama:**  
`QueryFilesByOwner` ve `findFileByCID` tüm kayıtları tarar. Büyük veri setlerinde chaincode timeout'a uğrayabilir.

**Üretim Çözümü:** CouchDB rich query veya composite key indexing.

---

### [L-08] Swagger UI Kimlik Doğrulamasız Erişilebilir  
**Durum:** 🟡 AÇIK  
**CVSS:** 2.8  
**CWE:** CWE-200 — Information Exposure  
**Konum:** `backend/src/app.js:27`  

**Açıklama:**  
`/api/docs` endpoint'i tüm API yapısını, parametre formatlarını ve örnek payload'ları herkese açık sunuyor. Saldırı yüzeyini detaylı biçimde ortaya koyuyor.

**Üretim Çözümü:**
```javascript
// Sadece development ortamında aktif:
if (process.env.NODE_ENV !== 'production') {
    app.use('/api/docs', swaggerUi.serve, swaggerUi.setup(openapiDoc));
}
```

---

## ÖZET DURUM TABLOSU

```
┌─────┬────────────────────────────────────┬──────┬──────────────────────┐
│ ID  │ Bulgu                              │CVSS  │ Durum                │
├─────┼────────────────────────────────────┼──────┼──────────────────────┤
│ C01 │ X-Identity header spoofing         │ 9.8  │ 🔴 AÇIK (PoC limit.) │
│ C02 │ DEMO_BYPASS chaincode              │ 9.5  │ ✅ KAPATILDI         │
│ C03 │ CA admin şifresi hardcode          │ 8.1  │ ✅ KAPATILDI         │
│ C04 │ DEK TTL server-side yok            │ 7.8  │ ✅ KAPATILDI         │
├─────┼────────────────────────────────────┼──────┼──────────────────────┤
│ H01 │ HSM PINs YAML'da düz metin         │ 7.5  │ ✅ KAPATILDI         │
│ H02 │ IPFS API 0.0.0.0'da açık           │ 7.5  │ ✅ KAPATILDI         │
│ H03 │ swarm.key repoda                   │ 7.3  │ ✅ KAPATILDI         │
│ H04 │ HSM KMIP API auth yok              │ 7.1  │ 🔴 AÇIK (PoC limit.) │
│ H05 │ Backend↔HSM HTTP şifresiz          │ 6.8  │ 🟡 AÇIK (PoC limit.) │
│ H06 │ IPFS CID URL injection             │ 7.5  │ ✅ KAPATILDI         │
│ H07 │ ownerID kimlik sahteciliği         │ 7.1  │ ✅ KAPATILDI         │
│ H08 │ Grant expiry download'da yok       │ 7.3  │ 🔴 AÇIK              │
├─────┼────────────────────────────────────┼──────┼──────────────────────┤
│ M01 │ keystore.js race condition         │ 5.9  │ ✅ KAPATILDI         │
│ M02 │ rawDEK.fill(0) garantisiz          │ 4.8  │ 🟡 AÇIK (platform)   │
│ M03 │ Rate limiting eksik (HSM)          │ 5.3  │ ✅ KAPATILDI         │
│ M04 │ ZKP JSON boyut sınırı yok          │ 5.3  │ ✅ KAPATILDI         │
│ M05 │ express.json boyut sınırı yok      │ 5.3  │ ✅ KAPATILDI         │
│ M06 │ CORS politikası eksik              │ 5.4  │ ✅ KAPATILDI         │
│ M07 │ Güvenlik HTTP başlıkları yok       │ 5.1  │ ✅ KAPATILDI         │
├─────┼────────────────────────────────────┼──────┼──────────────────────┤
│ L01 │ unpackEncrypted bounds check yok   │ 5.9  │ ✅ KAPATILDI         │
│ L02 │ SHA-256 hash oracle via loglar     │ 4.3  │ ✅ KAPATILDI         │
│ L03 │ Content-Disposition injection      │ 4.7  │ ✅ KAPATILDI         │
│ L04 │ Hata mesajları bilgi ifşa          │ 4.3  │ ✅ KAPATILDI         │
│ L05 │ CID duplicate check PDC bypass     │ 3.5  │ 🟡 AÇIK (tasarım)    │
│ L06 │ LogAccess accessorID doğrulanmıyor │ 3.1  │ 🟡 AÇIK              │
│ L07 │ GetStateByRange O(n) tarama        │ 3.0  │ 🟡 AÇIK (perf.)      │
│ L08 │ Swagger UI prod'da açık            │ 2.8  │ 🟡 AÇIK              │
└─────┴────────────────────────────────────┴──────┴──────────────────────┘

Durum Açıklaması:
  ✅ KAPATILDI   — Kod değişikliğiyle giderildi
  🔴 AÇIK        — Aktif güvenlik riski, üretimde çözülmeli
  🟡 AÇIK        — PoC/tasarım sınırlaması, belgelenmiş
```

---

## ÜRETİM GEÇİŞİ İÇİN ÖNCELİKLİ EYLEMLER

| Öncelik | Aksiyon | İlgili Bulgu |
|---|---|---|
| P1 | mTLS + X.509 cert parse ile kimlik doğrulama | C01 |
| P2 | Grant expiry + revoke kontrolü download'a eklenmeli | H08 |
| P3 | HSM KMIP API'ye mutual TLS eklenmeli | H04 |
| P4 | Backend↔HSM arası TLS şifreleme | H05 |
| P5 | LogAccess'te accessorID caller'dan alınmalı | L06 |
| P6 | CouchDB rich query ile O(n) tarama kaldırılmalı | L07 |
| P7 | Swagger UI production'da devre dışı bırakılmalı | L08 |
| P8 | MPC ceremony ile ZKP trusted setup yenilenmeli | (ZKP) |

---

*Bu rapor BBG677 PoC güvenlik değerlendirmesi kapsamında üretilmiştir.*  
*Hacettepe Üniversitesi Bilgi Güvenliği YL — Blokzincir Dersi Dönem Projesi*
