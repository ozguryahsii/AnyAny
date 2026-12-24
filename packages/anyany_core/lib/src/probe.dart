/// Düşük seviye ağ işlemleri: TCP connect, banner okuma, TLS, ters DNS.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'ports.dart';
import 'tech.dart';

const _refusedCodes = {61, 111, 10061}; // macOS/iOS, Linux/Android, Windows
const _resourceCodes = {24, 23, 55, 105, 10024, 10055}; // EMFILE/ENFILE/ENOBUFS

/// Tek bir TCP portuna bağlanmayı dener.
///
/// * Bağlantı kurulursa [PortState.open].
/// * Karşı taraf reddederse (RST) [PortState.closed] — host canlıdır.
/// * Zaman aşımı / erişilemez ise [PortState.filtered].
Future<PortResult> probePort(
  InternetAddress address,
  int port,
  Duration timeout,
) async {
  for (var attempt = 0;; attempt++) {
    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(address, port, timeout: timeout);
      final latency = sw.elapsed;
      socket.destroy();
      return PortResult(port: port, state: PortState.open, latency: latency);
    } on SocketException catch (e) {
      final code = e.osError?.errorCode;
      if (code != null && _resourceCodes.contains(code) && attempt < 6) {
        // Açık dosya/soket limiti doldu: kısa bekleyip tekrar dene.
        await Future<void>.delayed(Duration(milliseconds: 50 * (attempt + 1)));
        continue;
      }
      final refused = (code != null && _refusedCodes.contains(code)) ||
          e.message.toLowerCase().contains('refused');
      return PortResult(
        port: port,
        state: refused ? PortState.closed : PortState.filtered,
        latency: refused ? sw.elapsed : null,
      );
    } catch (_) {
      return PortResult(port: port, state: PortState.filtered);
    }
  }
}

const tlsPorts = {
  443, 465, 636, 853, 990, 993, 995, 2083, 2376, 4443, 5001, 5986, 6443, //
  7443, 8443, 8834, 9443, 10250,
};

const _httpOverTlsPorts = {
  443,
  2083,
  4443,
  5001,
  5986,
  6443,
  7443,
  8443,
  8834,
  9443,
  10250,
};

const httpPorts = {
  80, 81, 2375, 3000, 5000, 5601, 5984, 7070, 8000, 8008, 8080, 8081, 8086, //
  8088, 8123, 8181, 8888, 9000, 9090, 9091, 9200, 10000, 15672, 32400,
};

/// Açık bir porttan servis bilgisi toplamaya çalışır. Hata durumunda
/// port tabanlı servis adıyla döner; asla exception fırlatmaz.
Future<ServiceInfo> grabService(
  InternetAddress address,
  int port, {
  String? hostName,
  Duration timeout = const Duration(milliseconds: 1500),
}) async {
  final fallback = ServiceInfo(name: serviceNameForPort(port));
  try {
    if (tlsPorts.contains(port)) {
      return await _grabTls(address, port, hostName, timeout) ?? fallback;
    }
    return await _grabPlain(address, port, hostName, timeout) ?? fallback;
  } catch (_) {
    return fallback;
  }
}

Future<ServiceInfo?> _grabPlain(
  InternetAddress address,
  int port,
  String? hostName,
  Duration timeout,
) async {
  final host = hostName ?? address.address;
  final socket = await Socket.connect(address, port, timeout: timeout);
  List<int> data;
  try {
    final reader = _Reader(socket);
    if (httpPorts.contains(port)) {
      socket.add(_httpGet(host, '/'));
      data = await reader.readAll(timeout);
    } else {
      // Önce sunucunun kendini tanıtmasını bekle (SSH, FTP, SMTP...).
      data = await reader.read(timeout);
      if (data.isEmpty) {
        // Sessiz kaldıysa HTTP olabilir.
        socket.add(_httpGet(host, '/'));
        data = await reader.readAll(timeout);
      }
    }
  } finally {
    socket.destroy();
  }
  if (data.isEmpty) return null;
  final info = identify(port, data);
  if (info.name != 'http') return info;
  final more = await _followRedirects(data, address, host, port,
      tls: false, timeout: timeout);
  return more.isEmpty
      ? info
      : ServiceInfo(
          name: info.name,
          banner: info.banner,
          tls: info.tls,
          techs: mergeTechs(info.techs, more),
        );
}

