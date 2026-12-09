/// Yerel ağdaki bir cihazın adını bulma: ters DNS, mDNS (Bonjour) ve
/// NetBIOS. Hepsi düz UDP; macOS, Windows, iOS ve Android'de çalışır.
///
/// mDNS normalde 224.0.0.251'e (multicast) sorulur; iOS bunun için Apple'dan
/// özel izin ister. Bu yüzden cihazın kendisine 5353 portundan doğrudan
/// (unicast, RFC 6762 §6.7 "legacy unicast") sorulur; çoğu cihaz cevap verir.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'dns.dart';

enum NameSource {
  dns('DNS'),
  mdns('mDNS'),
  netbios('NetBIOS');

  const NameSource(this.label);
  final String label;
}

class DeviceName {
  const DeviceName(this.name, this.source);
  final String name;
  final NameSource source;

  @override
  String toString() => '$name (${source.label})';
}

/// Cihaza mDNS ile "senin adın ne?" diye sorar (PTR).
Future<String?> mdnsName(
  String ip, {
  Duration timeout = const Duration(milliseconds: 900),
}) async {
  final addr = InternetAddress.tryParse(ip);
  if (addr == null) return null;
  try {
    final m = await dnsQuery(
      addr,
      reverseName(addr),
      DnsType.ptr,
      port: 5353,
      timeout: timeout,
      attempts: 1,
    );
    for (final r in m.answers) {
      if (r.type == DnsType.ptr.code && r.value.isNotEmpty) return r.value;
    }
  } catch (_) {
    // cevap yok / mDNS yok
  }
  return null;
}

final _rand = Random();

/// NetBIOS durum sorgusu (NBSTAT) paketi: "*" ismi için.
Uint8List buildNbstatQuery(int id) {
  final b = BytesBuilder()
    ..add([id >> 8, id & 0xFF, 0x00, 0x00, 0, 1, 0, 0, 0, 0, 0, 0])
    ..addByte(32);
  final raw = [0x2A, ...List.filled(15, 0)]; // "*" + 15 sıfır
  for (final c in raw) {
    b
      ..addByte(0x41 + (c >> 4))
      ..addByte(0x41 + (c & 0xF));
  }
  b
    ..addByte(0)
    ..add([0x00, 0x21, 0x00, 0x01]); // NBSTAT, IN
  return b.toBytes();
}

/// NBSTAT cevabından bilgisayar adını çıkarır (sonek 0x00, grup değil).
String? parseNbstatResponse(Uint8List data) {
  if (data.length < 12) return null;
  final an = (data[6] << 8) | data[7];
  if (an == 0) return null;
  var o = 12;
  // Cevap adı: etiketler ya da işaretçi.
  while (o < data.length) {
    final len = data[o];
    if (len == 0) {
      o += 1;
      break;
    }
    if (len & 0xC0 == 0xC0) {
      o += 2;
      break;
    }
    o += 1 + len;
  }
  o += 2 + 2 + 4 + 2; // tür, sınıf, TTL, rdlength
  if (o >= data.length) return null;
  final count = data[o];
  o += 1;
  String? fallback;
  for (var i = 0; i < count && o + 18 <= data.length; i++, o += 18) {
    final name = String.fromCharCodes(
      data.sublist(o, o + 15).where((c) => c >= 0x20 && c < 0x7F),
    ).trim();
    final suffix = data[o + 15];
    final group = data[o + 16] & 0x80 != 0;
    if (name.isEmpty) continue;
    if (suffix == 0x00 && !group) return name;
    if (suffix == 0x20 && !group) fallback ??= name;
  }
  return fallback;
}

/// Cihazın NetBIOS (Windows / Samba) adını sorar.
Future<String?> netbiosName(
  String ip, {
  int port = 137,
  Duration timeout = const Duration(milliseconds: 900),
}) async {
  final addr = InternetAddress.tryParse(ip);
  if (addr == null || addr.type != InternetAddressType.IPv4) return null;
  RawDatagramSocket? s;
  try {
    s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    final id = _rand.nextInt(0x10000);
    final got = Completer<String?>();
    s.listen((e) {
      if (e != RawSocketEvent.read) return;
      final dg = s!.receive();
      if (dg == null || dg.address.address != ip || dg.data.length < 2) return;
      if (((dg.data[0] << 8) | dg.data[1]) != id) return;
      if (!got.isCompleted) got.complete(parseNbstatResponse(dg.data));
    });
    s.send(buildNbstatQuery(id), addr, port);
    return await got.future.timeout(timeout, onTimeout: () => null);
  } catch (_) {
    return null;
  } finally {
    s?.close();
  }
}

/// Ters DNS (işletim sistemi çözücüsü).
Future<String?> dnsName(
  String ip, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  try {
    final r = await InternetAddress(ip).reverse().timeout(timeout);
    return r.host == ip ? null : r.host;
  } catch (_) {
    return null;
  }
}

/// Cihazın adını bulur: önce ters DNS, yoksa mDNS, yoksa NetBIOS.
/// Hepsi aynı anda sorulur; en fazla ~2 saniye sürer.
/// [useDns] false ise yalnızca cihazın kendisine sorulur (mDNS/NetBIOS);
/// bu ikisinden gelen cevap, cihazın o an ağda olduğunu da gösterir.
Future<DeviceName?> lookupDeviceName(String ip, {bool useDns = true}) async {
  final results = await Future.wait([
    useDns ? dnsName(ip) : Future<String?>.value(),
    mdnsName(ip),
    netbiosName(ip),
  ]);
  if (results[0] != null) return DeviceName(results[0]!, NameSource.dns);
  if (results[1] != null) return DeviceName(results[1]!, NameSource.mdns);
  if (results[2] != null) return DeviceName(results[2]!, NameSource.netbios);
  return null;
}

/// [items] üzerinde [action]'ı aynı anda en fazla [concurrency] tane
/// çalıştırır (iOS'ta açık dosya sınırı düşük).
Future<void> forEachLimited<T>(
  Iterable<T> items,
  int concurrency,
  Future<void> Function(T item) action,
) async {
  final it = items.iterator;
  Future<void> worker() async {
    while (it.moveNext()) {
      await action(it.current);
    }
  }

  await Future.wait([for (var i = 0; i < concurrency; i++) worker()]);
}

/// TCP'ye yanıt vermeyen adreslere mDNS ve NetBIOS ile sorar. Cevap veren
/// cihaz ağdadır (boş değildir) ve adını da söylemiş olur.
Future<Map<String, DeviceName>> askSilentDevices(
  Iterable<String> ips, {
  int concurrency = 32,
  bool Function()? cancelled,
}) async {
  final found = <String, DeviceName>{};
  await forEachLimited(ips, concurrency, (ip) async {
    if (cancelled?.call() ?? false) return;
    final n = await lookupDeviceName(ip, useDns: false);
    if (n != null) found[ip] = n;
  });
  return found;
}
