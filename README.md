<p align="center">
  <img src="design/icon_256.png" width="128" alt="AnyAny maskotu">
</p>

<h1 align="center">AnyAny</h1>

<p align="center">
  Kendi ağındaki açık portları ve beklenmeyen servisleri hızlıca bulmak için<br>
  açık kaynak, platform bağımsız IP/Port tarama aracı.
</p>

> ⚠️ **Yalnızca sahibi olduğun veya yazılı izin aldığın sistemleri tara.**
> İzinsiz tarama birçok ülkede (Türkiye dahil) suç sayılabilir.

![Host taraması](design/screenshot_host.png)

## Ne yapar?

Tek bir kutuya ne yazarsan ona göre davranır:

| Yazdığın | Ne olur |
|---|---|
| `192.168.1.10:443` veya `sunucu.ornek.com:22` | **Tek port kontrolü:** açık / kapalı / yanıt yok |
| `192.168.1.10` veya `sunucu.ornek.com` | Seçili port profilini tarar, açık portları listeler |
| `192.168.1.0/24` veya `192.168.1.10-50` | Önce canlı hostları bulur, sonra portlarını tarar |
| *(boş)* | Bağlı olduğun ağı otomatik algılayıp keşfeder |

- **TCP connect tarama:** bağlantı kurulursa *açık*, reddedilirse *kapalı*, yanıt yoksa *yanıt yok* (filtreli).
- **Host keşfi ICMP olmadan:** yaygın portlara TCP ile dokunur; port açıksa **veya bağlantı reddedilirse** host canlıdır. (iOS'ta ICMP kısıtlı olduğu için tüm platformlarda aynı yöntem.)
- **Port profilleri:** Top 100, Top 1000, tüm portlar (1-65535), özel liste/aralık (`22,80,443,8000-8100`), sadece host keşfi.
- **Servis tespiti:** SSH/FTP/SMTP banner'ı, HTTP `Server` başlığı, TLS sertifikası (kime ait, kaç gün kaldı, self-signed mı).
- **Risk işaretleme:** Telnet, FTP, SMB, RDP, VNC, veritabanları, Redis, Docker API gibi riskli portlar renkli rozetle ve kısa açıklamayla gösterilir.
- **Filtreleme / sıralama**, ilerleme çubuğu, durdurma, sonucu **JSON olarak kopyalama**.
- Açık / koyu tema, ayarlanabilir eşzamanlılık ve zaman aşımı.

### Üç düğme: Tara · DNS sorgula · Boş IP bul

Aynı kutuya yazdığın şeye göre uygun düğmeler etkinleşir:

- **Tara:** yukarıdaki tablo (tek port, host, ağ, yerel ağ).
- **DNS sorgula** (alan adı ya da IP yazınca): ismi cihazının kendi DNS'inde ve dünyanın farklı ülkelerindeki ~17 herkese açık DNS sunucusunda çözer. Herkes aynı cevabı verdiyse tek satır görünür; farklı cevap veren varsa her cevap ayrı grup olur. Gruba basınca hangi sunucunun (ülke, süre, TTL) o cevabı verdiği açılır. A, AAAA, CNAME, MX, TXT, NS, SOA seçilebilir; IP yazılırsa ters (PTR) sorgu yapılır. Port 53'e çıkılamayan ağlarda Google ve Cloudflare HTTPS üzerinden sorulur. Sorgulanan isim bu sunuculara gider.
- **Boş IP bul** (ağ yazınca ya da kutu boşken): ağı tarar ve yanıt vermeyen adresleri aralıklar hâlinde listeler, tek tuşla kopyalanır. Dolu adreslerin yanında cihaz adı görünür. Yanıt vermeyen adreslere ayrıca mDNS ve NetBIOS ile sorulur; macOS/Windows'ta işletim sisteminin ARP tablosuna da bakılır. Böylece TCP'ye cevap vermeyen ama ağda görünen cihazlar boş sayılmaz.
- **Cihaz adları** (tüm platformlar, ağ taramasında da): önce ters DNS, bulunamazsa cihaza doğrudan mDNS (Bonjour: Apple cihazlar, yazıcılar…), sonra NetBIOS (Windows PC, NAS) sorulur. *Yanıt vermemek kesin boş olmak demek değildir* (kapalı cihazlar); IP vermeden önce modem/DHCP listesine de bak.

### Yazılım ve sürüm

Tara, açık portlarda sunucunun kendini nasıl tanıttığına bakar ve yazılımı sürümüyle gösterir: `OpenSSH 9.6p1 ubuntu`, `nginx 1.18.0`, `PHP 7.4.3`, `WordPress 6.4.2`, `MariaDB 10.6.12` gibi. IP ile de site adresiyle de çalışır (`https://ornek.com/sayfa` yazılırsa site taranır, yol yok sayılır).

- Bakılan yerler: SSH/FTP/SMTP/IMAP karşılama satırları, HTTP başlıkları (`Server`, `X-Powered-By`, çerezler), ana sayfanın ilk 64 KB'ı (`generator`, script yolları) ve MySQL/MariaDB el sıkışması. Ana sayfa aynı sunucuda başka bir yola yönlendiriyorsa o sayfa bir kez açılır; başka sunucuya gidilmez.
- Sürüm, sunucunun kendi söylediğidir. Gizlenmişse "sürüm gizli" yazar. Dağıtımlar (Ubuntu, Debian, RHEL) güvenlik yamalarını sürüm numarasını değiştirmeden ekleyebilir.
- AnyAny güvenlik açığı göstermez. [VulneMobil](https://github.com/ozguryahsii/VulneMobil) yüklüyse her yazılımın yanında **VulneMobil ile incele** düğmesi çıkar ve VulneMobil o ürün ve sürümle açılır. Bağlantıya yalnız ürün adı, sürüm ve dağıtım konur; taranan adres, IP, host adı, port ve karşılama metni konmaz. Biçim: VulneMobil `docs/ANYANY.md`; ortak ürün listesi: [contracts/anyany-products.json](contracts/anyany-products.json).

### Kayıtlı Taramalar

Hızlı Tarama aklına geleni denediğin yer; **Kayıtlı Taramalar** ise arada bir girip "Tara"ya bastığın, düzenli kontrol ettiğin ağlar ve sunucular içindir (zamanlanmış değil, elle).

- Yeni kayıt ekle ya da Hızlı Tarama'da biten bir taramayı 🔖 ile kaydet (o tarama geçmişin ilk kaydı olur).
- Her taramadan sonra uygulama **kayıtlı sonuçlar üzerinden** bir öncekiyle karşılaştırır: yeni açılan / kapanan portlar, yeni görülen / yanıt vermeyen cihazlar.
- **Beklenen port** işaretleme yalnızca burada: açık olması normal olan portları ✓ ile işaretle; sonraki taramalarda işaretsiz açık portlar *beklenmeyen*, işaretli ama kapalı olanlar *beklenen ama kapalı* olarak çıkar.
- Geçmiş (hedef başına son 30 tarama): herhangi bir taramayı aç, sil ya da iki taramayı seçip karşılaştır.
- Veriler yalnızca cihazda, tek bir JSON dosyasında tutulur.

## İndir

Hazır derlemeler GitHub Actions tarafından her push'ta üretilir:
**Actions → Build → son çalışma → Artifacts** altından `AnyAny-macOS` ve `AnyAny-Windows` indirilebilir.
`v*` etiketi (ör. `v0.1.0`) atıldığında aynı dosyalar **Releases** sayfasına da eklenir.

### macOS
1. `AnyAny-macOS.zip` dosyasını aç, `AnyAny.app`'i **Uygulamalar** klasörüne taşı.
2. Uygulama Apple Developer sertifikasıyla imzalı olmadığı için ilk açılışta macOS uyarı verir:
   **sağ tık → Aç → Aç**. "Hasarlı" uyarısı çıkarsa Terminal'de bir kez çalıştır:
   ```sh
   xattr -cr /Applications/AnyAny.app
   ```
3. Yerel ağ taraması için macOS "yerel ağdaki aygıtları bulma" izni isteyebilir: **İzin Ver**.

### Windows
1. `AnyAny-Windows.zip` dosyasını bir klasöre çıkar, `AnyAny\AnyAny.exe`'yi çalıştır.
2. SmartScreen uyarısında **Ek bilgi → Yine de çalıştır**.
3. Windows Güvenlik Duvarı ağ erişimi sorarsa **Özel ağlar** için izin ver.

### iPhone (kabloyla, tek komut)

App Store sürümü yok; kendi telefonuna kurarsın. Ücretsiz Apple hesabı yeterli
(ücretsiz hesapla kurulan uygulama 7 gün sonra yeniden kurulmak ister).

Mac'te iPhone'u kabloyla bağla, kilidini aç ve Terminal'de:

```sh
git clone https://github.com/ozguryahsii/AnyAny.git   # ilk sefer
cd AnyAny
git checkout claude/modest-clarke-itv0ge && git pull
./scripts/ios-xcode.sh
```

Betik eksik araçları (Flutter, CocoaPods) Homebrew ile kendisi kurar, Apple ekip numaranı
bu Mac'teki sertifikadan bulur, derler ve telefona yükler. Xcode ve Homebrew kurulu olmalı;
değilse betik ne yapman gerektiğini yazıp durur. Xcode'dan kurmak istersen: `./scripts/ios-xcode.sh open`.

**iPhone'da ilk seferde:**
- iOS 16+: **Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu**'nu aç (telefon yeniden başlar).
- "Güvenilmeyen geliştirici" uyarısı: **Ayarlar → Genel → VPN ve Aygıt Yönetimi** → Apple hesabın → **Güven**.
- İlk taramada **"Yerel ağdaki aygıtları bulmak istiyor"** sorusuna **İzin Ver** de.
  Yanlışlıkla reddettiysen: **Ayarlar → Gizlilik ve Güvenlik → Yerel Ağ → AnyAny**.
- Uygulama kimliği "başka bir hesapta kayıtlı" hatası çıkarsa:
  `ANYANY_BUNDLE_ID=com.adin.anyany ./scripts/ios-xcode.sh`

**Simülatörde denemek** (kablo ve Apple hesabı gerekmez): `./scripts/ios-simulator.sh`. Açık bir iPhone simülatörü varsa ona, yoksa en yeni iOS'taki ilk iPhone'a kurar; VulneMobil'in `scripts/iphone.sh --simulator` komutu da aynı simülatörü seçer.

> iPhone'da tarama, uygulama ön plandayken çalışır; ekran kilitlenir veya başka uygulamaya geçersen durur.

### App Store'a yükleme

`./scripts/ios-appstore.sh` App Store'a yüklenecek `.ipa`'yı üretip Transporter'da açar. Adım adım rehber ve sayfa metinleri: [docs/app-store.md](docs/app-store.md). Gizlilik politikası: [PRIVACY.md](PRIVACY.md).

## Kaynaktan derleme

Gereken: [Flutter](https://docs.flutter.dev/get-started/install) 3.50+ (Dart 3.14+).
macOS için Xcode, Windows için Visual Studio ("Desktop development with C++").

```sh
cd app
flutter pub get
flutter run -d macos        # veya: -d windows
flutter build macos --release
```

## Komut satırı (CLI)

Tarama motoru arayüzden bağımsız bir Dart paketidir; aynı motor komut satırından da kullanılabilir:

```sh
cd packages/anyany_core
dart pub get
dart run anyany_core:anyany 192.168.1.10
dart run anyany_core:anyany sunucu.ornek.com:443
dart run anyany_core:anyany 192.168.1.0/24 -p top100 --json > sonuc.json
dart run anyany_core:anyany --help

# Tek dosya çalıştırılabilir:
dart compile exe bin/anyany.dart -o anyany
```

## Proje yapısı

```
packages/anyany_core/   Tarama motoru (yalnızca dart:io) + CLI
  lib/src/target.dart     Hedef çözümleme (IP, DNS, ip:port, CIDR, aralık)
  lib/src/scanner.dart    Tarama akışı, eşzamanlılık havuzu, olaylar (Stream)
  lib/src/probe.dart      TCP connect, banner, TLS, ters DNS
  lib/src/ports.dart      Port profilleri ve servis adları
  lib/src/risk.dart       Risk kuralları (veri tablosu)
  lib/src/diff.dart       İki tarama arasındaki fark (kayıtlı sonuçlardan)
  lib/src/dns.dart        Kendi DNS istemcimiz (UDP/TCP, DoH yedeği)
  lib/src/dns_check.dart  DNS sunucu listesi, paralel sorgu, gruplama
  lib/src/free_ips.dart   Boş IP hesabı ve ARP tablosu okuma
  lib/src/names.dart      Cihaz adı: ters DNS, mDNS, NetBIOS
app/                    Flutter uygulaması (macOS, Windows, iOS, Android)
design/                 Simge kaynağı (SVG) ve ekran görüntüleri
```

Risk kuralı eklemek için `packages/anyany_core/lib/src/risk.dart` içindeki listeye bir satır eklemek yeterli.

## Bilinen sınırlar

- Tüm portları güvenlik duvarıyla **sessizce düşüren** cihazlar (ör. varsayılan Windows güvenlik duvarı) host keşfinde görünmeyebilir. Bu cihazları IP'sini yazarak doğrudan tarayabilirsin.
- Alt ağ maskesi işletim sisteminden okunamadığı için yerel ağ **/24** varsayılır; farklıysa hedef kutusuna CIDR'ı kendin yaz.
- En fazla /16 (65.536 adres) taranabilir.
- UDP taraması yoktur (connect tarama ile güvenilir değil).

## Yol haritası

- [x] Hızlı Tarama: tek port, tek host, ağ, yerel ağ keşfi
- [x] Kayıtlı Taramalar: isimli hedefler, tek tuşla tekrar tarama, "beklenen port" işaretleme
- [x] Tarama geçmişi ve iki tarama arasında fark (yeni açılan / kapanan portlar)
- [ ] Dışa aktarma: PDF, HTML, CSV, JSON
- [x] iPhone (Xcode ile kurulum)
- [ ] Android sürümü

## Lisans

[MIT](LICENSE)