Future<ServiceInfo?> _grabTls(
  InternetAddress address,
  int port,
  String? hostName,
  Duration timeout,
) async {
  final host = hostName ?? address.address;
  Future<SecureSocket> open() async {
    final raw = await Socket.connect(address, port, timeout: timeout);
    try {
      return await SecureSocket.secure(
        raw,
        host: host,
        onBadCertificate: (_) => true,
      ).timeout(timeout * 2);
    } catch (_) {
      raw.destroy();
      rethrow;
    }
  }

  final socket = await open();
  TlsInfo? tls;
  String? banner;
  String? name = serviceNameForPort(port);
  var techs = const <Tech>[];
  final isHttp = _httpOverTlsPorts.contains(port);
  List<int> data = const [];
  try {
    final cert = socket.peerCertificate;
    tls = cert == null
        ? null
        : TlsInfo(
            subject: cert.subject,
            issuer: cert.issuer,
            validUntil: cert.endValidity,
          );
    final reader = _Reader(socket);
    if (isHttp) {
      socket.add(_httpGet(host, '/'));
      data = await reader.readAll(timeout);
    } else {
      data = await reader.read(timeout);
    }
  } finally {
    socket.destroy();
  }
  if (data.isNotEmpty) {
    final info = identify(port, data);
    banner = info.banner;
    techs = info.techs;
    name = isHttp && info.name == 'http' ? 'https' : info.name;
    if (info.name == 'http') {
      final more = await _followRedirects(data, address, host, port,
          tls: true, timeout: timeout);
      techs = mergeTechs(techs, more);
    }
  }
  return ServiceInfo(name: name, banner: banner, tls: tls, techs: techs);
}

/// Ana sayfa yönlendiriyorsa en çok üç adım izleyip yazılım ipuçlarını
/// toplar. Yalnız aynı siteye gidilir: aynı host ya da onun "www." eşi
/// (ornek.com <-> www.ornek.com). Başka bir siteye gidilmez.
Future<List<Tech>> _followRedirects(
  List<int> data,
  InternetAddress address,
  String host,
  int port, {
  required bool tls,
  required Duration timeout,
}) async {
  var techs = const <Tech>[];
  var current =
      Uri(scheme: tls ? 'https' : 'http', host: host, port: port, path: '/');
  var response = latin1.decode(data, allowInvalid: true);
  for (var hop = 0; hop < 3; hop++) {
    final next = redirectTarget(response, current, origin: host);
    if (next == null) break;
    try {
      final target = next.host.toLowerCase() == host.toLowerCase()
          ? address
          : (await resolveHost(next.host)).first;
      final bytes = await _fetch(target, next, timeout);
      if (bytes.isEmpty) break;
      response = latin1.decode(bytes, allowInvalid: true);
      techs = mergeTechs(techs, detectTechs(response));
      current = next;
    } catch (_) {
      break;
    }
  }
  return techs;
}

Future<List<int>> _fetch(
    InternetAddress address, Uri uri, Duration timeout) async {
  final raw = await Socket.connect(address, uri.port, timeout: timeout);
  Socket socket = raw;
  try {
    if (uri.scheme == 'https') {
      socket = await SecureSocket.secure(
        raw,
        host: uri.host,
        onBadCertificate: (_) => true,
      ).timeout(timeout * 2);
    }
    final reader = _Reader(socket);
    socket.add(_httpGet(
        uri.host, uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path));
    return await reader.readAll(timeout);
  } finally {
    socket.destroy();
    raw.destroy();
  }
}

