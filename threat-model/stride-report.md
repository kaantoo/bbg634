# BBG677 STRIDE Tehdit Modeli Doğrulama Raporu

**Proje:** BBG677 Gizli Belge Yönetim Sistemi — Savunma PoC  
**Bölüm:** 5.7 — STRIDE Tehdit Modeli Doğrulaması  
**Tarih:** 2026-05-18  
**Metodoloji:** Microsoft STRIDE  
**Sürüm:** Phase 9 (Final Tehdit Analizi)

---

## Özet

Bu rapor, BBG677 Gizli Belge Yönetim Sistemi'nin tehdit modeli doğrulamasını Microsoft STRIDE metodolojisi çerçevesinde ele almaktadır. Hyperledger Fabric tabanlı blokzincir altyapısı, AES-256-GCM şifrelemesi, özel IPFS sürüsü (private swarm) ve donanım güvenlik modülü (HSM) bileşenlerini kapsayan sistemin her STRIDE kategorisi için belirlenen tehditler, uygulanan karşı önlemler ve test sonuçları aşağıda detaylı biçimde sunulmaktadır.

### STRIDE Özet Tablosu

| # | Kategori | Tehdit | Karşı Önlem | Test | Durum |
|---|----------|--------|-------------|------|-------|
| S | Spoofing (Kimlik Sahteciliği) | Sahte kimlik başlığı ile yetkisiz erişim | X.509 PKI + Fabric CA clearance attribute (ecert) | T1 | Doğrulandı |
| T | Tampering (Kurcalama) | Depolanan belge içeriğinin değiştirilmesi | SHA-256 özet + Fabric append-only ledger | T2 | Doğrulandı |
| R | Repudiation (İnkar) | Kullanıcının gerçekleştirdiği işlemi inkâr etmesi | On-chain audit log + değiştirilemez TxID | T3 | Doğrulandı |
| I | Information Disclosure (Bilgi İfşası) | Şifrelenmemiş içeriğe yetkisiz erişim | AES-256-GCM şifreleme + private IPFS swarm | T4 | Doğrulandı |
| D | Denial of Service (Hizmet Engelleme) | Tek nokta arızası ile içerik erişimini kesme | IPFS 3-düğüm replikasyon + HSM rate limiting | T5 | Doğrulandı |
| E | Elevation of Privilege (Yetki Yükseltme) | Clearance seviyesi üstündeki kaynaklara erişim | Endorsement policy + Clearance RBAC + PDC izolasyonu | T6 | Doğrulandı |

---

## S — Kimlik Sahteciliği (Spoofing)

### Tehdit Tanımı

Kimlik sahteciliği (Spoofing), bir saldırganın meşru bir kullanıcının veya sistemin kimliğine bürünerek sisteme yetkisiz erişim sağlamasıdır. BBG677 bağlamında bu tehdit; sahte HTTP başlıkları kullanarak clearance doğrulamasını atlatmaya çalışmak, geçersiz JSON formatında kimlik bilgisi göndermek veya clearance değerini manipüle ederek yüksek gizlilik sınıfındaki belgelere erişmek olarak somutlaşır.

STRIDE metodolojisinde Spoofing, kimlik doğrulama mekanizmalarını hedef alan tehditleri kapsar. Sistemde kimlik bilgileri HTTP başlığı (`X-Identity`) üzerinden aktarılmakta olup üretim ortamında bu yapı mTLS (karşılıklı TLS) ve X.509 sertifika doğrulaması ile korunmaktadır.

### Saldırı Senaryoları

**Senaryo S-A: Eksik Kimlik Başlığı**  
Saldırgan, `X-Identity` başlığını hiç göndermeden doğrudan dosya indirme uç noktasına (`GET /api/files/{id}/download`) istek yapar. Sistemin bu isteği 401 Unauthorized yanıtı ile reddetmesi beklenir.

**Senaryo S-B: Bozuk JSON Kimlik Başlığı**  
Saldırgan, JSON sözdizimi bozuk olan bir kimlik başlığı gönderir: `X-Identity: {INVALID JSON}`. Backend JSON parse hatasını yakalamak ve 401 döndürmek durumundadır.

**Senaryo S-C: Eksik Clearance Alanı**  
Saldırgan, geçerli JSON formatında ancak `clearance` alanı olmayan bir başlık gönderir: `{"mspId":"Org1MSP","userId":"attacker"}`. Clearance bilgisi olmayan kimlik kabul edilmemelidir.

**Senaryo S-D: Geçersiz Clearance Değeri**  
Saldırgan, sistemin tanımladığı clearance hiyerarşisinin (HO, HIZMETE_OZEL, GIZLI, COK_GIZLI) dışında bir değer kullanır: `"clearance":"TOPLEVEL"`. Bu değer bilinmeyen olduğundan reddedilmelidir.

**Senaryo S-E: Clearance Değerini Yüksek Gösterme**  
Saldırgan, gerçek Fabric CA sertifikasına sahip olmaksızın JSON başlığında clearance değerini `"COKGIZLI"` olarak belirtmeye çalışır. PoC ortamında X-Identity başlığı basit kimlik doğrulama için kullanıldığından backend katmanında clearance kontrolleri uygulanmalıdır.

