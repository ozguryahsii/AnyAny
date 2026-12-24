/// Servis yanıtlarından yazılım adı ve sürümü çıkarır.
///
/// Yalnız sunucunun kendi gönderdiği metne bakar (SSH/FTP/SMTP karşılaması,
/// HTTP başlıkları, sayfanın ilk 64 KB'ı, MySQL el sıkışması). Güvenlik açığı
/// hakkında hiçbir yargıda bulunmaz.
library;

import 'products.dart';

class Tech {
  const Tech(
      {required this.product, required this.name, this.version, this.distro});

  /// Ortak listedeki `id`; listede yoksa sunucunun bildirdiği ad.
  final String product;

  /// Ekranda gösterilecek ad.
  final String name;

  /// Sunucunun bildirdiği sürüm (gizliyse null).
  final String? version;

  /// Karşılamadan anlaşılan dağıtım: ubuntu, debian, rhel...
  final String? distro;

  bool get known => productById(product) != null;

  String get label => version == null ? name : '$name $version';

  factory Tech.fromJson(Map<String, Object?> j) => Tech(
        product: j['product'] as String? ?? '',
        name: j['name'] as String? ?? j['product'] as String? ?? '',
        version: j['version'] as String?,
        distro: j['distro'] as String?,
      );

  Map<String, Object?> toJson() => {
        'product': product,
        'name': name,
        if (version != null) 'version': version,
        if (distro != null) 'distro': distro,
      };

  @override
  bool operator ==(Object other) =>
      other is Tech &&
      other.product == product &&
      other.version == version &&
      other.distro == distro;

  @override
  int get hashCode => Object.hash(product, version, distro);

  @override
  String toString() => distro == null ? label : '$label ($distro)';
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

final Map<String, KnownProduct> _byAlias = {
  for (final p in knownProducts) ...{
    _norm(p.id): p,
    for (final a in p.aliases) _norm(a): p,
  },
};

final Map<String, KnownProduct> _byId = {
  for (final p in knownProducts) p.id: p,
};

KnownProduct? productById(String id) => _byId[id];

/// Sunucunun bildirdiği adı ortak listedeki ürünle eşleştirir. Büyük küçük
/// harf ve noktalama fark etmez.
KnownProduct? matchProduct(String raw) => _byAlias[_norm(raw)];

final _versionHead = RegExp(r'^\d+(?:\.\d+)*(?:[a-zA-Z]+\d*)?');
final _versionOk = RegExp(r'^[A-Za-z0-9._\-+:~]{1,32}$');
final _nameOk = RegExp(r'^[A-Za-z0-9 ._\-+/]{1,64}$');

/// "8.1.2-1ubuntu2.14" -> "8.1.2"; "9.6p1" -> "9.6p1".
String? cleanVersion(String? raw) {
  if (raw == null) return null;
  final m = _versionHead.firstMatch(raw.trim());
  final v = m?.group(0);
  return v != null && _versionOk.hasMatch(v) ? v : null;
}

/// Metinde geçen dağıtım adını bulur.
String? detectDistro(String text) {
  final t = text.toLowerCase();
  if (t.contains('ubuntu')) return 'ubuntu';
  if (t.contains('raspbian') ||
      t.contains('debian') ||
      RegExp(r'deb\d+u').hasMatch(t)) {
    return 'debian';
  }
  if (t.contains('centos')) return 'centos';
  if (t.contains('red hat') ||
      t.contains('rhel') ||
      RegExp(r'\.el\d').hasMatch(t)) {
    return 'rhel';
  }
  if (t.contains('rocky')) return 'rocky';
  if (t.contains('almalinux')) return 'almalinux';
  if (t.contains('fedora')) return 'fedora';
  if (t.contains('alpine')) return 'alpine';
  if (t.contains('freebsd')) return 'freebsd';
  if (t.contains('suse')) return 'suse';
  if (t.contains('amzn') || t.contains('amazon linux')) return 'amazon';
  return null;
}

/// Ortak listede olmayan ama sürümsüz de olsa gösterilmeye değer ürünler.
/// Bağlantıya bu adla (listede olmayan ad olarak) gider.
const _appliances = {
  'bigip': 'F5 BIG-IP',
  'f5bigip': 'F5 BIG-IP',
};

class _Collector {
  final _items = <String, Tech>{};