/// 3xx yanıtının gösterdiği adres izlenebilirse onu döner: aynı host ya da
/// [origin]'in "www." eşi, http veya https, ve [current]'tan farklı.
Uri? redirectTarget(String response, Uri current, {required String origin}) {
  if (!RegExp(r'^HTTP/\S+\s+30[1278]\b').hasMatch(response)) return null;
  final loc =
      RegExp(r'^location:\s*(\S+)', caseSensitive: false, multiLine: true)
          .firstMatch(response)
          ?.group(1);
  if (loc == null) return null;
  final Uri target;
  try {
    target = current.resolve(loc);
  } catch (_) {
    return null;
  }
  if (target.scheme != 'http' && target.scheme != 'https') return null;
  final o = origin.toLowerCase();
  final h = target.host.toLowerCase();
  final bare = o.startsWith('www.') ? o.substring(4) : o;
  if (h != o && h != bare && h != 'www.$bare') return null;
  final path = target.path.isEmpty ? '/' : target.path;
  final normalized = target.replace(path: path);
  if (normalized.toString() == current.toString()) return null;
  if (path.length > 512 ||
      RegExp(r'[\x00-\x20\x7f]').hasMatch(target.toString())) {
    return null;
  }
  return normalized;
}

List<int> _httpGet(String host, String path) => latin1.encode(
    'GET $path HTTP/1.0\r\nHost: ${_hostHeader(host)}\r\nUser-Agent: AnyAny\r\n'
    'Accept: text/html,*/*\r\nConnection: close\r\n\r\n');

String _hostHeader(String host) =>
    host.contains(':') && !host.startsWith('[') ? '[$host]' : host;

/// Sayfanın en çok bu kadarı okunur.
const _maxResponse = 65536;