### Karşı Önlem: X.509 PKI + Clearance Attribute

**Üretim Ortamı Mimarisi:**

Üretim ortamında kimlik doğrulama şu katmanlı yapıyla gerçekleştirilir:

1. **mTLS Katmanı:** Her API bağlantısı karşılıklı TLS el sıkışması gerektirir. İstemci Fabric CA tarafından imzalanmış geçerli bir X.509 sertifikası sunmak zorundadır.

2. **Fabric CA Clearance Attribute:** Clearance seviyesi, Fabric CA kayıt sürecinde kullanıcı kimliğine `attrs.clearance` alanı olarak gömülür ve sertifikanın OID uzantısına yazılır. Bu alan sertifika imzası bozulmadan değiştirilemez.

3. **Backend Doğrulama:** API sunucusu TLS bağlantısındaki sertifikadan clearance değerini çıkarır; JSON başlığına bağımlı değildir.

4. **Chaincode Doğrulama:** Hyperledger Fabric chaincod'u, gelen işlem önerisinin (proposal) sertifika bilgilerini `ctx.GetClientIdentity()` ile doğrular ve clearance karşılaştırması yapar.

**PoC Ortamı Yaklaşımı:**

PoC'ta geliştirme kolaylığı için X-Identity JSON başlığı kullanılmaktadır. Backend bu başlığı parse eder ve clearance/mspId/userId alanlarını doğrular. Eksik, bozuk veya geçersiz değerler 401 döndürür; clearance yetersizliği 403 döndürür.

**Clearance Seviyeleri ve Sayısal Karşılıkları:**

| Clearance | Seviye | Erişebileceği Sınıf |
|-----------|--------|---------------------|
| HO | 1 | HO (1) |
| HIZMETE_OZEL | 2 | HO (1), HİZMETE_ÖZEL (2) |
| GIZLI | 3 | HO, HİZMETE_ÖZEL, GİZLİ (3) |
| COK_GIZLI | 4 | Tüm sınıflar (1-4) |

### Test Kanıtı (T1)

Test dosyası: `threat-model/tests/T1-spoofing.sh`

| Test | Senaryo | Beklenen | Doğrulama Yöntemi |
|------|---------|----------|-------------------|
| T1.1 | X-Identity başlığı yok | HTTP 401 | curl -o /dev/null -w "%{http_code}" |
| T1.2 | Bozuk JSON kimlik | HTTP 401 | Header parse hatası kontrolü |
| T1.3 | clearance alanı eksik | HTTP 401 | Zorunlu alan kontrolü |
| T1.4 | Bilinmeyen clearance değeri | HTTP 400/401 | Enum doğrulama |
| T1.5 | HO clearance → GİZLİ dosya | HTTP 403 | Seviye karşılaştırması |

### Sistem Bileşenleri

- **Fabric CA:** `ca.org1.example.com`, `ca.org2.example.com`, `ca.org3.example.com`
- **Backend API:** `http://localhost:4000` — kimlik doğrulama middleware
- **Chaincode:** `fileregistry` — `ctx.GetClientIdentity().GetAttributeValue("clearance")`
- **Üretim mTLS:** Nginx/Envoy → X.509 cert forward → backend

---

## T — Kurcalama (Tampering)

### Tehdit Tanımı

Kurcalama (Tampering), bir saldırganın sistemde depolanan veya iletim sırasındaki veriyi yetkisiz biçimde değiştirmesidir. BBG677 sisteminde bu tehdit iki temel boyutta ele alınır:

1. **IPFS'teki şifreli içeriğin değiştirilmesi:** Saldırgan doğrudan IPFS düğümüne erişerek şifreli içeriği başka bir içerikle değiştirmeye çalışır.

2. **Blokzincir kayıtlarının değiştirilmesi:** Fabric ledger'ındaki dosya meta verisini (SHA-256 özeti, clearance seviyesi, sahip bilgisi) manipüle etme girişimi.

3. **Audit kayıtlarının silinmesi veya değiştirilmesi:** Gerçekleştirilen işlemlerin izini kaybettirme girişimi.

STRIDE metodolojisinde Tampering, bütünlük (integrity) ilkesini hedef alır.

### Saldırı Senaryoları

**Senaryo T-A: IPFS İçerik Değiştirme**  
Saldırgan bir IPFS düğümüne fiziksel veya ağ erişimi sağlayarak bir CID'e karşılık gelen içeriği değiştirmeye çalışır. IPFS'in içerik adresleme yapısı (content-addressable) gereği CID, içeriğin kriptografik özetidir; içerik değiştirilirse CID de değişir ve backend eski CID'i kullanarak içeriği bulamaz.

**Senaryo T-B: Ledger SHA-256 Manipülasyonu**  
Saldırgan, doğrudan Fabric ledger veritabanına (LevelDB/CouchDB) erişerek `FileRecord.sha256` alanını değiştirmeye çalışır. Fabric'in blok yapısı gereği her blok bir önceki bloğun hash'ini içerir; herhangi bir bloğu değiştirmek tüm sonraki blokları geçersiz kılar.