  /// [raw] listede yoksa yalnız sürümü biliniyorsa ([allowUnknown]) eklenir.
  void add(String raw, String? version,
      {String? distro, bool allowUnknown = false, String? productId}) {
    final p = productId != null ? productById(productId) : matchProduct(raw);
    final v = cleanVersion(version);
    var name = raw.trim();
    final appliance = p == null ? _appliances[_norm(name)] : null;
    if (appliance != null) name = appliance;
    if (p == null && appliance == null) {
      if (!allowUnknown || v == null || !_nameOk.hasMatch(name)) return;
      if (RegExp(r'^\d').hasMatch(name)) return;
    }
    final id = p?.id ?? name;
    final tech = Tech(
      product: id,
      name: p?.name ?? name,
      version: v,
      distro: distro,
    );
    final old = _items[id];
    if (old == null ||
        (old.version == null && v != null) ||
        (old.distro == null && distro != null && old.version == v)) {
      _items[id] = tech;
    }
  }

  List<Tech> get list => _items.values.toList();
}

/// Sunucunun gönderdiği metinden yazılımları çıkarır. [text] latin1 ile
/// çözülmüş ham yanıttır (HTTP'de başlıklar ve gövde birlikte).
List<Tech> detectTechs(String text) {
  final c = _Collector();
  if (text.startsWith('SSH-')) {
    _ssh(text, c);
  } else if (text.startsWith('HTTP/')) {
    _http(text, c);
  } else {
    _greeting(text, c);
  }
  return c.list;
}

void _ssh(String text, _Collector c) {
  final line = text.split(RegExp(r'\r?\n')).first;
  final m = RegExp(r'^SSH-[\d.]+-(\S+)(?:\s+(.*))?').firstMatch(line);
  if (m == null) return;
  final soft = m.group(1)!;
  final comment = m.group(2) ?? '';
  if (soft.toUpperCase().startsWith('ROSSSH')) {
    c.add('routeros', null, productId: 'mikrotik-routeros');
    return;
  }
  final sv = RegExp(r'^(.*?)[_-](\d.*)$').firstMatch(soft);
  final name = sv?.group(1) ?? soft;
  final version = sv?.group(2);
  c.add(name.replaceAll('_', ' '), version,
      distro: detectDistro(comment), allowUnknown: true);
}

Map<String, List<String>> _headers(String head) {
  final out = <String, List<String>>{};
  for (final line in head.split(RegExp(r'\r?\n')).skip(1)) {
    final i = line.indexOf(':');
    if (i <= 0) continue;
    out
        .putIfAbsent(line.substring(0, i).trim().toLowerCase(), () => [])
        .add(line.substring(i + 1).trim());
  }
  return out;
}

/// "Apache/2.4.41 (Ubuntu) OpenSSL/1.1.1f PHP/7.4.3" gibi ürün listeleri.
void _productTokens(String value, _Collector c, {bool commas = false}) {
  final distro = detectDistro(value);
  final withoutComments = value.replaceAll(RegExp(r'\([^)]*\)'), ' ');
  final tokens = withoutComments
      .split(commas ? RegExp(r'[,\s]+') : RegExp(r'\s+'))
      .where((t) => t.isNotEmpty);
  for (final t in tokens) {
    final slash = t.indexOf('/');
    final name = slash < 0 ? t : t.substring(0, slash);
    final version = slash < 0 ? null : t.substring(slash + 1);
    if (_norm(name) == 'apachecoyote') {
      // Coyote'nin "1.1" değeri HTTP sürümüdür, Tomcat sürümü değil.
      c.add(name, null);
      continue;
    }
    c.add(name, version,
        distro: version != null && detectDistro(version) != null
            ? detectDistro(version)
            : distro,
        allowUnknown: true);
  }
}

void _http(String text, _Collector c) {
  final split = text.indexOf(RegExp(r'\r?\n\r?\n'));
  final head = split < 0 ? text : text.substring(0, split);
  final body = split < 0 ? '' : text.substring(split);
  final h = _headers(head);

  for (final v in h['server'] ?? const <String>[]) {
    _productTokens(v, c);
  }
  for (final v in h['x-powered-by'] ?? const <String>[]) {
    _productTokens(v, c, commas: true);
  }
  if (h.containsKey('x-aspnet-version') ||
      h.containsKey('x-aspnetmvc-version')) {
    // Bu başlıklar .NET Framework sürümünü verir, ASP.NET Core'u değil.
    c.add('asp.net', null);
  }
  for (final v in h['x-jenkins'] ?? const <String>[]) {
    c.add('jenkins', v);
  }
  for (final v in h['x-generator'] ?? const <String>[]) {
    _generator(v, c);
  }
  for (final v in h['set-cookie'] ?? const <String>[]) {
    final name = v.split('=').first.trim().toLowerCase();
    if (name == 'phpsessid') c.add('php', null);
    if (name.startsWith('wordpress_') || name.startsWith('wp-settings')) {
      c.add('wordpress', null);
    }
    if (name.startsWith('grafana_')) c.add('grafana', null);
    if (name == '_gitlab_session') c.add('gitlab', null);
  }
  _body(body, c);
}

/// `<meta name="generator" content="WordPress 6.4.2">` gibi değerler.
void _generator(String value, _Collector c) {
  final m = RegExp(r'^([A-Za-z][A-Za-z!.\- ]*?)[\s/v]*(\d[\w.\-]*)?(?:\s|$|\()')
      .firstMatch(value.trim());
  if (m == null) return;
  final name = m.group(1)!.replaceAll('!', '').trim();
  c.add(name, m.group(2));
}

String? _first(RegExp re, String s, [int group = 1]) =>
    re.firstMatch(s)?.group(group);

void _body(String body, _Collector c) {
  if (body.isEmpty) return;
  final lower = body.toLowerCase();
  final title =
      _first(RegExp(r'<title[^>]*>([^<]{0,200})', caseSensitive: false), body)
              ?.toLowerCase() ??
          '';

  for (final m in RegExp(
    r'''<meta\b[^>]*\bname\s*=\s*["']generator["'][^>]*\bcontent\s*=\s*["']([^"']+)''',
    caseSensitive: false,
  ).allMatches(body)) {
    _generator(m.group(1)!, c);
  }
  for (final m in RegExp(
    r'''<meta\b[^>]*\bcontent\s*=\s*["']([^"']+)["'][^>]*\bname\s*=\s*["']generator["']''',
    caseSensitive: false,
  ).allMatches(body)) {
    _generator(m.group(1)!, c);
  }

  if (lower.contains('/wp-content/') || lower.contains('/wp-includes/')) {
    c.add(
        'wordpress',
        _first(
            RegExp(r'wp-includes/[^"\x27?]+\?ver=(\d+\.\d+(?:\.\d+)?)'), body));
  }
  if (lower.contains('/sites/default/files/') ||
      lower.contains('drupal-settings-json')) {
    c.add('drupal', null);
  }
  if (lower.contains('/media/jui/') || lower.contains('/media/system/js/')) {
    c.add('joomla', null);
  }

  if (RegExp(r'''src\s*=\s*["'][^"']*jquery''', caseSensitive: false)
      .hasMatch(body)) {
    c.add(
      'jquery',
      _first(
              RegExp(
                  r'jquery[.\-](\d+\.\d+(?:\.\d+)?)(?:\.slim)?(?:\.min)?\.js',
                  caseSensitive: false),
              body) ??
          _first(RegExp(r'/jquery/(\d+\.\d+\.\d+)/', caseSensitive: false),
              body) ??
          _first(
              RegExp(r'jquery@(\d+\.\d+\.\d+)', caseSensitive: false), body) ??
          _first(
              RegExp(
                  r'jquery(?:\.slim)?(?:\.min)?\.js\?ver=(\d+\.\d+(?:\.\d+)?)',
                  caseSensitive: false),
              body),
    );
  }
  if (RegExp(r'bootstrap(?:\.bundle)?(?:\.min)?\.(?:css|js)',
          caseSensitive: false)
      .hasMatch(body)) {
    c.add(
      'bootstrap',
      _first(RegExp(r'bootstrap[@/](\d+\.\d+\.\d+)', caseSensitive: false),
              body) ??
          _first(RegExp(r'Bootstrap v(\d+\.\d+\.\d+)'), body) ??
          _first(
              RegExp(
                  r'bootstrap(?:\.bundle)?(?:\.min)?\.(?:css|js)\?ver=(\d+\.\d+(?:\.\d+)?)',
                  caseSensitive: false),
              body),
    );
  }

  final tomcat = RegExp(r'Apache Tomcat/(\d[\w.\-]*)').firstMatch(body);
  if (tomcat != null) c.add('apache-tomcat', tomcat.group(1));

  if (title.startsWith('grafana') || lower.contains('grafanabootdata')) {
    c.add('grafana', _first(RegExp(r'"version"\s*:\s*"(\d+\.\d+\.\d+)'), body));
  }
  if (lower.contains('you know, for search') ||
      lower.contains('lucene_version')) {
    c.add('elasticsearch',
        _first(RegExp(r'"number"\s*:\s*"(\d[\w.\-]*)"'), body));
  }
  if (RegExp(r'content\s*=\s*"gitlab"', caseSensitive: false).hasMatch(body)) {
    c.add('gitlab', null);
  }
  if (title.startsWith('rabbitmq management')) c.add('rabbitmq', null);
  if (title.contains('routeros') || RegExp(r'RouterOS v\d').hasMatch(body)) {
    c.add('routeros', _first(RegExp(r'RouterOS v(\d[\d.]*)'), body),
        productId: 'mikrotik-routeros');
  }
  if (title.contains('vmware esxi')) {
    c.add('esxi', null, productId: 'vmware-esxi');
  }
  if (title.contains('fortigate') || lower.contains('/remote/login?lang=')) {
    c.add('fortios', null);
  }
  if (lower.contains('<title>iis windows server') ||
      lower.contains('iisstart.png')) {
    c.add('microsoft-iis', null);
  }
  if (title.contains('jenkins') && lower.contains('/static/')) {
    c.add('jenkins', null);
  }
}

/// FTP, SMTP, POP3, IMAP ve benzeri karşılama satırları.
void _greeting(String text, _Collector c) {
  final head = text.length > 2048 ? text.substring(0, 2048) : text;
  final distro = detectDistro(head);
  void rule(String pattern, String id) {
    final m = RegExp(pattern, caseSensitive: false).firstMatch(head);
    if (m != null) {
      c.add(id, m.groupCount >= 1 ? m.group(1) : null,
          productId: id, distro: distro);
    }
  }

  rule(r'vsftpd\s+(\d[\w.]*)', 'vsftpd');
  rule(r'proftpd\s+(\d[\w.]*)', 'proftpd');
  rule(r'pure-ftpd', 'pure-ftpd');
  rule(r'\bexim\s+(\d[\w.]*)', 'exim');
  rule(r'\bpostfix\b', 'postfix');
  rule(r'\bdovecot\b', 'dovecot');
  rule(r'mikrotik(?:\s+ftp\s+server)?\s*\(?(?:mikrotik\s+)?(\d+\.\d+[\d.]*)',
      'mikrotik-routeros');
  if (head.startsWith('-NOAUTH') ||
      head.contains('-ERR wrong number of arguments') ||
      head.contains("-ERR unknown command")) {
    c.add('redis', null, productId: 'redis');
  }
}

/// MySQL/MariaDB el sıkışma paketindeki sürüm. Paket yapısı: 3 bayt uzunluk,
/// 1 bayt sıra, 0x0a protokol, sonra NUL ile biten sürüm metni.
Tech? mysqlHandshakeTech(List<int> data) {
  if (data.length < 8 || data[4] != 0x0a) return null;
  final end = data.indexOf(0, 5);
  if (end < 6 || end > 5 + 64) return null;
  final raw = String.fromCharCodes(data.sublist(5, end));
  if (!RegExp(r'^\d+\.\d+').hasMatch(raw)) return null;
  final distro = detectDistro(raw);
  var v = raw;
  // MariaDB eski istemciler için sürümün önüne "5.5.5-" koyar.
  if (v.startsWith('5.5.5-')) v = v.substring(6);
  final maria = v.toLowerCase().contains('mariadb');
  final p = productById(maria ? 'mariadb' : 'mysql')!;
  return Tech(
    product: p.id,
    name: p.name,
    version: cleanVersion(v),
    distro: distro,
  );
}

/// İki listeyi birleştirir; aynı ürün iki kez geçerse sürümü bilineni tutar.
List<Tech> mergeTechs(List<Tech> a, List<Tech> b) {
  final out = <String, Tech>{};
  for (final t in [...a, ...b]) {
    final old = out[t.product];
    if (old == null || (old.version == null && t.version != null)) {
      out[t.product] = t;
    }
  }
  return out.values.toList();
}
