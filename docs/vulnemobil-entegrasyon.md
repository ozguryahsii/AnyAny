# VulneMobil: AnyAny'den gelen "incele" bağlantısı

> **Durum (24 Aralık 2026):** VulneMobil tarafı tamamlandı. Kesinleşen biçim VulneMobil deposundaki `docs/ANYANY.md` belgesindedir; ortak ürün listesi bu depoda [contracts/anyany-products.json](../contracts/anyany-products.json). AnyAny tarafında bağlantı `app/lib/vulnemobil.dart`, tespit `packages/anyany_core/lib/src/tech.dart` içindedir. Aşağıdaki metin VulneMobil oturumuna verilen ilk talimattır, tarihçe olarak duruyor.

## Amaç

AnyAny (MIT lisanslı, Flutter ile yazılmış, iPhone/macOS/Windows/Android ağ ve port tarayıcısı) yakında taradığı servislerin ürün adını ve sürümünü gösterecek: `nginx 1.18.0`, `OpenSSH 9.6p1`, `PHP 7.4.3`, `WordPress 6.2` gibi. AnyAny güvenlik açığı göstermeyecek. Her ürünün yanında **"VulneMobil ile incele"** düğmesi olacak. Bu düğme VulneMobil'i ürün adı ve sürümle açacak. Açıkları, öncelikleri ve çözümleri VulneMobil gösterecek.

VulneMobil tarafında şunlar yapılacak:

1. `vulnemobil://incele?...` bağlantısını karşılayan bir ekran.
2. Bağlantıdaki ürünü katalogda bulup o sürümü etkileyen açıkları listelemek.
3. Aynı bağlantıyı Mac uygulamasında da karşılamak.
4. İki uygulamanın ortak kullanacağı ürün adı listesi.

## Gizlilik kuralları (değişmez)

- Bağlantıda **yalnızca ürün bilgisi** olur: ürün adı, sürüm, isteğe bağlı dağıtım ve CPE. Taranan sitenin adresi, IP'si, host adı, port numarası ya da servis karşılama metninin kendisi (banner) **asla** gelmez. Banner'larda şirket içi sunucu adları geçebildiği için gönderilmez.
- VulneMobil bağlantıyla gelen bilgiyle **kendiliğinden hiçbir şey yapmaz**: envantere eklemez, takip başlatmaz, bildirim açmaz. Bunlar ancak kullanıcı düğmeye basınca olur.
- Bağlantı güvenilmeyen girdidir. Her alan doğrulanır, metin olarak gösterilir, HTML/markdown olarak işlenmez.

## Bağlantı biçimi (sürüm 1)

```
vulnemobil://incele?v=1&urun=<ürün>&surum=<sürüm>&kaynak=anyany[&dagitim=<dağıtım>][&cpe=<cpe>]
```

| Alan | Zorunlu | Açıklama | Örnek |
|---|---|---|---|
| `v` | hayır (yoksa 1) | Bağlantı biçimi sürümü. Bilinmeyen büyük sürümde "AnyAny'yi güncelle / VulneMobil'i güncelle" mesajı göster. | `1` |
| `urun` | evet | Ortak listedeki kanonik ürün adı (küçük harf). Listede yoksa AnyAny ham adı gönderir. | `nginx`, `openssh`, `apache-httpd` |
| `surum` | hayır | Ürünün bildirdiği sürüm. Sürüm gizliyse alan gelmez. | `1.18.0`, `9.6p1` |
| `kaynak` | hayır | Bağlantıyı açan uygulama. Sadece "AnyAny'den geldi" yazısı için. | `anyany` |
| `dagitim` | hayır | Banner'dan anlaşılan Linux dağıtımı ve paket sürümü. | `ubuntu`, `debian`, `rhel` |
| `cpe` | hayır | Biliniyorsa CPE 2.3 kimliği; eşleştirmede önceliklidir. | `cpe:2.3:a:f5:nginx:1.18.0:*:*:*:*:*:*:*` |

Örnekler:

```
vulnemobil://incele?v=1&urun=nginx&surum=1.18.0&kaynak=anyany
vulnemobil://incele?v=1&urun=openssh&surum=9.6p1&dagitim=ubuntu&kaynak=anyany
vulnemobil://incele?v=1&urun=wordpress&kaynak=anyany
```

Doğrulama kuralları:

