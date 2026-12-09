/// "DNS sorgula": aynı soruyu cihazın kendi DNS'ine ve dünyanın farklı
/// yerlerindeki herkese açık DNS sunucularına sorar, cevapları gruplar.
library;

import 'dart:async';
import 'dart:io';

import 'dns.dart';
import 'ipv4.dart';

class DnsServer {
  const DnsServer(this.name, this.country, this.address, {this.doh});

  /// Görünen ad (işletmeci).
  final String name;

  /// İşletmecinin ülkesi. Anycast sunucularda cevap, sana en yakın
  /// düğümden gelir.
  final String country;

  /// null → cihazın kendi DNS'i (işletim sistemi çözücüsü).
  final String? address;

  /// Port 53'e ulaşılamazsa denenecek DoH (JSON) adresi.
  final String? doh;

  bool get isSystem => address == null;
}

const systemDnsServer = DnsServer('Cihazının DNS\'i', 'Bu cihaz', null);

/// Filtre uygulamayan, herkese açık çözücüler. Kapananlar "erişilemedi"
/// olarak görünür; liste buradan güncellenir.
const publicDnsServers = <DnsServer>[
  DnsServer(
    'Google',
    'ABD (global)',
    '8.8.8.8',
    doh: 'https://dns.google/resolve',
  ),
  DnsServer(
    'Cloudflare',
    'ABD (global)',
    '1.1.1.1',
    doh: 'https://cloudflare-dns.com/dns-query',
  ),
  DnsServer('Quad9', 'İsviçre (global)', '9.9.9.9'),
  DnsServer('OpenDNS', 'ABD', '208.67.222.222'),
  DnsServer('Level3 / Lumen', 'ABD', '4.2.2.1'),
  DnsServer('Hurricane Electric', 'ABD', '74.82.42.42'),
  DnsServer('Control D', 'Kanada', '76.76.2.0'),
  DnsServer('CIRA', 'Kanada', '149.112.121.10'),
  DnsServer('DNS4EU', 'Avrupa Birliği', '86.54.11.100'),
  DnsServer('AdGuard', 'Kıbrıs', '94.140.14.140'),
  DnsServer('Türk Telekom', 'Türkiye', '195.175.39.39'),
  DnsServer('Yandex', 'Rusya', '77.88.8.8'),
  DnsServer('AliDNS', 'Çin', '223.5.5.5'),
  DnsServer('114DNS', 'Çin', '114.114.114.114'),
  DnsServer('DNSPod', 'Çin', '119.29.29.29'),
  DnsServer('Quad101', 'Tayvan', '101.101.101.101'),
  DnsServer('KT', 'Güney Kore', '168.126.63.1'),
];

enum DnsStatus {
  /// Kayıt bulundu.
  ok,

  /// İsim yok (NXDOMAIN) ya da bu türde kayıt yok.
  notFound,

  /// Sunucu hata döndü (SERVFAIL, REFUSED…).
  serverError,

  /// Sunucuya ulaşılamadı / cevap gelmedi.
  unreachable,

  /// Bu sunucu bu kayıt türünü sorgulayamıyor (cihaz DNS'i yalnızca
  /// A / AAAA / PTR sorabilir).
  unsupported,
}

class DnsAnswer {
  const DnsAnswer({
    required this.server,
    required this.status,
    this.values = const [],
    this.records = const [],
    this.elapsed,
    this.detail,
    this.via,
  });

  final DnsServer server;
  final DnsStatus status;

  /// İstenen türdeki kayıt değerleri (sıralı, tekrarsız).
  final List<String> values;
  final List<DnsRecord> records;
  final Duration? elapsed;

  /// NXDOMAIN, SERVFAIL, hata mesajı vb.
  final String? detail;

  /// "UDP", "TCP", "HTTPS", "sistem".
  final String? via;

  int? get ttl {
    for (final r in records) {
      return r.ttl;
    }
    return null;
  }

  /// İstenen kayda giden CNAME zinciri (varsa).
  List<String> get cnameChain => [
        for (final r in records)
          if (r.type == DnsType.cname.code) r.value,
      ];

  /// Karşılaştırmaya katılır mı? (ulaşılamayanlar ayrı gösterilir)
  bool get answered =>
      status != DnsStatus.unreachable && status != DnsStatus.unsupported;
}

/// Aynı cevabı veren sunucular.
class DnsGroup {
  DnsGroup(this.status, this.values, this.answers);

  final DnsStatus status;
  final List<String> values;
  final List<DnsAnswer> answers;

  bool get includesSystem => answers.any((a) => a.server.isSystem);
}

class DnsSummary {
  DnsSummary(this.groups, this.failed);

  /// Cevap verenler, cevaba göre gruplu (en kalabalık önce).
  final List<DnsGroup> groups;

  /// Ulaşılamayan / sorgulanamayan sunucular.
  final List<DnsAnswer> failed;

  /// Cevap veren herkes aynı şeyi mi söylüyor?
  bool get consistent => groups.length <= 1;
}

DnsSummary summarizeDns(List<DnsAnswer> answers) {
  final groups = <String, DnsGroup>{};
  final failed = <DnsAnswer>[];
  for (final a in answers) {
    if (!a.answered) {
      failed.add(a);
      continue;
    }
    final key = switch (a.status) {
      DnsStatus.ok => 'ok:${a.values.map((v) => v.toLowerCase()).join('|')}',
      DnsStatus.notFound => 'notFound',
      _ => 'error',
    };
    groups
        .putIfAbsent(key, () => DnsGroup(a.status, a.values, []))
        .answers
        .add(a);
  }
  int rank(DnsStatus s) => s == DnsStatus.ok ? 0 : 1;
  final list = groups.values.toList()
    ..sort((x, y) {
      final c = rank(x.status).compareTo(rank(y.status));
      return c != 0 ? c : y.answers.length.compareTo(x.answers.length);
    });
  return DnsSummary(list, failed);
}