/// Soketten gelen ilk baytları sınırlı süre ve boyutta toplar.
class _Reader {
  _Reader(Stream<List<int>> stream) {
    stream.listen(
      (chunk) {
        if (_buf.length < _maxResponse) _buf.addAll(chunk);
        if (_buf.length >= _maxResponse) {
          _done = true;
          _wake();
        } else if (_buf.length >= 4096) {
          _wake();
        }
      },
      onDone: () {
        _done = true;
        _wake();
      },
      onError: (_) {
        _done = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  final _buf = <int>[];
  var _done = false;
  Completer<void>? _waiter;
  int _consumed = 0;

  void _wake() {
    final w = _waiter;
    if (w != null && !w.isCompleted) w.complete();
  }

  /// [timeout] boyunca veya ilk veri geldikten kısa süre sonra döner.
  Future<List<int>> read(Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (_buf.length > _consumed) {
        // Veri gelmeye başladı; devamı için kısa bir süre daha bekle.
        await Future<void>.delayed(const Duration(milliseconds: 150));
        break;
      }
      _waiter = Completer<void>();
      await _waiter!.future
          .timeout(const Duration(milliseconds: 100), onTimeout: () {});
    }
    final out = _buf.sublist(_consumed);
    _consumed = _buf.length;
    return out;
  }

  /// Bağlantı kapanana, [_maxResponse] dolana ya da süre bitene kadar okur.
  /// Veri geldikçe süre uzar ama toplam [timeout]'un üç katını geçmez.
  Future<List<int>> readAll(Duration timeout) async {
    final hard = DateTime.now().add(timeout * 3);
    var idle = DateTime.now().add(timeout);
    var seen = _buf.length;
    while (!_done) {
      final now = DateTime.now();
      if (now.isAfter(hard) || now.isAfter(idle)) break;
      _waiter = Completer<void>();
      await _waiter!.future
          .timeout(const Duration(milliseconds: 100), onTimeout: () {});
      if (_buf.length > seen) {
        seen = _buf.length;
        idle = DateTime.now().add(const Duration(milliseconds: 800));
      }
    }
    final out = _buf.sublist(_consumed);
    _consumed = _buf.length;
    return out;
  }
}

/// Ham yanıttan servis adı ve okunabilir banner çıkarır.
ServiceInfo identify(int port, List<int> data) {
  final mysql = mysqlHandshakeTech(data);
  if (mysql != null) {
    return ServiceInfo(name: 'mysql', banner: mysql.toString(), techs: [mysql]);
  }
  final info = _identify(port, data);
  final techs = detectTechs(latin1.decode(data, allowInvalid: true));
  return techs.isEmpty
      ? info
      : ServiceInfo(name: info.name, banner: info.banner, techs: techs);
}

ServiceInfo _identify(int port, List<int> data) {
  final text = latin1.decode(data, allowInvalid: true);
  final firstLine = _clean(text.split(RegExp(r'\r?\n')).first);
  final lower = text.toLowerCase();

  if (data.isNotEmpty && data.first == 0xFF) {
    // Telnet seçenek pazarlığı (IAC) ile başlıyor.
    final rest = _clean(
      String.fromCharCodes(data.where((b) => b >= 0x20 && b < 0x7F)),
    );
    return ServiceInfo(name: 'telnet', banner: rest.isEmpty ? null : rest);
  }
  if (text.startsWith('SSH-')) {
    return ServiceInfo(name: 'ssh', banner: firstLine);
  }
  if (text.startsWith('HTTP/')) {
    final server =
        RegExp(r'^server:\s*(.+)$', caseSensitive: false, multiLine: true)
            .firstMatch(text)
            ?.group(1);
    final status = firstLine.replaceFirst(RegExp(r'^HTTP/\S+\s*'), '');
    return ServiceInfo(
      name: 'http',
      banner: server != null ? '${_clean(server)} ($status)' : status,
    );
  }
  if (text.startsWith('RFB ')) {
    return ServiceInfo(name: 'vnc', banner: firstLine);
  }
  if (text.startsWith('+OK')) {
    return ServiceInfo(name: 'pop3', banner: firstLine);
  }
  if (text.startsWith('* OK')) {
    return ServiceInfo(name: 'imap', banner: firstLine);
  }
  if (text.startsWith('-ERR') || text.startsWith('-NOAUTH')) {
    return ServiceInfo(name: 'redis', banner: firstLine);
  }
  if (RegExp(r'^220[ -]').hasMatch(text)) {
    final name = lower.contains('ftp')
        ? 'ftp'
        : (lower.contains('smtp') || lower.contains('mail'))
            ? 'smtp'
            : serviceNameForPort(port) ?? 'ftp/smtp';
    return ServiceInfo(name: name, banner: firstLine);
  }
  if (lower.contains('mysql') || lower.contains('mariadb')) {
    final ver = RegExp(r'(\d+\.\d+\.\d+[\w.-]*)').firstMatch(text)?.group(1);
    return ServiceInfo(
        name: 'mysql', banner: ver != null ? 'MySQL $ver' : null);
  }
  return ServiceInfo(
    name: serviceNameForPort(port),
    banner: firstLine.isEmpty ? null : firstLine,
  );
}

String _clean(String s) {
  final printable = s.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
  return printable.length > 120
      ? '${printable.substring(0, 117)}...'
      : printable;
}

/// IP adresinin ters DNS (PTR) kaydını bulur; yoksa null.
Future<String?> reverseLookup(String ip,
    {Duration timeout = const Duration(seconds: 2)}) async {
  try {
    final r = await InternetAddress(ip).reverse().timeout(timeout);
    return r.host == ip ? null : r.host;
  } catch (_) {
    return null;
  }
}

/// DNS adını çözer; IPv4 adresleri önce gelir.
Future<List<InternetAddress>> resolveHost(String host) async {
  final literal = InternetAddress.tryParse(host);
  if (literal != null) return [literal];
  final list =
      await InternetAddress.lookup(host).timeout(const Duration(seconds: 8));
  list.sort((a, b) {
    final x = a.type == InternetAddressType.IPv4 ? 0 : 1;
    final y = b.type == InternetAddressType.IPv4 ? 0 : 1;
    return x - y;
  });
  return list;
}