- Değerler URL-decode edilir, baştaki ve sondaki boşluklar kırpılır.
- `urun`: 1–64 karakter; harf, rakam, boşluk ve `. - _ + /` dışında karakter varsa bağlantı reddedilir.
- `surum`: 1–32 karakter; harf, rakam ve `. - _ + : ~` dışı reddedilir.
- `dagitim`: 1–24 karakter; harf, rakam ve `-`.
- `cpe`: `cpe:2.3:` ile başlamalı, en fazla 256 karakter.
- Bilinmeyen alanlar yok sayılır, hata vermez. Bilinen bir alan geçersizse ekran "Bağlantı okunamadı" der ve ham değeri göstermez.
- `incele` dışındaki yollar mevcut davranışı bozmaz; ana ekrana düşer.

## iPhone uygulaması (apps/mobile)

Bağlantı adresi (`scheme: "vulnemobil"`) app.config.js'te zaten tanımlı. Yapılacaklar:

1. **Ayrıştırıcı modülü:** Örneğin `apps/mobile/incele.ts` adında saf bir fonksiyon: `parseIncele(url: string): {ok: true, urun, surum?, dagitim?, cpe?, kaynak?, v} | {ok: false, sebep}`. Yukarıdaki kuralların hepsi burada uygulanır ve birim testleri buraya yazılır.
2. **Yönlendirme:** Expo Router ile `app/incele.tsx` rotası. Aşağıdaki durumların hepsi çalışmalı:
   - Uygulama kapalıyken bağlantıyla açılış (soğuk açılış).
   - Uygulama açıkken bağlantı gelmesi (sıcak açılış).
   - Giriş ekranındayken bağlantı gelmesi: bağlantı bekletilir, giriş ya da "Misafir olarak göz at" seçildikten sonra inceleme ekranı açılır.
   - **Misafir kipi:** Hesap gerekmeden genel katalog ve açık kayıtları görünmeli. AnyAny kullanıcılarının çoğunun VulneMobil hesabı olmayacak.
   - Demo/mock kipi: `demo.ts` örnek verisiyle aynı akış. Demo kataloğa en az `nginx` (1.18.0'ı etkileyen birkaç kurgusal CVE), `openssh` ve `wordpress` eklensin.
3. **İnceleme ekranı:**
   - Üstte kaynak bilgisi: "AnyAny'den geldi: nginx 1.18.0". Sürüm yoksa "nginx (sürüm bilinmiyor)".
   - Katalog araması: `cpe` varsa önce onunla, yoksa `urun` ve takma adlarla `/v1/products?q=` (mock'ta demo.ts).
     - Tek eşleşme: doğrudan ürün sayfası.
     - Birden fazla eşleşme: kısa bir seçim listesi.
     - Hiç eşleşme yok: "Bu ürün katalogda yok" ve `urun` ile önceden doldurulmuş arama kutusu.
   - Sürüm varsa yalnız o sürümü etkileyen açıklar gösterilir: önce önem/CVSS sırası, bilinen istismarı olanlar işaretli, her birinde mevcut "doğrulanmış çözüm" bilgisi. Sürüm yoksa ürünün açıkları sürüm filtresiz gösterilir ve "Sürüm bilinmediği için hepsi listelendi" notu eklenir.
   - Sabit uyarı metni: "Sürüm, sunucunun kendi bildirdiği bilgidir. Dağıtımlar (ör. Ubuntu, Debian, RHEL) güvenlik yamalarını sürüm numarasını değiştirmeden ekleyebilir; listelenen açıklar kapatılmış olabilir." `dagitim` geldiyse dağıtımın adı da metne eklenir.
   - Kullanıcı eylemleri (yalnız dokunarak):
     - **Envanterime ekle:** Ürünü ve sürümü mevcut kurulum akışına önceden doldurulmuş olarak verir. Misafirse önce giriş ister, girişten sonra aynı ekrana döner.
     - **Takip et:** Mevcut takip özelliği.
4. **Sürüm karşılaştırma:** Etkilenen sürüm aralıkları için projede zaten bir karşılaştırma mantığı varsa (rules.json, sürüm kontrolü) onu kullan. Yoksa ayrı modül yaz ve test et: `9.6p1` < `9.7`, `1.18.0` < `1.18.10`, `2.4.58` gibi.

## API (contracts/openapi.yaml)

- Ürünün belirli bir sürümünü etkileyen açıkları dönen bir uç nokta yoksa ekle. Örneğin `GET /v1/products/{id}/vulnerabilities?version=1.18.0&distro=ubuntu`, ya da mevcut bir uç noktaya `version` parametresi.
- Uç nokta misafir erişimine açık olmalı ve kimlik doğrulaması gerektirmemeli; hız sınırı olabilir.
- Ürün aramasına CPE ile arama desteği ekle (`q` ya da ayrı `cpe` parametresi).
- Sözleşme sürümünü küçük artır (1.4.0 → 1.5.0). `npm run generate` ile tipleri yenile, mock'u güncelle.
- Sunucu tarafında bu isteklerde kullanıcının IP'si dışında hiçbir hedef bilgisi yok. Yine de isteklere hangi ürünün sorulduğunu kişiyle ilişkilendirerek saklama.

## Mac uygulaması (apps/macos, Electron)

AnyAny macOS'ta da çalıştığı için aynı bağlantı Mac'te de açılmalı:

- `app.setAsDefaultProtocolClient("vulnemobil")` çağrılmalı ve `open-url` olayı dinlenmeli. Uygulama kapalıyken açılışta gelen bağlantı da kaybolmamalı (`will-finish-launching` içinde dinle).
- Paketleme ayarlarında `CFBundleURLTypes` ile `vulnemobil` adresi tanımlanmalı.
- Ayrıştırma iPhone'dakiyle aynı kurallarla yapılmalı (mümkünse ortak modül). Ardından aynı inceleme görünümü açılmalı.
- `main.cjs`'teki `shell.openExternal` yalnız https kuralı korunmalı; bu bağlantı yalnız uygulama içinde yönlendirme yapar.

## Ortak ürün adı listesi

`contracts/anyany-products.json` dosyasını oluştur. AnyAny bu dosyayı kopyalayıp kullanacak, VulneMobil de takma ad eşleştirmesi için okuyacak. Biçim:

```json
{
  "version": 1,
  "products": [
    {
      "id": "nginx",
      "name": "nginx",
      "aliases": ["nginx", "openresty"],
      "cpe": "cpe:2.3:a:f5:nginx"
    }
  ]
}
```

İlk liste (AnyAny'nin ilk sürümde tanıyacakları): `nginx`, `apache-httpd`, `microsoft-iis`, `apache-tomcat`, `lighttpd`, `caddy`, `openssh`, `dropbear`, `vsftpd`, `proftpd`, `pure-ftpd`, `exim`, `postfix`, `dovecot`, `mysql`, `mariadb`, `postgresql`, `redis`, `mongodb`, `elasticsearch`, `memcached`, `rabbitmq`, `php`, `asp.net`, `express`, `node.js`, `wordpress`, `drupal`, `joomla`, `jquery`, `bootstrap`, `openssl`, `grafana`, `jenkins`, `gitlab`, `vmware-esxi`, `fortios`, `mikrotik-routeros`, `samba`, `microsoft-rdp`. Kataloğunda karşılığı olmayanlar için `cpe` boş kalabilir.

## Testler

- `parseIncele` birim testleri:
  - Geçerli örnekler; `v` yok.
  - `urun` eksik, çok uzun ya da yasak karakter içeriyor (`<script>`, `../`, `%00`, yeni satır).
  - Bilinmeyen alanlar; çift kodlanmış değerler; `v=2`.
- Sürüm karşılaştırma testleri.
- Mock kipinde akış testi: bağlantı, ardından ürün, açıklar ve "Envanterime ekle" ile önceden doldurulmuş kurulum.
- Simülatörde elle deneme (README'ye de yaz):
  ```sh
  xcrun simctl openurl booted "vulnemobil://incele?v=1&urun=nginx&surum=1.18.0&kaynak=anyany"
  ```
  Maestro senaryosu eklenebiliyorsa `.maestro/` altına ekle.
- Mac'te elle deneme: `open "vulnemobil://incele?v=1&urun=openssh&surum=9.6p1&dagitim=ubuntu"`.

## Teslim

- Kod, testler, güncellenmiş OpenAPI ve tipler, demo verisi.
- `docs/ANYANY.md`: Kesinleşen bağlantı biçimi (sürüm 1), alanlar, örnekler, ürün listesinin yeri ve VulneMobil'in yüklü olmadığı durumda AnyAny'nin ne yapacağı. AnyAny düğmeyi yalnız VulneMobil yüklüyse gösterecek; App Store'a çıkınca mağaza sayfasına yönlendirme eklenecek.
- README'de kısa bir "AnyAny ile birlikte kullanım" bölümü.
- Çalıştırılan ve çalıştırılamayan kontrollerin dürüst listesi. CLAUDE.md'deki kurallar geçerli: üretime dağıtma, gerçek anahtar isteme.

Bittiğinde AnyAny oturumuna şunlar iletilecek: kesin bağlantı biçimi, `contracts/anyany-products.json` dosyası ve beklenmedik bir değişiklik olduysa notu.
