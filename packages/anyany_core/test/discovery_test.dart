import 'dart:async';
import 'dart:io';

import 'package:anyany_core/anyany_core.dart';
import 'package:test/test.dart';

/// Sahte ağ: [sleepy] adresler, kendilerine ilk bağlantı denemesinden
/// [wake] süre sonra cevap vermeye başlar. Gerçekte uyuyan Wi-Fi cihazları
/// ilk ARP sorusuna geç cevap verir; ikinci taramada bulunurlar.
class _FakeLan {
  _FakeLan({required this.awake, required this.sleepy, required this.wake});
  final Set<String> awake;
  final Set<String> sleepy;
  final Duration wake;
  final _firstSeen = <String, DateTime>{};
  final probed = <String>[];

  Future<PortResult> probe(
      InternetAddress a, int port, Duration timeout) async {
    final ip = a.address;
    probed.add(ip);
    final first = _firstSeen.putIfAbsent(ip, DateTime.now);
    final up = awake.contains(ip) ||
        (sleepy.contains(ip) && DateTime.now().difference(first) >= wake);
    if (up) return PortResult(port: port, state: PortState.closed);
    await Future<void>.delayed(timeout); // cevap yok: zaman aşımı
    return PortResult(port: port, state: PortState.filtered);
  }
}

void main() {
  Future<List<String>> discover(_FakeLan lan, String target,
      {ScanOptions? options}) async {
    final events = await Scanner(
      options ??
          const ScanOptions(
            discoveryTimeout: Duration(milliseconds: 100),
            discoveryWakeDelay: Duration(milliseconds: 400),
            resolveHostnames: false,
          ),
      lan.probe,
    ).scan(TargetSpec.parse(target), const []).toList();
    final failed = events.whereType<ScanFailed>();
    if (failed.isNotEmpty) fail(failed.first.message);
    return [
      for (final h in events.whereType<ScanFinished>().single.report.hosts)
        h.address,
    ];
  }

  test('uyuyan cihazlar ilk taramada bulunur', () async {
    final lan = _FakeLan(
      awake: {'10.0.0.4'},
      sleepy: {'10.0.0.2', '10.0.0.3', '10.0.0.6'},
      wake: const Duration(milliseconds: 300),
    );
    expect(await discover(lan, '10.0.0.0/29'),
        ['10.0.0.2', '10.0.0.3', '10.0.0.4', '10.0.0.6']);
  });

  test('boş adresler canlı sayılmaz', () async {
    final lan = _FakeLan(awake: {}, sleepy: {}, wake: Duration.zero);
    expect(await discover(lan, '10.0.0.0/29'), isEmpty);
  });

  test('uyandırma sonrası her adres bir kez daha sorulur, fazlası değil',
      () async {
    final lan = _FakeLan(awake: {}, sleepy: {}, wake: Duration.zero);
    await discover(lan, '10.0.0.0/30');
    final perAddress = <String, int>{};
    for (final ip in lan.probed) {
      perAddress[ip] = (perAddress[ip] ?? 0) + 1;
    }
    final ports = ScanOptions.defaultDiscoveryPorts.length;
    // 1 uyandırma sorusu + bütün keşif portları
    expect(perAddress.values.toSet(), {1 + ports});
  });
}
