/// Kendi DNS istemcimiz: sorgu paketini kurar, UDP (gerekirse TCP) ile
/// doğrudan bir DNS sunucusuna sorar, cevabı çözer. Ayrıca Google ve
/// Cloudflare için HTTPS (DoH JSON) yedeği vardır; port 53'ü engelleyen
/// ağlarda işe yarar.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

enum DnsType {
  a(1, 'A'),
  aaaa(28, 'AAAA'),
  cname(5, 'CNAME'),
  mx(15, 'MX'),
  txt(16, 'TXT'),
  ns(2, 'NS'),
  ptr(12, 'PTR'),
  soa(6, 'SOA');

  const DnsType(this.code, this.label);
  final int code;
  final String label;

  static DnsType? byCode(int code) {
    for (final t in values) {
      if (t.code == code) return t;
    }
    return null;
  }
}

class DnsRecord {
  const DnsRecord(this.name, this.type, this.ttl, this.value);

  final String name;
  final int type;
  final int ttl;
  final String value;

  String get typeLabel => DnsType.byCode(type)?.label ?? 'TÜR$type';

  @override
  String toString() => '$name $ttl $typeLabel $value';
}

/// Sunucunun cevap kodu (RCODE).
abstract final class DnsRcode {
  static const noError = 0;
  static const formErr = 1;
  static const servFail = 2;
  static const nxDomain = 3;
  static const notImp = 4;
  static const refused = 5;

  static String label(int rcode) => switch (rcode) {
        noError => 'NOERROR',
        formErr => 'FORMERR',
        servFail => 'SERVFAIL',
        nxDomain => 'NXDOMAIN',
        notImp => 'NOTIMP',
        refused => 'REFUSED',
        _ => 'RCODE $rcode',
      };
}

class DnsMessage {
  const DnsMessage({
    required this.id,
    required this.rcode,
    required this.truncated,
    required this.answers,
  });

  final int id;
  final int rcode;
  final bool truncated;
  final List<DnsRecord> answers;
}

/// "1.2.3.4" → "4.3.2.1.in-addr.arpa"; IPv6 için ip6.arpa.
String reverseName(InternetAddress ip) {
  final raw = ip.rawAddress;
  if (ip.type == InternetAddressType.IPv4) {
    return '${raw.reversed.join('.')}.in-addr.arpa';
  }
  final nibbles = <String>[];
  for (final b in raw.reversed) {
    nibbles
      ..add((b & 0xF).toRadixString(16))
      ..add((b >> 4).toRadixString(16));
  }
  return '${nibbles.join('.')}.ip6.arpa';
}

/// Sorgu paketi (RD=1, EDNS0 ile 1232 bayt UDP).
Uint8List buildDnsQuery(int id, String name, DnsType type) {
  final b = BytesBuilder();
  void u16(int v) => b.add([(v >> 8) & 0xFF, v & 0xFF]);
  u16(id);
  u16(0x0100); // RD
  u16(1); // QDCOUNT
  u16(0);
  u16(0);
  u16(1); // ARCOUNT (OPT)
  final trimmed =
      name.endsWith('.') ? name.substring(0, name.length - 1) : name;
  if (trimmed.isNotEmpty) {
    for (final label in trimmed.split('.')) {
      final bytes = ascii.encode(label);
      if (bytes.isEmpty || bytes.length > 63) {
        throw FormatException('Geçersiz alan adı: $name');
      }
      b
        ..addByte(bytes.length)
        ..add(bytes);
    }
  }
  b.addByte(0);
  u16(type.code);
  u16(1); // IN
  // EDNS0 OPT
  b.addByte(0);
  u16(41);
  u16(1232);
  b.add([0, 0, 0, 0]);
  u16(0);
  return b.toBytes();
}

/// Cevap paketini çözer (isim sıkıştırması dahil).
DnsMessage parseDnsMessage(Uint8List data) {
  if (data.length < 12) throw const FormatException('DNS cevabı çok kısa');
  final view = ByteData.sublistView(data);
  int u16(int o) {
    if (o + 2 > data.length) throw const FormatException('DNS cevabı kesik');
    return view.getUint16(o);
  }

  (String, int) readName(int offset) {
    final labels = <String>[];
    var o = offset;
    int? end;
    var jumps = 0;
    while (true) {
      if (o >= data.length) throw const FormatException('DNS adı kesik');
      final len = data[o];
      if (len == 0) {
        o += 1;
        break;
      }
      if (len & 0xC0 == 0xC0) {
        if (++jumps > 64) throw const FormatException('DNS adında döngü');
        final ptr = u16(o) & 0x3FFF;
        end ??= o + 2;
        o = ptr;
        continue;
      }
      if (o + 1 + len > data.length) {
        throw const FormatException('DNS adı kesik');
      }
      labels.add(latin1.decode(data.sublist(o + 1, o + 1 + len)));
      o += 1 + len;
    }
    return (labels.join('.'), end ?? o);
  }

  final id = u16(0);
  final flags = u16(2);
  final qd = u16(4);
  final an = u16(6);
  var o = 12;
  for (var i = 0; i < qd; i++) {
    o = readName(o).$2 + 4;
  }
  final answers = <DnsRecord>[];
  for (var i = 0; i < an; i++) {
    final (name, next) = readName(o);
    o = next;
    final type = u16(o);
    final ttl = view.getUint32(o + 4);
    final len = u16(o + 8);
    final rd = o + 10;
    if (rd + len > data.length) throw const FormatException('DNS kaydı kesik');
    final String value;
    switch (type) {
      case 1 when len == 4:
      case 28 when len == 16:
        value = InternetAddress.fromRawAddress(
          Uint8List.fromList(data.sublist(rd, rd + len)),
        ).address;
      case 5 || 2 || 12:
        value = readName(rd).$1;
      case 15:
        value = '${u16(rd)} ${readName(rd + 2).$1}';
      case 16:
        final parts = <String>[];
        var p = rd;
        while (p < rd + len) {
          final l = data[p];
          parts.add(
            utf8.decode(data.sublist(p + 1, p + 1 + l), allowMalformed: true),
          );
          p += 1 + l;
        }
        value = parts.join();
      case 6:
        final (mname, a) = readName(rd);
        final (rname, b) = readName(a);
        value = '$mname $rname ${view.getUint32(b)}';
      default:
        value = '($len bayt)';
    }
    answers.add(DnsRecord(name, type, ttl, value));
    o = rd + len;
  }
  return DnsMessage(
    id: id,
    rcode: flags & 0xF,
    truncated: flags & 0x0200 != 0,
    answers: answers,
  );
}

