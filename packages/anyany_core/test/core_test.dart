import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anyany_core/anyany_core.dart';
import 'package:test/test.dart';

void main() {
  test('çok büyük CIDR liste kurulmadan reddedilir (yazarken /2 donmasın)', () {
    final sw = Stopwatch()..start();
    for (final p in ['/0', '/1', '/2', '/8', '/15']) {
      expect(() => TargetSpec.parse('10.0.0.0$p'), throwsFormatException);
    }
    expect(sw.elapsedMilliseconds, lessThan(500));
    expect(TargetSpec.parse('10.0.0.0/16').addresses, hasLength(65534));
  });

  group('TargetSpec.parse', () {
    test('boş -> yerel ağ', () {
      expect(TargetSpec.parse('  ').kind, TargetKind.localNetwork);
    });
    test('ip:port -> tek port', () {
      final t = TargetSpec.parse('192.168.1.10:443');
      expect(t.kind, TargetKind.singlePort);
      expect(t.host, '192.168.1.10');
      expect(t.port, 443);
      expect(t.isDnsName, isFalse);
    });
    test('dns:port -> tek port', () {
      final t = TargetSpec.parse('ornek.com:22');
      expect(t.kind, TargetKind.singlePort);
      expect(t.isDnsName, isTrue);
    });
    test('ipv6', () {
      expect(TargetSpec.parse('[::1]:80').port, 80);
      expect(TargetSpec.parse('fe80::1').kind, TargetKind.singleHost);
    });
    test('ip ve dns -> tek host', () {
      expect(TargetSpec.parse('10.0.0.1').kind, TargetKind.singleHost);
      expect(TargetSpec.parse('sunucu.local').kind, TargetKind.singleHost);
      expect(TargetSpec.parse('localhost').kind, TargetKind.singleHost);
    });
    test('cidr', () {
      final t = TargetSpec.parse('192.168.1.77/24');
      expect(t.kind, TargetKind.network);
      expect(t.addresses.length, 254);
      expect(t.addresses.first.toString(), '192.168.1.1');
      expect(t.addresses.last.toString(), '192.168.1.254');
      expect(TargetSpec.parse('10.0.0.5/32').addresses.single.toString(),
          '10.0.0.5');
    });
    test('aralık', () {
      expect(TargetSpec.parse('192.168.1.10-20').addresses.length, 11);
      expect(TargetSpec.parse('10.0.0.250-10.0.1.5').addresses.length, 12);
    });
    test('hatalı girdiler', () {
      for (final bad in [
        '300.1.1.1',
        '1.2.3.4:0',
        '1.2.3.4:70000',
        '1.2.3.0/33',
        '10.0.0.0/8',
        'a b',
        'kötü_ad!',
        '1.2.3.9-3',
        '-ornek.com',
      ]) {
        expect(() => TargetSpec.parse(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('ports', () {
    test('profil boyutları', () {
      expect(portsForProfile(PortProfile.top100).length, 100);
      expect(portsForProfile(PortProfile.top1000).length, 1000);
      expect(portsForProfile(PortProfile.all).length, 65535);
      expect(portsForProfile(PortProfile.top1000).toSet(),
          containsAll(top100Ports));
    });
    test('özel liste', () {
      expect(parsePortList('22, 80,443;8000-8002 80'),
          [22, 80, 443, 8000, 8001, 8002]);
      expect(() => parsePortList('0'), throwsFormatException);
      expect(() => parsePortList('90-80'), throwsFormatException);
      expect(() => parsePortList(''), throwsFormatException);
    });
  });

  test('risk kuralları', () {
    expect(riskForPort(23)!.level, RiskLevel.high);
    expect(riskForPort(445)!.title, 'SMB');
    expect(riskForPort(22), isNull);
  });

  group('ScanReport JSON', () {
    test('toJson -> fromJson aynı sonucu verir', () {
      final r = _report({
        '10.0.0.2': [22, 443],
        '10.0.0.10': [3389]
      });
      r.hosts.first.hostname = 'sunucu';
      r.hosts.first.ports.first.service =
          const ServiceInfo(name: 'ssh', banner: 'SSH-2.0-Test');
      final back = ScanReport.fromJson(
          (jsonDecode(jsonEncode(r.toJson())) as Map).cast<String, Object?>());
      expect(back.hosts.length, 2);
      expect(back.hosts.first.hostname, 'sunucu');
      expect(back.hosts.first.openPorts.map((p) => p.port), [22, 443]);
      expect(back.hosts.first.openPorts.first.service!.banner, 'SSH-2.0-Test');
      expect(back.openPortCount, 3);
      expect(back.startedAt, r.startedAt);
    });
  });

  group('ScanDiff', () {
    test('yeni açılan, kapanan, gelen ve giden hostlar', () {
      final old = _report({
        '10.0.0.2': [22, 80],
        '10.0.0.3': [445],
      });
      final now = _report({
        '10.0.0.2': [22, 443],
        '10.0.0.9': [23],
      });
      final d = ScanDiff.compare(old, now);
      expect(d.newlyOpened.map((c) => '${c.address}:${c.port.port}'),
          ['10.0.0.2:443', '10.0.0.9:23']);
      expect(
          d.closed.map((c) => '${c.address}:${c.port.port}'), ['10.0.0.2:80']);
      expect(d.hostsAppeared.map((h) => h.address), ['10.0.0.9']);
      expect(d.hostsDisappeared.map((h) => h.address), ['10.0.0.3']);
      expect(d.changeCount, 5);
      expect(d.unexpected, isEmpty, reason: 'beklenen tanımlanmadı');
    });

    test('beklenen portlar', () {
      final r = _report({
        '10.0.0.2': [22, 443, 3306],
      });
      final d = ScanDiff.compare(r, r, expected: {
        '10.0.0.2': {22, 443, 8443},
      });
      expect(d.hasChanges, isFalse);
      expect(d.unexpected.map((c) => c.port.port), [3306]);
      expect(d.missingExpected, [('10.0.0.2', 8443)]);
    });
  });

  group('identify', () {
    ServiceInfo id(int port, String s) => identify(port, latin1.encode(s));
    test('ssh', () {
      final s = id(2222, 'SSH-2.0-OpenSSH_9.6\r\n');
      expect(s.name, 'ssh');
      expect(s.banner, 'SSH-2.0-OpenSSH_9.6');
    });
    test('http', () {
      final s = id(8080, 'HTTP/1.1 200 OK\r\nServer: nginx/1.25\r\n\r\n');
      expect(s.name, 'http');
      expect(s.banner, 'nginx/1.25 (200 OK)');
    });
    test('telnet IAC', () {
      final s = identify(23, [0xFF, 0xFD, 0x18, ...latin1.encode('login: ')]);
      expect(s.name, 'telnet');
      expect(s.banner, 'login:');
    });
    test('ftp / smtp', () {
      expect(id(21, '220 ProFTPD Server ready\r\n').name, 'ftp');
      expect(id(25, '220 mx.ornek.com ESMTP Postfix\r\n').name, 'smtp');
    });
  });

  group('Scanner (localhost)', () {
    late ServerSocket server;
    late ServerSocket httpServer;
    late int closedPort;

    setUp(() async {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((s) {
        s.done.catchError((_) {});
        s.listen((_) {}, onError: (_) {});
        s.write('SSH-2.0-TestServer\r\n');
        Timer(const Duration(seconds: 2), s.destroy);
      });
      httpServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      httpServer.listen((s) {
        s.done.catchError((_) {});
        s.listen((_) {
          s.write('HTTP/1.0 404 Not Found\r\nServer: TestHttp\r\n\r\n');
          s.close();
        }, onError: (_) {});
      });
      final tmp = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      closedPort = tmp.port;
      await tmp.close();
    });

    tearDown(() async {
      await server.close();
      await httpServer.close();
    });

    Future<ScanReport> run(String target, [List<int> ports = const []]) async {
      final events = await Scanner(const ScanOptions(
        timeout: Duration(milliseconds: 800),
        resolveHostnames: false,
      )).scan(TargetSpec.parse(target), ports).toList();
      final failed = events.whereType<ScanFailed>();
      if (failed.isNotEmpty) fail(failed.first.message);
      return events.whereType<ScanFinished>().single.report;
    }

    test('tek port açık + banner', () async {
      final r = await run('127.0.0.1:${server.port}');
      expect(r.singlePort!.state, PortState.open);
      expect(r.singlePort!.service!.name, 'ssh');
    });

    test('tek port kapalı', () async {
      final r = await run('127.0.0.1:$closedPort');
      expect(r.singlePort!.state, PortState.closed);
    });

    test('DNS adı ile tek port', () async {
      final r = await run('localhost:${server.port}');
      expect(r.singlePort!.state, PortState.open);
      expect(r.hosts.single.hostname, 'localhost');
    });

    test('host taraması', () async {
      final r =
          await run('127.0.0.1', [closedPort, server.port, httpServer.port]);
      final open = r.hosts.single.openPorts;
      expect(open.map((p) => p.port), [server.port, httpServer.port]..sort());
      final http = open.firstWhere((p) => p.port == httpServer.port);
      expect(http.service!.name, 'http');
      expect(http.service!.banner, contains('TestHttp'));
      expect(jsonEncode(r.toJson()), contains('TestServer'));
    });

    test('ağ taraması: RST veren host canlı sayılır', () async {
      final events = await Scanner(ScanOptions(
        discoveryPorts: [closedPort],
        discoveryTimeout: const Duration(milliseconds: 500),
        resolveHostnames: false,
      )).scan(TargetSpec.parse('127.0.0.1/32'), [server.port]).toList();
      final r = events.whereType<ScanFinished>().single.report;
      expect(r.hosts.single.address, '127.0.0.1');
      expect(r.hosts.single.openPorts.single.port, server.port);
    });

    test('DNS hatası ayrıntıyla döner', () async {
      final events = await Scanner(const ScanOptions(resolveHostnames: false))
          .scan(TargetSpec.parse('bu-ad-yok.invalid'), [80]).toList();
      final failed = events.whereType<ScanFailed>().single;
      expect(failed.message, contains('bu-ad-yok.invalid'));
      expect(failed.message, contains('Ayrıntı'));
    });

    test('durdurma', () async {
      final scanner =
          Scanner(const ScanOptions(concurrency: 2, resolveHostnames: false));
      final events = <ScanEvent>[];
      await for (final e in scanner.scan(
          TargetSpec.parse('127.0.0.1'), [for (var p = 1; p <= 2000; p++) p])) {
        events.add(e);
        if (e is ScanProgress && e.done > 10) scanner.cancel();
      }
      final r = events.whereType<ScanFinished>().single.report;
      expect(r.cancelled, isTrue);
    });
  });
}

ScanReport _report(Map<String, List<int>> hosts, {DateTime? at}) {
  final t = at ?? DateTime(2026, 1, 1);
  return ScanReport(
    target: '10.0.0.0/24',
    startedAt: t,
    finishedAt: t.add(const Duration(seconds: 3)),
    portsScanned: 100,
    addressesChecked: 254,
    hosts: [
      for (final e in hosts.entries)
        HostResult(address: e.key)
          ..ports.addAll([
            for (final p in e.value) PortResult(port: p, state: PortState.open),
          ]),
    ],
  );
}
