# AnyAny'yi App Store'a koymak

Sıra: **(1)** App Store Connect'te uygulama kaydı → **(2)** derle ve Transporter ile yükle → **(3)** sayfayı doldur → **(4)** incelemeye gönder.

Gerekenler: ücretli **Apple Developer Program** üyeliği, Xcode, Transporter, bu repo (`git pull`).

---

## 0. Bir kerelik kontroller

- Uygulamanın telefonda düzgün çalıştığını `./scripts/ios-xcode.sh` ile gördün.
- Xcode → Settings → Accounts → ekibini seç → **Manage Certificates…** → listede **Apple Distribution** yoksa **+ → Apple Distribution**.
- Gizlilik politikası adresi açılıyor mu: <https://github.com/ozguryahsii/AnyAny/blob/main/PRIVACY.md>
  (Bu adres `main` dalındadır; değişiklikler `main`'e alınmadıysa önce o yapılmalı.)

## 1. App Store Connect'te uygulama kaydı

<https://appstoreconnect.apple.com> → **Uygulamalar** → **+** → **Yeni Uygulama**

| Alan | Değer |
|---|---|
| Platform | iOS |
| Ad | `AnyAny` (alınmışsa: `AnyAny: Ağ ve Port Tarayıcı`) |
| Birincil dil | Türkçe |
| Paket Kimliği (Bundle ID) | `./scripts/ios-appstore.sh` çıktısındaki **Uygulama kimliği** (varsayılan `dev.anyany.anyany`) |
| SKU | `anyany-ios` |
| Kullanıcı erişimi | Tam erişim |

Bundle ID listede yoksa: bir kez `./scripts/ios-xcode.sh` çalıştır (otomatik imza kimliği kaydeder) ya da <https://developer.apple.com/account/resources/identifiers> → **+** → App IDs → aynı kimliği ekle.

## 2. Derle ve yükle

```bash
cd AnyAny && git pull
./scripts/ios-appstore.sh
```

Betik `.ipa` üretir ve Transporter'da açar → Apple ID ile giriş → **Teslim Et (Deliver)**.
10–30 dakika sonra App Store Connect → AnyAny → **TestFlight** sekmesinde derleme "İşleniyor"dan çıkar.

> İstersen önce TestFlight'tan kendi telefonuna kurup son bir kez dene (TestFlight → Dahili Test → kendini ekle).

## 3. Sayfayı doldur

### Uygulama Bilgileri
- **Alt başlık** (≤30): `Port, DNS ve boş IP tarayıcı`
- **Kategori:** Birincil **Araçlar (Utilities)**, ikincil **Geliştirici Araçları (Developer Tools)**
- **İçerik hakları:** Üçüncü taraf içerik **yok**.
- **Yaş derecelendirmesi:** Tüm sorulara **Hayır / Yok** → 4+

### Fiyat ve Bulunabilirlik
- **Ücretsiz**, tüm ülkeler.

### Uygulama Gizliliği
- **Gizlilik politikası URL'si:** `https://github.com/ozguryahsii/AnyAny/blob/main/PRIVACY.md`
- **Veri toplama:** "Hayır, bu uygulamadan veri toplamıyoruz" → **Veri Toplanmıyor**.

### Sürüm 1.0 sayfası

**Ekran görüntüleri** — "iPhone (medium display)" alanına `design/appstore/6.3/` (1206×2622), büyük iPhone alanı istenirse `design/appstore/6.9/` (1290×2796) içindekileri sırayla sürükle:
`design/appstore/01_hizli_tarama.png`, `02_ne_degisti.png`, `03_beklenen_portlar.png`, `04_kayitli_taramalar.png`.
(Diğer iPhone boyutları bunlardan otomatik üretilir. Uygulama yalnızca iPhone olduğu için iPad görüntüsü istenmez.)

**Tanıtım metni** (≤170, sonradan incelemesiz değiştirilebilir):
```
Ağındaki cihazları, açık portları ve riskli servisleri saniyeler içinde gör. DNS'i dünyadaki sunucularla karşılaştır, boş IP'leri bul.
```

**Açıklama:**
```
AnyAny, kendi ağını ve sunucularını hızlıca kontrol etmen için sade bir ağ ve port tarayıcısıdır. Tek bir kutuya ne yazarsan ona göre davranır.

• Tek port kontrolü: "sunucu.ornek.com:443" yaz, açık mı kapalı mı hemen gör.
• Port taraması: bir IP ya da alan adındaki açık portları, servisleri (SSH, HTTP, veritabanları…) ve TLS sertifika bilgisini listeler.
• Ağ keşfi: 192.168.1.0/24 gibi bir ağ yaz ya da kutuyu boş bırak; bağlı olduğun ağdaki cihazları bulur, adlarını (DNS, Bonjour, NetBIOS) gösterir.
• Risk işaretleme: Telnet, FTP, SMB, RDP, açık veritabanları gibi riskli servisler renkli rozet ve kısa açıklamayla gösterilir.
• DNS sorgula: bir alan adını cihazının DNS'inde ve farklı ülkelerdeki herkese açık DNS sunucularında çözer. Herkes aynı cevabı veriyorsa tek satır, farklılık varsa her cevap ayrı gruptur. A, AAAA, CNAME, MX, TXT, NS ve ters (PTR) sorgu.
• Boş IP bul: bir ağdaki kullanılmayan adresleri aralıklar hâlinde listeler, dolu adreslerin yanında cihaz adını gösterir.
• Kayıtlı Taramalar: düzenli kontrol ettiğin ağları kaydet, arada bir "Tara"ya bas. AnyAny bir önceki taramaya göre neyin değiştiğini (yeni açılan / kapanan portlar, yeni ya da kaybolan cihazlar) ve beklemediğin açık portları gösterir.

Gizlilik: Hesap, reklam ya da izleme yok. Tüm sonuçlar yalnızca cihazında kalır.

Önemli: Yalnızca sahibi olduğun ya da taramak için izin aldığın sistemleri tara.

AnyAny açık kaynaklıdır (MIT): github.com/ozguryahsii/AnyAny
```

**Anahtar kelimeler** (≤100, virgülle, boşluksuz):
```
port,tarayıcı,ağ,ip,dns,network,scanner,lan,wifi,subnet,güvenlik,cihaz,bonjour,tcp,sunucu
```

**Destek URL'si:** `https://github.com/ozguryahsii/AnyAny/issues`
**Pazarlama URL'si** (isteğe bağlı): `https://github.com/ozguryahsii/AnyAny`
**Telif hakkı:** `2026 AnyAny contributors`

**Derleme:** "Derleme" bölümünde **+** → yüklediğin derlemeyi seç.
Şifreleme sorusu çıkmaz (Info.plist'te `ITSAppUsesNonExemptEncryption = false`).

**App Review bilgileri:**
- Giriş gerekmez → "Oturum açma gerekli" işaretini **kaldır**.
- İletişim bilgileri: kendi ad, telefon, e-postan.
- **Notlar** (İngilizce yaz, inceleme ekibi İngilizce okur):
```
AnyAny is a network and port scanner for checking your own networks and servers. No account or login is needed.

How to test:
1. Quick Scan: type "scanme.nmap.org" and tap "Tara" (Scan). This host is provided by the Nmap project explicitly for testing scanners. "scanme.nmap.org:22" checks a single port.
2. Leave the box empty and tap "Tara" to discover devices on the current Wi-Fi network. iOS will ask for Local Network permission; it is used only for this.
3. "DNS sorgula" (DNS lookup): type "apple.com" and tap it to compare answers from public DNS resolvers.
4. "Boş IP bul" (Find free IPs): leave the box empty or type a private network such as 192.168.1.0/24.
5. "Kayıtlı Taramalar" (Saved Scans) tab: save a target, scan it again later to see what changed.

The app shows a notice on first launch that users must only scan systems they own or are authorized to scan. All results stay on the device; nothing is collected or sent to us. The app is open source: https://github.com/ozguryahsii/AnyAny
```

**Sürüm yayını:** "Bu sürümü onaydan sonra otomatik olarak yayınla" (ya da elle).

## 4. İncelemeye gönder

Sağ üstte **İncelemeye Ekle → Gönder**. İnceleme genelde 1–3 gün sürer.

Reddedilirse mesajı olduğu gibi bana yapıştır; gerekeni düzeltip yeni derleme numarasıyla tekrar yükleriz (`./scripts/ios-appstore.sh` her seferinde yeni numara verir).

## Sonraki sürümler

1. `app/pubspec.yaml` içindeki `version:` satırını artır (ör. `1.0.1+1`).
2. `./scripts/ios-appstore.sh` → Transporter.
3. App Store Connect → **+ Sürüm** → "Bu sürümdeki yenilikler"i yaz → derlemeyi seç → gönder.