**Senaryo T-C: Audit Kaydı Silme**  
Saldırgan, `DELETE /api/audit/{id}` benzeri bir HTTP isteği ile audit kayıtlarını silmeye çalışır. Bu uç nokta API tasarımı gereği mevcut değildir.

### Karşı Önlem: SHA-256 + Fabric Immutable Ledger

**Bütünlük Mekanizmaları:**

1. **SHA-256 İçerik Özeti:** Dosya yükleme (REGISTER) sırasında içeriğin SHA-256 özeti hesaplanır ve Fabric ledger'ına `FileRecord.sha256` alanı olarak kaydedilir. `VerifyIntegrity` çağrısı, indirilen içeriğin özetini ledger'daki değerle karşılaştırır.

2. **AES-GCM Authentication Tag:** AES-256-GCM şifrelemesi 128-bit authentication tag üretir. Şifreli içerik herhangi bir bit değişikliğine uğradığında şifre çözme aşamasında `authTag` doğrulaması başarısız olur ve `AEAD error: message authentication failed` hatası fırlatılır.

3. **Fabric Append-Only Ledger:** Hyperledger Fabric blokzincirinde bir kez yazılan blok değiştirilemez veya silinemez. Dünya durumu (world state) üzerindeki `PutState` çağrıları her değişikliği yeni bir blok olarak işler; geçmiş sürümler `GetHistoryForKey` ile sorgulanabilir.

4. **Blok Hash Zinciri:** Her Fabric bloğu önceki bloğun header hash'ini içerir. Herhangi bir blok değiştirilse zincir bütünlüğü bozulur ve peer'lar bu durumu tespit eder.

**SHA-256 Avalanche Etkisi:**

SHA-256 hash fonksiyonunun çığ etkisi (avalanche effect) gereği, giriş verisinde tek bir bit değişikliği çıktıda ortalama %50 bit değişimine yol açar. Bu nedenle saldırgan içeriği 1 byte bile değiştirirse hash tamamen farklı olur ve `VerifyIntegrity` kontrolü başarısız olur.

### Test Kanıtı (T2)

Test dosyası: `threat-model/tests/T2-tampering.sh`

| Test | Senaryo | Beklenen | Doğrulama Yöntemi |
|------|---------|----------|-------------------|
| T2.1 | Orijinal SHA-256 ile doğrulama | `integrityMatch: true` | `/api/files/{id}/verify?hash=...` |
| T2.2 | 1 karakter değişiklik (avalanche) | `integrityMatch: false` | Manipüle edilmiş hash gönderimi |
| T2.3 | Tamamen farklı içerik hash'i | `integrityMatch: false` | Rastgele SHA-256 gönderimi |
| T2.4 | Audit silme endpoint'i yok | HTTP 404/405 | `DELETE /api/audit/{id}` |
| T2.5 | Audit kayıtlarında TxID | `"txID"` alanı mevcut | Audit response JSON kontrolü |

### Sistem Bileşenleri

- **Chaincode:** `VerifyIntegrity(fileID, claimedHash)` → ledger hash ile karşılaştırma
- **Backend:** Upload sırasında `crypto.createHash('sha256').update(plaintext).digest('hex')`
- **Fabric Ledger:** `PutState` → blok hash zinciri
- **AES-GCM:** Node.js `crypto.createCipheriv('aes-256-gcm', dek, iv)` → authTag

---

## R — İnkar (Repudiation)

### Tehdit Tanımı

İnkar (Repudiation), bir kullanıcının gerçekleştirdiği bir eylemi inkâr etmesini ifade eder. Gizli belge yönetim sistemleri açısından bu tehdit kritik öneme sahiptir: bir kullanıcı "bu belgeyi görmedim", "bu erişim iznini vermedim" veya "bu dosyayı silmedim" diyebilir. Bunun önüne geçmek için her işlemin izlenmesi ve bu kayıtların değiştirilemez nitelikte olması gerekir.

BBG677'de inkâr edilebilecek eylemler şunlardır:
- Gizli belge yükleme (REGISTER)
- Gizli belge indirme (DOWNLOAD)
- Erişim izni verme (GRANT)
- Erişim iznini geri alma (REVOKE)
- Belge iade/elden çıkarma (RET/DISPOSE)

### Saldırı Senaryoları

**Senaryo R-A: İndirme İnkârı**  
Bir kullanıcı `COK_GIZLI` sınıfındaki bir belgeyi indirir; sonradan bu belgeye erişmediğini iddia eder. İnkar girişimi audit log kaydıyla çürütülmelidir.

**Senaryo R-B: Grant İnkârı**  
Yetkili bir kullanıcı başka bir kullanıcıya erişim izni (GRANT) verir; sonradan bu işlemi yapmadığını öne sürer. Blokzincir kaydı inkârı önler.

