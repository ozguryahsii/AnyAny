# AnyAny'yi Google Play'e koymak

Play'e konan sürüm, App Store'daki **1.1.0** sürümüyle aynı koddur (`86b8562`). Yazılım ve sürüm algılama ile VulneMobil düğmesi bu sürümde yok.

Sıra şöyle:

1. Play Console'da uygulama kaydı.
2. Kapalı test: kişisel hesapta **12 test kullanıcısı, 14 gün**.
3. Üretim erişimi başvurusu.
4. Yayın.

## Hazır olanlar

| Ne | Nerede |
|---|---|
| İmzalı paket (`.aab`) | Claude üretir, sana gönderir |
| Yükleme anahtarı (`anyany-upload.jks` + şifresi) | Claude sana verir. Kaybetme, kimseyle paylaşma. Güncellemeler bu anahtarla imzalanır |
| Simge 512×512, tanıtım görseli 1024×500, 4 telefon ekran görüntüsü | Claude sana verir |
| Başlık, kısa ve tam açıklama | Aşağıda |

İmza ayarı `app/android/app/build.gradle.kts` içinde. `app/android/key.properties` dosyası varsa paket yükleme anahtarıyla imzalanır. Bu dosya ve anahtar git'e girmez.

## 1. Uygulama kaydı

<https://play.google.com/console>: **Uygulama oluştur**

| Alan | Değer |
|---|---|
| Uygulama adı | `AnyAny: Port, DNS, IP Tarayıcı` |
| Varsayılan dil | Türkçe – tr-TR |
| Uygulama / oyun | Uygulama |
| Ücretsiz / ücretli | Ücretsiz |
| Beyanlar | Geliştirici Program Politikaları ve ABD ihracat yasaları: işaretle |

Paket adı (ilk yüklemede sabitlenir, sonra değişmez): `dev.anyany.anyany`

**Play Uygulama İmzalama** açık kalsın (varsayılan). Google, uygulamayı kendi anahtarıyla imzalar. Bizim anahtarımız yalnızca yükleme anahtarıdır.

## 2. Uygulama içeriği (Politika > Uygulama içeriği)

| Bölüm | Cevap |
|---|---|
| Gizlilik politikası | `https://github.com/ozguryahsii/AnyAny/blob/86b8562e6d01a57085bfa0ac9f6d1f08a5f5bceb/PRIVACY.md` |
| Reklamlar | Hayır, reklam içermiyor |
| Uygulama erişimi | Tüm işlevler özel erişim gerektirmeden kullanılabilir |
| İçerik derecelendirmesi | Kategori: **Yardımcı program, verimlilik, iletişim veya diğer**. Tüm sorulara Hayır |
| Hedef kitle | **18 ve üzeri** |
| Veri güvenliği | Veri toplanıyor mu: **Hayır**. Paylaşılıyor mu: **Hayır** |
| Devlet uygulaması | Hayır |
| Finansal özellikler | Hiçbiri |
| Sağlık | Hayır |

Gizlilik adresi bir commit'e sabitlenmiştir, çünkü `main` dalında `PRIVACY.md` henüz yok. `main` güncellenince `.../blob/main/PRIVACY.md` adresine geçilebilir.

## 3. Mağaza girişi (Büyüme > Mağaza varlığı > Ana mağaza girişi)

**Uygulama adı** (en fazla 30 karakter):

```
AnyAny: Port, DNS, IP Tarayıcı
```

**Kısa açıklama** (en fazla 80 karakter):

```
Ağındaki cihazları, açık portları ve riskli servisleri saniyeler içinde gör.
```

**Tam açıklama:**

