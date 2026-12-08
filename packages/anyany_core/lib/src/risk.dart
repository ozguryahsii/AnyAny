/// Riskli port kuralları. Veri tablosu olarak tutulur; yeni kural eklemek
/// için [riskRules] listesine bir satır eklemek yeterlidir.
library;

enum RiskLevel {
  none('Yok'),
  low('Düşük'),
  medium('Orta'),
  high('Yüksek');

  const RiskLevel(this.label);
  final String label;
}

class RiskRule {
  const RiskRule(this.ports, this.level, this.title, this.description);

  final List<int> ports;
  final RiskLevel level;
  final String title;
  final String description;

  Map<String, Object?> toJson() => {
        'level': level.name,
        'title': title,
        'description': description,
      };
}

RiskRule? riskForPort(int port) => _byPort[port];

final Map<int, RiskRule> _byPort = {
  for (final r in riskRules)
    for (final p in r.ports) p: r,
};

const riskRules = <RiskRule>[
  RiskRule([23], RiskLevel.high, 'Telnet',
      'Şifresiz uzaktan erişim; parolalar ağda açık metin gider. SSH ile değiştirin ve kapatın.'),
  RiskRule([21], RiskLevel.high, 'FTP',
      'Kimlik bilgileri ve dosyalar şifresiz aktarılır, anonim erişim açık olabilir. SFTP/FTPS kullanın.'),
  RiskRule([445], RiskLevel.high, 'SMB',
      'Dosya paylaşımı; fidye yazılımlarının ve solucanların (ör. EternalBlue) en sık hedefi. Dışarıya asla açmayın, iç ağda sınırlayın.'),
  RiskRule([139, 137], RiskLevel.medium, 'NetBIOS',
      'Eski Windows paylaşım protokolü; makine ve paylaşım bilgisi sızdırır. Gerekmiyorsa kapatın.'),
  RiskRule([3389], RiskLevel.high, 'RDP',
      'Uzak masaüstü; kaba kuvvet ve bilinen açıklar için sürekli taranır. VPN arkasına alın, NLA ve MFA kullanın.'),
  RiskRule([5900, 5901, 5902, 5903, 5800], RiskLevel.high, 'VNC',
      'Uzak ekran erişimi; çoğu kurulumda zayıf/boş parola ve şifresiz trafik olur. VPN veya SSH tüneli kullanın.'),
  RiskRule([1433, 1434], RiskLevel.high, 'MS SQL Server',
      'Veritabanı portu doğrudan erişilebilir. Sadece uygulama sunucularına izin verin.'),
  RiskRule([3306], RiskLevel.high, 'MySQL / MariaDB',
      'Veritabanı portu doğrudan erişilebilir. Sadece uygulama sunucularına izin verin.'),
  RiskRule([5432], RiskLevel.high, 'PostgreSQL',
      'Veritabanı portu doğrudan erişilebilir. Sadece uygulama sunucularına izin verin.'),
  RiskRule([1521], RiskLevel.high, 'Oracle DB',
      'Veritabanı dinleyicisi doğrudan erişilebilir. Erişimi kısıtlayın.'),
  RiskRule([27017, 27018, 28017], RiskLevel.high, 'MongoDB',
      'Varsayılan kurulumlarda kimlik doğrulaması kapalı olabilir; veri sızıntılarının klasik kaynağı.'),
  RiskRule([6379], RiskLevel.high, 'Redis',
      'Varsayılan olarak parolasızdır; erişen kişi sunucuda komut çalıştırabilir hale gelebilir.'),
  RiskRule([11211], RiskLevel.high, 'Memcached',
      'Kimlik doğrulaması yoktur; veri sızıntısı ve DDoS yansıtma için kötüye kullanılır.'),
  RiskRule([9200, 9300], RiskLevel.high, 'Elasticsearch',
      'Kimlik doğrulaması kapalıysa tüm indeksler okunup silinebilir.'),
  RiskRule([5984], RiskLevel.medium, 'CouchDB',
      'Yönetim API\'si açık olabilir; kimlik doğrulamasını kontrol edin.'),
  RiskRule([2375], RiskLevel.high, 'Docker API (şifresiz)',
      'Erişen herkes sunucuda root yetkisiyle konteyner çalıştırabilir. Hemen kapatın veya TLS kullanın.'),
  RiskRule([2379, 2380], RiskLevel.high, 'etcd',
      'Kubernetes sırları dahil küme verisini içerir; dışarıdan erişilmemeli.'),
  RiskRule([10250], RiskLevel.high, 'Kubelet API',
      'Yanlış yapılandırmada podlarda komut çalıştırmaya izin verir.'),
  RiskRule([6443], RiskLevel.medium, 'Kubernetes API',
      'Küme yönetim arayüzü; yalnızca yönetim ağından erişilebilir olmalı.'),
  RiskRule([5985, 5986], RiskLevel.medium, 'WinRM',
      'Windows uzaktan yönetimi; yalnızca yönetim ağından erişilebilir olmalı.'),
  RiskRule([135], RiskLevel.medium, 'MS RPC',
      'Windows RPC uç nokta eşleyicisi; iç ağda bile yayılma için kullanılır.'),
  RiskRule([512, 513, 514], RiskLevel.high, 'r-servisleri (rexec/rlogin/rsh)',
      'Çok eski, şifresiz ve zayıf kimlik doğrulamalı uzaktan erişim. Kapatın.'),
  RiskRule([111, 2049], RiskLevel.medium, 'RPC / NFS',
      'Dosya sistemi paylaşımları yanlış yapılandırmada herkese açılabilir.'),
  RiskRule([873], RiskLevel.medium, 'rsync',
      'Anonim modüller açıksa dosyalar okunup yazılabilir.'),
  RiskRule([161], RiskLevel.medium, 'SNMP',
      'Varsayılan "public" topluluk dizesi cihaz bilgilerini sızdırır.'),
  RiskRule([389], RiskLevel.medium, 'LDAP',
      'Dizin servisi şifresiz; anonim bağlanma açıksa kullanıcı listesi sızar. LDAPS tercih edin.'),
  RiskRule([110, 143], RiskLevel.medium, 'POP3 / IMAP (şifresiz)',
      'E-posta parolaları açık metin gidebilir. POP3S/IMAPS (995/993) kullanın.'),
  RiskRule([1883], RiskLevel.medium, 'MQTT',
      'IoT mesajlaşması; çoğunlukla kimlik doğrulamasız ve şifresizdir.'),
  RiskRule([554], RiskLevel.medium, 'RTSP (kamera)',
      'IP kamera yayını; varsayılan parolalarla izlenebilir olabilir.'),
  RiskRule([623], RiskLevel.high, 'IPMI',
      'Sunucu donanım yönetimi; parola özetleri sızdırabilir. Ayrı yönetim ağında tutun.'),
  RiskRule([5555], RiskLevel.high, 'Android ADB',
      'Ağ üzerinden açık ADB, cihazın tamamen ele geçirilmesine izin verir.'),
  RiskRule([4786], RiskLevel.high, 'Cisco Smart Install',
      'Kimlik doğrulamasız yapılandırma değişikliğine izin verir; kapatın.'),
  RiskRule([7547], RiskLevel.medium, 'TR-069',
      'Modem uzaktan yönetimi; geçmişte toplu saldırılarda kullanıldı.'),
  RiskRule([8291], RiskLevel.medium, 'MikroTik Winbox',
      'Router yönetim arayüzü; yalnızca yönetim ağından erişilebilir olmalı.'),
  RiskRule([502, 102], RiskLevel.high, 'Endüstriyel kontrol (Modbus/S7)',
      'Kimlik doğrulaması olmayan endüstriyel protokol; dışarıdan erişilmemeli.'),
  RiskRule([6000], RiskLevel.medium, 'X11',
      'Açık X sunucusu ekran görüntüsü alınmasına ve tuş kaydına izin verebilir.'),
  RiskRule([1723], RiskLevel.medium, 'PPTP VPN',
      'Kırılmış şifreleme kullanan eski VPN protokolü. WireGuard/IPsec tercih edin.'),
  RiskRule([69], RiskLevel.medium, 'TFTP',
      'Kimlik doğrulaması yoktur; yapılandırma dosyaları okunabilir.'),
  RiskRule([10000], RiskLevel.medium, 'Webmin',
      'Sunucu yönetim paneli; güncel tutun ve erişimi kısıtlayın.'),
  RiskRule([8009], RiskLevel.medium, 'AJP',
      'Tomcat AJP; Ghostcat gibi açıklara açık olabilir. Gerekmiyorsa kapatın.'),
  RiskRule([9100], RiskLevel.low, 'Yazıcı (JetDirect)',
      'Ağdaki herkes yazdırabilir veya yazıcıya komut gönderebilir.'),
  RiskRule([80, 8080, 8000, 8008, 8081, 8888], RiskLevel.low, 'HTTP (şifresiz)',
      'Web trafiği şifresiz. Yönetim paneli ise HTTPS kullanın.'),
  RiskRule([25], RiskLevel.low, 'SMTP', 'Açık relay olmadığından emin olun.'),
];