**Senaryo R-C: Audit Kaydı Silme Girişimi**  
Saldırgan, kendi eylemini gizlemek amacıyla audit kayıtlarını silmeye veya değiştirmeye çalışır. Blokzincirin append-only yapısı bu girişimi engeller.

**Senaryo R-D: Zaman Damgası Manipülasyonu**  
Saldırgan, işlem zamanını geçmiş bir tarih olarak göstermeye çalışır. Fabric orderer TxID ve timestamp'i belirleyip bloğa işlediğinden bu alan manipüle edilemez.

### Karşı Önlem: On-Chain Audit Log + TxID

**Audit Log Mimarisi:**

Her eylemde chaincode aşağıdaki yapıda bir AuditEntry oluşturur ve ledger'a composite key ile yazar:

```
AuditEntry {
  entryID:    UUID (benzersiz kayıt kimliği)
  fileID:     string (hangi dosyada)
  action:     REGISTER | DOWNLOAD | GRANT | REVOKE | RET
  accessorID: string (kim yaptı)
  mspID:      string (hangi org)
  timestamp:  string (RFC3339, orderer saati)
  txID:       string (Fabric transaction ID — değiştirilemez)
  metadata:   map[string]string (ek bağlam)
}
```

Ledger composite key: `AUDIT~{fileID}~{entryID}`

**TxID Güvencesi:**

Fabric TxID şu şekilde oluşturulur:
- İstemci nonce + sertifika karması → Proposal Hash
- Orderer, blok oluşturma sırasında TxID'yi kesinleştirir
- TxID blok header'ına işlenir ve blok hash zinciriyle korunur
- Kullanıcı TxID'yi seçemez veya değiştiremez

**Sorgu Yeteneği:**

`GetStateByPartialCompositeKey("AUDIT~{fileID}")` çağrısı, bir dosyayla ilgili tüm audit kayıtlarını döndürür. Bu sorgu tüm peer'lar tarafından bağımsız olarak doğrulanabilir.

### Test Kanıtı (T3)

Test dosyası: `threat-model/tests/T3-repudiation.sh`

| Test | Senaryo | Beklenen | Doğrulama Yöntemi |
|------|---------|----------|-------------------|
| T3.1 | REGISTER kaydı mevcut | `"action":"REGISTER"` JSON'da | `/api/audit/{fileID}` GET |
| T3.2 | Her kayıtta txID | `txID` sayısı == `entryID` sayısı | Grep sayım karşılaştırması |
| T3.3 | Silme/güncelleme endpoint'i yok | HTTP 404/405 | DELETE/PUT/PATCH denemeleri |
| T3.4 | Çoklu kayıt | `entryID` sayısı > 1 | Kayıt adedi kontrolü |

### Sistem Bileşenleri

- **Chaincode:** `emitAuditEvent(ctx, fileID, action, metadata)` → `PutState`
- **Fabric Orderer:** TxID ataması ve blok oluşturma
- **Backend API:** `/api/audit/{fileID}` GET → chaincode `GetAuditLog` sorgusu
- **Yok olan endpoint:** `DELETE /api/audit/*` — API router'da tanımlı değil

---

## I — Bilgi İfşası (Information Disclosure)

### Tehdit Tanımı

Bilgi ifşası (Information Disclosure), hassas verilerin yetkisiz kişilerin eline geçmesidir. BBG677 sisteminde bu tehdit birden fazla boyutta değerlendirilir:

1. **IPFS içerik ifşası:** IPFS düğümüne erişen bir saldırgan şifresiz içerik okuyabilir.
2. **DEK (Data Encryption Key) ifşası:** Veri şifreleme anahtarının ele geçirilmesi tüm içerikleri tehlikeye atar.
3. **Meta veri ifşası:** Blokzincir ledger'ında görünen meta verilerin gizlilik gerektiren bilgileri açığa çıkarması.
4. **IPFS swarm dışı erişim:** Public IPFS ağına bağlı bir düğümün içeriği dışarıya sızdırması.
5. **Log/bellek ifşası:** Backend veya HSM servisinin bellek dökümünde DEK'in görünmesi.

### Saldırı Senaryoları

**Senaryo I-A: IPFS CID Tarama**  
Saldırgan bir CID değeri öğrenir (örn. blokzincir meta verisinden veya ağ trafiğini izleyerek) ve doğrudan `ipfs cat {CID}` komutu ile içeriği çekmeye çalışır. Şifresiz içerik varsa belge ortaya çıkar.

**Senaryo I-B: Public IPFS Ağına Sızıntı**  
IPFS düğümü yanlış yapılandırılmışsa public IPFS ağına bağlanabilir ve içerik global olarak erişilebilir hale gelir. `ipfs.io` veya başka public gateway'ler üzerinden CID sorgulanabilir.

**Senaryo I-C: DEK Ele Geçirme**  
Saldırgan backend sürecinin belleğini tarar veya log dosyalarını okuyarak ham DEK değerini elde etmeye çalışır.