```
AnyAny, kendi ağını ve sunucularını hızlıca kontrol etmen için sade bir ağ ve port tarayıcısıdır. Tek bir kutuya ne yazarsan ona göre davranır.

• Tek port kontrolü: "sunucu.ornek.com:443" yaz, açık mı kapalı mı hemen gör.
• Port taraması: bir IP ya da alan adındaki açık portları, servisleri (SSH, HTTP, veritabanları…) ve TLS sertifika bilgisini listeler.
• Ağ keşfi: 192.168.1.0/24 gibi bir ağ yaz ya da kutuyu boş bırak; bağlı olduğun ağdaki cihazları bulur, adlarını (DNS, mDNS, NetBIOS) gösterir.
• Radar görünümü: tarama sırasında bulunan her cihaz ve port radarda bir nokta olarak belirir; renk riski gösterir.
• Risk işaretleme: Telnet, FTP, SMB, RDP, açık veritabanları gibi riskli servisler renkli rozet ve kısa açıklamayla gösterilir.
• DNS sorgula: bir alan adını cihazının DNS'inde ve farklı ülkelerdeki herkese açık DNS sunucularında çözer. Herkes aynı cevabı veriyorsa tek satır, farklılık varsa her cevap ayrı gruptur. A, AAAA, CNAME, MX, TXT, NS ve ters (PTR) sorgu.
• Boş IP bul: bir ağdaki kullanılmayan adresleri aralıklar hâlinde listeler, adres haritasında dolu, sessiz ve boş adresleri tek bakışta gösterir.
• Kayıtlı Taramalar: düzenli kontrol ettiğin ağları kaydet, arada bir "Tara"ya bas. AnyAny bir önceki taramaya göre neyin değiştiğini (yeni açılan / kapanan portlar, yeni ya da kaybolan cihazlar) ve beklemediğin açık portları gösterir.

Gizlilik: Hesap, reklam ya da izleme yok. Tüm sonuçlar yalnızca cihazında kalır.

Önemli: Yalnızca sahibi olduğun ya da taramak için izin aldığın sistemleri tara.

AnyAny açık kaynaklıdır (MIT): github.com/ozguryahsii/AnyAny
```

**Görseller:**

- Uygulama simgesi: `icon-512.png`
- Öne çıkan grafik: `feature-1024x500.png`
- Telefon ekran görüntüleri, sırayla: `01_host_done.png`, `02_light_done.png`, `03_dns.png`, `04_free_final.png`.
  - Boyut 1398×2796. Play uzun kenarın kısa kenarın en fazla iki katı olmasını ister; iPhone görüntülerinin kenarları bu yüzden genişletildi.

**Mağaza ayarları:**

- Kategori: **Araçlar**
- E-posta: kendi destek adresin (Play herkese gösterir)
- Web sitesi: `https://github.com/ozguryahsii/AnyAny`

## 4. Kapalı test (kişisel hesaplar için zorunlu)

2023 sonrası açılan kişisel geliştirici hesaplarında Google şunu ister: üretime çıkmadan önce **en az 12 kişi kapalı teste katılmış ve 14 gün boyunca katılımda kalmış olmalı.**

1. **Test > Kapalı test > Kanal oluştur**. Ad: `Kapalı test`.
2. **Test kullanıcıları**: e-posta listesi oluştur. En az 12 Gmail adresi ekle, yedek olsun diye 14-15 tane.
3. **Yeni sürüm oluştur**: `.aab` dosyasını yükle. Sürüm notu:
   ```
   İlk Android sürümü.
   ```
4. **Ülkeler**: Türkiye (istersen tüm ülkeler).
5. **İncelemeye gönder**. İlk inceleme birkaç gün sürebilir.
6. Onaydan sonra **katılım bağlantısını** test kullanıcılarına gönder. Her biri bağlantıdan **"Test kullanıcısı ol"** desin ve uygulamayı Play'den kursun.
7. 14 gün dolunca: **Panel > Üretim erişimi için başvur**. Formdaki sorular test sürecini sorar (kaç kişi, ne geri bildirim geldi, ne düzeltildi).
8. Erişim gelince **Üretim > Yeni sürüm** ile aynı `.aab` dosyasını (ya da yeni sürüm kodlu bir paketi) yayına gönder.

## Sonraki güncellemeler

- `app/pubspec.yaml` içinde `version:` artar. `+` sonrasındaki sayı (versionCode) her yüklemede bir öncekinden büyük olmalı.
- Paket aynı yükleme anahtarıyla imzalanır.
- Yükleme anahtarı kaybolursa: Play Console > Uygulama bütünlüğü > **Yükleme anahtarını sıfırla**. Google'ın onayı birkaç gün sürer.
