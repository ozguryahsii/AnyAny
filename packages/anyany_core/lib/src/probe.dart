/// Düşük seviye ağ işlemleri: TCP connect, banner okuma, TLS, ters DNS.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'ports.dart';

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
  final socket = await Socket.connect(address, port, timeout: timeout);
  try {
    final reader = _Reader(socket);
    List<int> data;
    if (httpPorts.contains(port)) {
      socket.add(_httpHead(hostName ?? address.address));
      data = await reader.read(timeout);
    } else {
      // Önce sunucunun kendini tanıtmasını bekle (SSH, FTP, SMTP...).
      data = await reader.read(timeout);
      if (data.isEmpty) {
        // Sessiz kaldıysa HTTP olabilir.
        socket.add(_httpHead(hostName ?? address.address));
        data = await reader.read(timeout);
      }
    }
    if (data.isEmpty) return null;
    return identify(port, data);
  } finally {
    socket.destroy();
  }
}

Future<ServiceInfo?> _grabTls(
  InternetAddress address,
  int port,
  String? hostName,
  Duration timeout,
) async {
  final raw = await Socket.connect(address, port, timeout: timeout);
  SecureSocket? socket;
  try {
    socket = await SecureSocket.secure(
      raw,
      host: hostName ?? address.address,
      onBadCertificate: (_) => true,
    ).timeout(timeout * 2);
    final cert = socket.peerCertificate;
    final tls = cert == null
        ? null
        : TlsInfo(
            subject: cert.subject,
            issuer: cert.issuer,
            validUntil: cert.endValidity,
          );
    String? banner;
    String? name = serviceNameForPort(port);
    if (_httpOverTlsPorts.contains(port)) {
      socket.add(_httpHead(hostName ?? address.address));
      final data = await _Reader(socket).read(timeout);
      if (data.isNotEmpty) {
        final info = identify(port, data);
        banner = info.banner;
        name = info.name == 'http' ? 'https' : info.name;
      }
    } else {
      final data = await _Reader(socket).read(timeout);
      if (data.isNotEmpty) {
        final info = identify(port, data);
        banner = info.banner;
        name = info.name;
      }
    }
    return ServiceInfo(name: name, banner: banner, tls: tls);
  } finally {
    socket?.destroy();
    raw.destroy();
  }
}

List<int> _httpHead(String host) => ascii.encode(
    'HEAD / HTTP/1.0\r\nHost: $host\r\nUser-Agent: AnyAny\r\nConnection: close\r\n\r\n');

/// Soketten gelen ilk baytları sınırlı süre ve boyutta toplar.
class _Reader {
  _Reader(Stream<List<int>> stream) {
    stream.listen(
      (chunk) {
        _buf.addAll(chunk);
        if (_buf.length >= 4096) _wake();
      },
      onDone: _wake,
      onError: (_) => _wake(),
      cancelOnError: true,
    );
  }

  final _buf = <int>[];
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
}

/// Ham yanıttan servis adı ve okunabilir banner çıkarır.
ServiceInfo identify(int port, List<int> data) {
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