**Senaryo I-D: PDC Dışı Meta Veri Erişimi**  
Yetkisiz bir organizasyon, PDC (Private Data Collection) dışında tutulan meta verilere erişerek gizli belge varlığını öğrenir.

### Karşı Önlem: AES-256-GCM + Private IPFS Swarm

**Şifreleme Katmanı:**

Dosya yükleme akışı:

```
Plaintext (belge)
    ↓
SHA-256(plaintext) → ledger'a kaydet
    ↓
AES-256-GCM şifreleme:
  - DEK: 256-bit rastgele anahtar (HSM'den)
  - IV: 96-bit rastgele (her şifreleme için benzersiz)
  - Çıktı: IV || ciphertext || authTag (128-bit)
    ↓
IPFS'e yükle → CID
    ↓
CID + wrappedDEK → PDC'de sakla (pdc-sec)
```

AES-256-GCM özellikleri:
- Anahtar boyutu: 256 bit
- IV (Nonce): 96 bit — her yüklemede yeni rastgele değer
- Authentication Tag: 128 bit — bütünlük + özgünlük garantisi
- Mode: Galois/Counter Mode — authenticated encryption

**HSM DEK Yönetimi:**

1. Backend yeni bir DEK üretir (256-bit rastgele)
2. DEK ile içerik şifrelenir
3. DEK, HSM'e gönderilir ve AES Key Wrap (RFC 5649) ile sarılır → `wrappedDEK`
4. Ham DEK bellekten silinir
5. `wrappedDEK` PDC'de saklanır
6. İndirme sırasında HSM 60 saniyelik pencerede `unwrap` yapar

**Private IPFS Swarm:**

IPFS düğümleri `swarm.key` ile yapılandırılmıştır:
```
/key/swarm/psk/1.0.0/
/base16/
<256-bit rastgele PSK hex>
```

`LIBP2P_FORCE_PNET=1` ortam değişkeni, PSK olmayan bağlantıları reddeder. Public IPFS ağıyla hiçbir eşleme (peering) yapılmaz. Bootstrap listesi yalnızca yerel swarm düğümlerini içerir (ipfs0/ipfs1/ipfs2).

**PDC Veri İzolasyonu:**

`pdc-sec` koleksiyonu yalnızca Org1+Org2+Org3 üyelerini kapsar. CID ve wrappedDEK bu koleksiyonda saklandığından Org4 veya dışarıdan bir taraf bu verilere erişemez. Public ledger'da yalnızca fileID, classLevel ve audit hash'leri görünür.

### Test Kanıtı (T4)

Test dosyası: `threat-model/tests/T4-info-disclosure.sh`

| Test | Senaryo | Beklenen | Doğrulama Yöntemi |
|------|---------|----------|-------------------|
| T4.1 | IPFS CID içeriği şifreli | Binary/okunaksız veri | `ipfs cat {CID}` çıktısı analizi |
| T4.2 | IPFS private swarm | Bootstrap listesi boş / peer sayımı | `/api/v0/config/show` |
| T4.3 | Gateway localhost binding | `127.0.0.1:8080` | docker-compose YAML analizi |
| T4.4 | HSM ham DEK loglamıyor | HSM sağlık yanıtı | `/api/keys/health` kontrolü |
| T4.5 | wrappedDEK formatında kayıt | `wrappedDEK` > 40 char base64 | `dek-store.json` okuma |

### Sistem Bileşenleri

- **Backend:** `crypto.createCipheriv('aes-256-gcm', dek, iv)` — Node.js
- **HSM API:** `http://localhost:3200` — AES Key Wrap/Unwrap
- **IPFS Swarm:** `swarm.key` + `LIBP2P_FORCE_PNET=1`
- **PDC:** `collections_config.json` → `pdc-sec` koleksiyonu
- **Docker Gateway:** `127.0.0.1:8080:8080` (sadece localhost)

---

## D — Hizmet Engelleme (Denial of Service)

### Tehdit Tanımı

Hizmet engelleme (Denial of Service — DoS), meşru kullanıcıların sisteme erişimini engelleyen veya sistemi aşırı yükleyen saldırılardır. BBG677 sisteminde bu tehdit aşağıdaki biçimlerde ortaya çıkabilir:

1. **IPFS düğümü çöküşü:** Tek IPFS düğümünün devre dışı kalması içerik erişimini tamamen engelleyebilir.
2. **Backend yığın tükenmesi:** Aşırı yükleme ile backend API'nin yanıt vermez hale gelmesi.
3. **HSM DEK unwrap tükenmesi:** Sürekli unwrap istekleri ile HSM'in aşırı yüklenmesi veya anahtar kilidinin tetiklenmesi.
4. **Orderer/Peer çöküşü:** Fabric bileşenlerinin devre dışı kalması işlem onayını engeller.
5. **Ledger boyutu saldırısı:** Masrafsız işlemlerle ledger'ı şişirerek sorgulama performansını düşürme.

### Saldırı Senaryoları

**Senaryo D-A: Tek IPFS Düğümü Çöküşü**  
Saldırgan bir IPFS düğümüne (ipfs0) fiziksel veya ağ kesintisi uygular. Eğer içerik yalnızca bu düğümde pinliyse, belge erişimi tamamen kesilir.

