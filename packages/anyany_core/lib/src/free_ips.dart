/// "Boş IP bul": bir ağda yanıt vermeyen adresleri çıkarır.
///
/// Yanıt vermemek kesin boş olmak demek değildir (kapalı ya da her şeyi
/// sessizce düşüren cihazlar). Masaüstünde bu yüzden işletim sisteminin ARP
/// tablosuna da bakılır: TCP'ye cevap vermeyen ama yerel ağda MAC adresiyle
/// görünen cihazlar "boş" sayılmaz.
library;

import 'dart:io';

import 'ipv4.dart';
import 'names.dart';

class FreeIpResult {
  FreeIpResult({
    required this.checked,
    required this.responding,
    required this.silent,
    required this.free,
    required this.arpChecked,
    this.names = const {},
  });

  /// Kontrol edilen adres sayısı.
  final int checked;

  /// TCP ile yanıt veren adresler.
  final List<Ipv4> responding;

  /// TCP'ye yanıt vermeyen ama ağda olduğu anlaşılan adresler (ARP
  /// tablosunda görünen ya da mDNS/NetBIOS'a cevap veren). Dolu sayılır.
  final List<Ipv4> silent;

  /// Dolu adreslerin bulunan adları (adres → ad).
  final Map<String, DeviceName> names;

  /// Boş görünen adresler.
  final List<Ipv4> free;

  /// ARP tablosu okunabildi mi? (iOS/Android'de okunamaz)
  final bool arpChecked;

  List<IpRange> get freeRanges => collapseRanges(free);
}

class IpRange {
  const IpRange(this.start, this.end);
  final Ipv4 start;
  final Ipv4 end;

  int get count => end.value - start.value + 1;

  @override
  String toString() => count == 1 ? '$start' : '$start – $end';
}

/// Sıralı adresleri ardışık aralıklara toplar.
List<IpRange> collapseRanges(Iterable<Ipv4> addresses) {
  final sorted = addresses.toSet().toList()..sort();
  final out = <IpRange>[];
  for (final a in sorted) {
    if (out.isNotEmpty && out.last.end.value + 1 == a.value) {
      out[out.length - 1] = IpRange(out.last.start, a);
    } else {
      out.add(IpRange(a, a));
    }
  }
  return out;
}

FreeIpResult computeFreeIps({
  required List<Ipv4> addresses,
  required Iterable<String> responding,
  Set<String>? arpTable,
  Map<String, DeviceName> names = const {},
  Set<String> answeredByName = const {},
}) {
  final alive = responding.map(Ipv4.tryParse).whereType<Ipv4>().toSet();
  final arp = {...?arpTable, ...answeredByName}
      .map(Ipv4.tryParse)
      .whereType<Ipv4>()
      .toSet();
  final silent = <Ipv4>[];
  final free = <Ipv4>[];
  for (final a in addresses) {
    if (alive.contains(a)) continue;
    if (arp.contains(a)) {
      silent.add(a);
    } else {
      free.add(a);
    }
  }
  return FreeIpResult(
    checked: addresses.length,
    responding: [
      for (final a in addresses)
        if (alive.contains(a)) a
    ],
    silent: silent,
    free: free,
    arpChecked: arpTable != null,
    names: names,
  );
}

final _ipRe = RegExp(r'\b(\d{1,3}(?:\.\d{1,3}){3})\b');
final _macRe = RegExp(
  r'\b([0-9a-fA-F]{1,2}(?:[:-][0-9a-fA-F]{1,2}){5})\b',
);

/// `arp -an` (macOS/Linux), `arp -a` (Windows) ve `ip neigh` çıktısından
/// MAC adresi çözülmüş (gerçekten ağda olan) IPv4 adreslerini çıkarır.
Set<String> parseArpTable(String output) {
  final out = <String>{};
  for (final line in output.split('\n')) {
    final ip = _ipRe.firstMatch(line)?.group(1);
    final mac = _macRe.firstMatch(line)?.group(1);
    if (ip == null || mac == null) continue;
    final lower = line.toLowerCase();
    if (lower.contains('incomplete') || lower.contains('failed')) continue;
    final m = mac.toLowerCase().replaceAll('-', ':');
    final parts = m.split(':').map((p) => int.parse(p, radix: 16)).toList();
    if (parts.every((p) => p == 0xFF) || parts.every((p) => p == 0)) continue;
    if (parts[0] & 1 == 1) continue; // multicast / broadcast
    out.add(ip);
  }
  return out;
}

/// İşletim sisteminin ARP tablosunu okur. Okunamazsa (iOS, Android,
/// komut yok) null döner.
Future<Set<String>?> readArpTable() async {
  if (Platform.isIOS || Platform.isAndroid) return null;
  final commands = Platform.isWindows
      ? [
          ['arp', '-a'],
        ]
      : Platform.isMacOS
          ? [
              ['/usr/sbin/arp', '-an'],
            ]
          : [
              ['ip', 'neigh'],
              ['arp', '-an'],
            ];
  for (final c in commands) {
    try {
      final r = await Process.run(
        c.first,
        c.sublist(1),
      ).timeout(const Duration(seconds: 5));
      if (r.exitCode == 0) return parseArpTable(r.stdout as String);
    } catch (_) {
      // sıradakini dene
    }
  }
  return null;
}