/// [name] bir IP ise ters (PTR) sorgu yapılır ve [type] yok sayılır.
/// Cevaplar geldikçe akışa düşer; hepsi bitince akış kapanır.
Stream<DnsAnswer> checkDns(
  String name,
  DnsType type, {
  List<DnsServer> servers = const [systemDnsServer, ...publicDnsServers],
  Duration timeout = const Duration(milliseconds: 2500),
}) {
  final ip = InternetAddress.tryParse(name);
  final qType = ip != null ? DnsType.ptr : type;
  final qName = ip != null ? reverseName(ip) : name;
  final out = StreamController<DnsAnswer>();
  Future.wait([
    for (final s in servers)
      (s.isSystem
              ? _askSystem(s, name, ip, qType)
              : _askServer(s, qName, qType, timeout))
          .then(out.add),
  ]).whenComplete(out.close);
  return out.stream;
}

Future<DnsAnswer> _askServer(
  DnsServer s,
  String name,
  DnsType type,
  Duration timeout,
) async {
  final sw = Stopwatch()..start();
  DnsMessage m;
  String via = 'UDP';
  try {
    m = await dnsQuery(InternetAddress(s.address!), name, type,
        timeout: timeout);
  } catch (e) {
    if (s.doh == null) {
      return DnsAnswer(
        server: s,
        status: DnsStatus.unreachable,
        elapsed: sw.elapsed,
        detail: _errorText(e),
      );
    }
    try {
      via = 'HTTPS';
      m = await dnsQueryDoh(Uri.parse(s.doh!), name, type);
    } catch (e2) {
      return DnsAnswer(
        server: s,
        status: DnsStatus.unreachable,
        elapsed: sw.elapsed,
        detail: _errorText(e2),
      );
    }
  }
  sw.stop();
  if (m.rcode == DnsRcode.nxDomain) {
    return DnsAnswer(
      server: s,
      status: DnsStatus.notFound,
      elapsed: sw.elapsed,
      detail: 'NXDOMAIN (böyle bir isim yok)',
      via: via,
    );
  }
  if (m.rcode != DnsRcode.noError) {
    return DnsAnswer(
      server: s,
      status: DnsStatus.serverError,
      elapsed: sw.elapsed,
      detail: DnsRcode.label(m.rcode),
      via: via,
    );
  }
  final values = _sortedValues(
    type,
    m.answers.where((r) => r.type == type.code).map((r) => r.value),
  );
  return DnsAnswer(
    server: s,
    status: values.isEmpty ? DnsStatus.notFound : DnsStatus.ok,
    values: values,
    records: m.answers,
    elapsed: sw.elapsed,
    detail: values.isEmpty ? 'bu türde kayıt yok' : null,
    via: via,
  );
}

Future<DnsAnswer> _askSystem(
  DnsServer s,
  String name,
  InternetAddress? ip,
  DnsType type,
) async {
  final sw = Stopwatch()..start();
  try {
    if (ip != null) {
      final r = await ip.reverse().timeout(const Duration(seconds: 8));
      sw.stop();
      if (r.host == ip.address) {
        return DnsAnswer(
          server: s,
          status: DnsStatus.notFound,
          elapsed: sw.elapsed,
          detail: 'ters kayıt yok',
          via: 'sistem',
        );
      }
      return DnsAnswer(
        server: s,
        status: DnsStatus.ok,
        values: [r.host],
        elapsed: sw.elapsed,
        via: 'sistem',
      );
    }
    if (type != DnsType.a && type != DnsType.aaaa) {
      return DnsAnswer(
        server: s,
        status: DnsStatus.unsupported,
        detail: 'cihaz DNS\'i yalnızca A / AAAA sorgulayabiliyor',
      );
    }
    final list = await InternetAddress.lookup(
      name,
      type: type == DnsType.a
          ? InternetAddressType.IPv4
          : InternetAddressType.IPv6,
    ).timeout(const Duration(seconds: 8));
    sw.stop();
    final values = _sortedValues(type, list.map((a) => a.address));
    return DnsAnswer(
      server: s,
      status: values.isEmpty ? DnsStatus.notFound : DnsStatus.ok,
      values: values,
      elapsed: sw.elapsed,
      via: 'sistem',
    );
  } on TimeoutException {
    return DnsAnswer(
      server: s,
      status: DnsStatus.unreachable,
      elapsed: sw.elapsed,
      detail: 'zaman aşımı',
    );
  } on SocketException catch (e) {
    return DnsAnswer(
      server: s,
      status: DnsStatus.notFound,
      elapsed: sw.elapsed,
      detail: e.osError?.message ?? e.message,
      via: 'sistem',
    );
  }
}

List<String> _sortedValues(DnsType type, Iterable<String> values) {
  final list = values.toSet().toList();
  if (type == DnsType.a) {
    list.sort(compareAddresses);
  } else if (type == DnsType.mx) {
    int pref(String v) => int.tryParse(v.split(' ').first) ?? 0;
    list.sort((a, b) {
      final c = pref(a).compareTo(pref(b));
      return c != 0 ? c : a.compareTo(b);
    });
  } else {
    list.sort();
  }
  return list;
}

String _errorText(Object e) => switch (e) {
      TimeoutException() => 'yanıt yok (zaman aşımı)',
      SocketException(:final osError?) => osError.message,
      SocketException(:final message) => message,
      _ => e.toString(),
    };