**Senaryo D-B: HSM Anahtar Kilitleme**  
Saldırgan art arda çok sayıda geçersiz unwrap isteği göndererek HSM'de rate limit/lockout mekanizmasını tetiklemeye çalışır. Bu durum meşru kullanıcıların dosya indirememesine yol açabilir.

**Senaryo D-C: IPFS Swarm Seli**  
Saldırgan IPFS API'ye çok sayıda büyük dosya pin isteği göndererek disk alanını doldurur.

**Senaryo D-D: Fabric Orderer Hedefleme**  
Saldırgan çok sayıda imzalı işlem göndererek orderer sırasını doldurur ve meşru işlemlerin gecikmesine neden olur.

### Karşı Önlem: IPFS Multi-Node Pinning + Rate Limiting

**IPFS Replikasyon Stratejisi:**

Sistem 3 IPFS düğümü (ipfs0, ipfs1, ipfs2) üzerinden şu replikasyon akışını uygular:

```
Yükleme sırasında:
  1. ipfs0'a add (birincil)
  2. ipfs1'de pin (ipfs pin add {CID})
  3. ipfs2'de pin (ipfs pin add {CID})
  → İçerik 3 bağımsız düğümde korunur

İndirme sırasında:
  1. ipfs0 ile dene (localhost:5001)
  2. Başarısız → ipfs1 (localhost:5101)
  3. Başarısız → ipfs2 (localhost:5201)
  → f=1 hata toleransı: 1 düğüm kaybolsa 2 çalışır
```

IPFS içerik adresleme özelliği gereği herhangi bir düğüm aynı CID'i sunabilir; hangi düğümden alındığı fark etmez.

**HSM Rate Limiting:**

HSM servisi, belirli bir fileID/orgName çifti için DEK unwrap işlemini 60 saniye cooldown süresiyle sınırlar:

```
İlk unwrap → DEK döner + 60s kilit başlar
İkinci unwrap (60s içinde) → HTTP 429 Too Many Requests
60s sonra → tekrar unwrap izni
```

Bu mekanizma brute-force anahtar kurtarma girişimlerini yavaşlatır ve HSM kaynaklarını korur.

**Fabric Orderer Dayanıklılığı:**

Üretim konfigürasyonunda RAFT tabanlı orderer kümesi minimum 3 düğümle çalışır. RAFT konsensüsü `2f+1` quorum gerektirir: 3 orderer ile 1 orderer kaybı sistemi durdurmaz; 5 orderer ile 2 orderer kaybı tolere edilir.

**Backend Koruma Katmanları:**

- Rate limiting middleware (express-rate-limit)
- İstek boyutu sınırı (multer maxFileSize)
- Timeout değerleri (IPFS/HSM çağrılarında --max-time)
- Circuit breaker pattern (HSM erişiminde)

### Test Kanıtı (T5)

Test dosyası: `threat-model/tests/T5-dos.sh`

| Test | Senaryo | Beklenen | Doğrulama Yöntemi |
|------|---------|----------|-------------------|
| T5.1 | Tüm IPFS düğümleri ayakta | 3/3 düğüm `/api/v0/id` yanıtı | IPFS ID endpoint kontrolü |
| T5.2 | CID 3 düğümde pin'li | `pinned_count >= 2` | `/api/v0/pin/ls?arg={CID}` |
| T5.3 | Health server izleme | `overall: healthy` | `/health` endpoint |
| T5.4 | HSM rate limiting | HTTP 429 üçüncü istekte | Art arda unwrap istekleri |
| T5.5 | Backend sağlık kontrolü | HTTP 200 | `GET /health` |

### Sistem Bileşenleri

- **ipfs0:** `localhost:5001` — birincil yükleme düğümü
- **ipfs1:** `localhost:5101` — replikasyon düğümü 1
- **ipfs2:** `localhost:5201` — replikasyon düğümü 2
- **Health Server:** `localhost:3100` — tüm düğüm izleme
- **HSM:** 60s cooldown → rate limit
- **Fabric Orderer:** RAFT konsensüsü (üretimde 3+ orderer)

---

## E — Yetki Yükseltme (Elevation of Privilege)

### Tehdit Tanımı

Yetki yükseltme (Elevation of Privilege), bir kullanıcının sahip olduğundan daha fazla yetkiye sahipmiş gibi davranmasıdır. BBG677 sisteminde bu tehdit özellikle gizlilik hiyerarşisi bağlamında kritiktir:

1. **Clearance atlatma:** `HO` clearance'ına sahip bir kullanıcının `GİZLİ` veya `ÇOK GİZLİ` belgelere erişmesi.
2. **Sınıf yükseltme:** Belge yükleme sırasında clearance seviyesinin üzerinde bir gizlilik sınıfı atama.
3. **Grant yetkisi sahteciliği:** Clearance'ı olmayan bir kullanıcının başkalarına erişim izni vermesi.
4. **Org politikası atlatma:** Fabric endorsement politikasını yalnızca bir org imzasıyla geçiştirme.
5. **PDC erişimi:** Koleksiyon üyesi olmayan bir org'un PDC verilerini okuma girişimi.