final _rand = Random.secure();

/// Bir DNS sunucusuna doğrudan sorar. Cevap yoksa [TimeoutException];
/// cevap kesikse (TC) TCP ile tekrar sorar.
Future<DnsMessage> dnsQuery(
  InternetAddress server,
  String name,
  DnsType type, {
  int port = 53,
  Duration timeout = const Duration(milliseconds: 2500),
  int attempts = 2,
}) async {
  final id = _rand.nextInt(0x10000);
  final query = buildDnsQuery(id, name, type);
  final socket = await RawDatagramSocket.bind(
    server.type == InternetAddressType.IPv6
        ? InternetAddress.anyIPv6
        : InternetAddress.anyIPv4,
    0,
  );
  DnsMessage? result;
  try {
    final got = Completer<DnsMessage>();
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dg = socket.receive();
      if (dg == null || dg.address.address != server.address) return;
      try {
        final m = parseDnsMessage(dg.data);
        if (m.id == id && !got.isCompleted) got.complete(m);
      } on FormatException catch (e) {
        if (!got.isCompleted) got.completeError(e);
      }
    });
    for (var i = 0; i < attempts && result == null; i++) {
      socket.send(query, server, port);
      try {
        result = await got.future.timeout(timeout);
      } on TimeoutException {
        // tekrar dene
      }
    }
  } finally {
    socket.close();
  }
  if (result == null) {
    throw TimeoutException('yanıt yok', timeout * attempts);
  }
  if (result.truncated) {
    return _dnsQueryTcp(server, port, query, id, timeout * 2);
  }
  return result;
}

Future<DnsMessage> _dnsQueryTcp(
  InternetAddress server,
  int port,
  Uint8List query,
  int id,
  Duration timeout,
) async {
  final s = await Socket.connect(server, port, timeout: timeout);
  try {
    s.add([(query.length >> 8) & 0xFF, query.length & 0xFF, ...query]);
    await s.flush();
    final buf = BytesBuilder();
    await for (final chunk in s.timeout(timeout)) {
      buf.add(chunk);
      final bytes = buf.toBytes();
      if (bytes.length >= 2) {
        final len = (bytes[0] << 8) | bytes[1];
        if (bytes.length >= len + 2) {
          return parseDnsMessage(Uint8List.sublistView(bytes, 2, len + 2));
        }
      }
    }
    throw const FormatException('TCP DNS cevabı kesik');
  } finally {
    s.destroy();
  }
}

/// DNS-over-HTTPS (JSON biçimi: dns.google/resolve, cloudflare-dns.com).
Future<DnsMessage> dnsQueryDoh(
  Uri endpoint,
  String name,
  DnsType type, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final req = await client
        .getUrl(
          endpoint.replace(
            queryParameters: {'name': name, 'type': type.label},
          ),
        )
        .timeout(timeout);
    req.headers.set(HttpHeaders.acceptHeader, 'application/dns-json');
    final res = await req.close().timeout(timeout);
    final body = await res.transform(utf8.decoder).join().timeout(timeout);
    if (res.statusCode != 200) {
      throw HttpException('HTTP ${res.statusCode}', uri: endpoint);
    }
    return parseDohJson(body);
  } finally {
    client.close(force: true);
  }
}

/// DoH JSON cevabını [DnsMessage]'a çevirir.
DnsMessage parseDohJson(String body) {
  final j = jsonDecode(body) as Map<String, dynamic>;
  String clean(int type, String data) {
    var v = data.trim();
    if (type == DnsType.txt.code) {
      // "a" "b" → ab
      final parts = RegExp(r'"((?:[^"\\]|\\.)*)"').allMatches(v);
      if (parts.isNotEmpty) v = parts.map((m) => m.group(1)).join();
      return v;
    }
    return v.replaceAll(RegExp(r'\.(?=\s|$)'), '');
  }

  return DnsMessage(
    id: 0,
    rcode: (j['Status'] as num? ?? 2).toInt(),
    truncated: j['TC'] == true,
    answers: [
      for (final a in (j['Answer'] as List? ?? const []))
        DnsRecord(
          (a['name'] as String? ?? '').replaceAll(RegExp(r'\.$'), ''),
          (a['type'] as num).toInt(),
          (a['TTL'] as num? ?? 0).toInt(),
          clean((a['type'] as num).toInt(), a['data'] as String? ?? ''),
        ),
    ],
  );
}