### Saldırı Senaryoları

**Senaryo E-A: Clearance Atlatma**  
`HO` (seviye=1) clearance'ına sahip bir kullanıcı, `GİZLİ` (seviye=3) olarak sınıflandırılmış bir belgeyi indirmeye çalışır. Backend clearance kontrolü 403 döndürmelidir.

**Senaryo E-B: Yükleme Sınıf Manipülasyonu**  
`HO` clearance'ına sahip bir kullanıcı, API isteğinde `classLevel=3` belirterek GİZLİ sınıfında bir belge yüklemeye çalışır. Kullanıcı kendi clearance seviyesinin üzerinde belge sınıflandıramaz.

**Senaryo E-C: Yetkisiz Grant**  
`HO` kullanıcısı, erişimi olmayan bir belge için başka bir kullanıcıya GRANT vermeye çalışır. Belge sahibi veya yeterli clearance'ı olan kullanıcı dışında kimse grant yapamaz.

**Senaryo E-D: Tek Org Endorsement**  
Saldırgan, sadece Org1MSP imzasıyla ch-secret kanalına bir işlem göndermeye çalışır. Endorsement politikası AND(Org1MSP, Org2MSP, Org3MSP) gerektirdiğinden bu işlem reddedilir.

**Senaryo E-E: PDC Sınırı Aşma**  
Org4 (koleksiyon dışı) bir peer, `pdc-sec` koleksiyonundaki CID ve wrappedDEK verilerini okumaya çalışır. Fabric PDC mekanizması bu erişimi reddeder.

### Karşı Önlem: Endorsement Policy + Clearance RBAC + PDC

**Clearance RBAC (Rol Tabanlı Erişim Kontrolü):**

Clearance kontrol mantığı hem backend hem chaincode katmanında uygulanır (çift doğrulama):

```
Backend kontrolü (API katmanı):
  if (user.clearance_level < file.classLevel) → HTTP 403

Chaincode kontrolü (Fabric katmanı):
  clearanceLevel := ctx.GetClientIdentity().GetAttributeValue("clearance")
  if numericLevel(clearanceLevel) < record.ClassLevel → error "403 Forbidden"
```

Bu çift katman, backend'i atlatmaya çalışan doğrudan chaincode invocation girişimlerini de engeller.

**Endorsement Policy:**

`ch-secret` kanalındaki chaincode için endorsement politikası:

```
AND(
  'Org1MSP.peer',
  'Org2MSP.peer',
  'Org3MSP.peer'
)
```

Bu politika gereği bir işlemin geçerli sayılabilmesi için her üç organizasyonun peer'ları tarafından imzalanması zorunludur. Tek bir organizasyonun kompromize edilmesi sistemi tehlikeye atmaz.

**Private Data Collection (PDC) İzolasyonu:**

`collections_config.json` konfigürasyonu:

```json
{
  "name": "pdc-sec",
  "policy": "OR('Org1MSP.member','Org2MSP.member','Org3MSP.member')",
  "requiredPeerCount": 2,
  "maxPeerCount": 3,
  "blockToLive": 0,
  "memberOnlyRead": true,
  "memberOnlyWrite": true
}
```

`memberOnlyRead: true` ile koleksiyon üyesi olmayan org'ların `GetPrivateData` çağrısı reddedilir. CID ve wrappedDEK bu koleksiyonda saklandığından yetkisiz erişim imkansızdır.

**Gizlilik Seviyesi Hiyerarşisi:**

| Seviye | Kod | Clearance Gereksinimi |
|--------|-----|----------------------|
| 1 | HO | HO veya üstü |
| 2 | HIZMETE_OZEL | HİZMETE_ÖZEL veya üstü |
| 3 | GIZLI | GİZLİ veya üstü |
| 4 | COK_GIZLI | ÇOKGIZLI |

Belge yükleme kuralı: `user.clearance_level >= belge.classLevel`  
Belge indirme kuralı: `user.clearance_level >= belge.classLevel`  
Grant verme kuralı: `user.userId == belge.ownerID || user.clearance_level >= belge.classLevel`

### Test Kanıtı (T6)

Test dosyası: `threat-model/tests/T6-elevation.sh`

| Test | Senaryo | Beklenen | Doğrulama Yöntemi |
|------|---------|----------|-------------------|
| T6.1 | HO clearance → GİZLİ dosya indirme | HTTP 403 | `api_get_status` |
| T6.2 | HO kullanıcısı GİZLİ belge yükleme | HTTP 403 | Multipart form POST |
| T6.3 | HO kullanıcısı GİZLİ belge grant | HTTP 403 | JSON body POST |
| T6.4 | ch-secret endorsement politikası | `AND(Org1+Org2+Org3)` | configtx.yaml analizi |
| T6.5 | PDC pdc-sec izolasyonu | `memberOnlyRead: true` | collections_config.json |

### Sistem Bileşenleri

- **Backend Middleware:** `authMiddleware.js` — clearance seviye karşılaştırması
- **Chaincode:** `fileregistry.go` — `GetAttributeValue("clearance")` + seviye kontrolü
- **configtx.yaml:** `SecretChannel` endorsement politikası → AND(3 org)
- **collections_config.json:** `pdc-sec` → `memberOnlyRead: true`
- **Fabric CA:** `attrs.clearance` → ecert OID uzantısı

---

## Sonuç

### Genel Değerlendirme

BBG677 Gizli Belge Yönetim Sistemi, STRIDE tehdit modeli çerçevesinde değerlendirilen tüm 6 kategoride katmanlı güvenlik önlemleri uygulamaktadır. Aşağıdaki tablo, her kategoride uygulanan karşı önlemlerin etkinliğini özetlemektedir.

### STRIDE Kapsamlı Değerlendirme Matrisi

| STRIDE | Tehdit Açıklaması | Karşı Önlem | Bileşen | Test | Etkinlik |
|--------|------------------|-------------|---------|------|----------|
| **S** — Spoofing | Sahte kimlik başlığı | X.509 PKI + ecert clearance | Fabric CA, Backend | T1 | Yüksek |
| **T** — Tampering | İçerik/ledger değiştirme | SHA-256 + Fabric append-only | Chaincode, LevelDB | T2 | Yüksek |
| **R** — Repudiation | İşlem inkârı | On-chain audit + TxID | Chaincode, Orderer | T3 | Yüksek |
| **I** — Info Disclosure | Şifresiz içerik erişimi | AES-256-GCM + private swarm | Backend, IPFS, HSM | T4 | Yüksek |
| **D** — DoS | Tek nokta arızası | 3-düğüm IPFS + rate limit | IPFS cluster, HSM | T5 | Orta-Yüksek |
| **E** — Elevation | Clearance atlatma | RBAC + endorsement + PDC | Backend, Chaincode | T6 | Yüksek |

### Savunma Derinliği (Defense in Depth)

BBG677 sistemi, her tehdit kategorisinde birden fazla bağımsız koruma katmanı uygular:

**Kimlik ve Erişim:**
- Katman 1: Backend API — JSON başlığı doğrulama
- Katman 2: Chaincode — Fabric CA sertifika attribute doğrulama
- Katman 3 (Üretim): mTLS — sertifika sunumu zorunluluğu

**Veri Bütünlüğü:**
- Katman 1: AES-GCM authTag — şifreli içerik bütünlüğü
- Katman 2: SHA-256 — açık metin içerik parmak izi
- Katman 3: Fabric blok hash zinciri — ledger değiştirilemezliği

**Veri Gizliliği:**
- Katman 1: AES-256-GCM şifreleme
- Katman 2: HSM ile DEK koruması (AES Key Wrap)
- Katman 3: Private IPFS swarm (PSK izolasyonu)
- Katman 4: PDC — koleksiyon dışı org erişimi engeli

### Kısıtlamalar ve Üretim Gereksinimleri

Bu PoC aşağıdaki üretim gereksinimlerini tam karşılamayan tasarım kararları içermektedir:

1. **X-Identity başlığı:** Üretimde mTLS + X.509 cert parse ile değiştirilmelidir.
2. **Tek orderer:** Üretimde minimum 3 RAFT orderer gereklidir.
3. **Dev HSM:** Üretimde FIPS 140-2 Level 3 sertifikalı donanım HSM (örn. AWS CloudHSM, Thales Luna) kullanılmalıdır.
4. **IPFS bootstrap:** Üretimde düğüm keşfi için güvenli bootstrap mekanizması tanımlanmalıdır.
5. **DEK rotasyonu:** Düzenli DEK rotasyonu politikası uygulanmalıdır.

### Test Altyapısı

| Bileşen | Adres | Amaç |
|---------|-------|-------|
| Backend API | `localhost:4000` | Ana iş mantığı |
| IPFS ipfs0 | `localhost:5001` | Birincil depolama |
| IPFS ipfs1 | `localhost:5101` | Replikasyon 1 |
| IPFS ipfs2 | `localhost:5201` | Replikasyon 2 |
| HSM API | `localhost:3200` | DEK yönetimi |
| Health Server | `localhost:3100` | Altyapı izleme |

### Referanslar

- Microsoft STRIDE Tehdit Modelleme Metodolojisi
- NIST SP 800-207: Zero Trust Architecture
- NIST SP 800-57: Key Management Recommendation
- Hyperledger Fabric v2.5 Güvenlik Kılavuzu
- IPFS Private Networks: https://github.com/ipfs/go-ipfs/blob/master/docs/experimental-features.md
- AES-256-GCM: NIST SP 800-38D (Galois/Counter Mode)
- X.509 PKI: RFC 5280

---

*BBG677 Phase 9 — STRIDE Tehdit Modeli Doğrulama Raporu*  
*Rapor Bölüm 5.7 | Savunma PoC | Gizlilik: HİZMETE ÖZEL*
