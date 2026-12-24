// AnyAny komut satırı arayüzü.
//
//   dart run anyany_core:anyany 192.168.1.10
//   dart run anyany_core:anyany ornek.com:443
//   dart run anyany_core:anyany 192.168.1.0/24 -p top100 --json
import 'dart:convert';
import 'dart:io';

import 'package:anyany_core/anyany_core.dart';

const _usage = '''
AnyAny - IP/Port tarama aracı (yalnızca yetkili olduğunuz sistemleri tarayın)

Kullanım: anyany [hedef] [seçenekler]

Hedef:
  (boş)                   Bağlı olunan yerel ağı keşfet
  192.168.1.10:443        Tek port kontrolü (DNS adı da olur: ornek.com:22)
  192.168.1.10            Tek host port taraması (DNS adı da olur)
  192.168.1.0/24          Ağ taraması (CIDR)
  192.168.1.10-50         Ağ taraması (aralık)

Seçenekler:
  -p, --ports <profil>    top100 (varsayılan), top1000, all, none
                          veya liste: 22,80,443,8000-8100
  -c, --concurrency <n>   Eşzamanlı bağlantı sayısı (varsayılan 128)
  -t, --timeout <ms>      Bağlantı zaman aşımı (varsayılan 1000)
      --no-banner         Servis/banner tespiti yapma
      --no-dns            Ters DNS çözümleme yapma
      --json              Sonucu JSON olarak yazdır
  -h, --help              Bu yardımı göster
''';

Future<void> main(List<String> args) async {
  String target = '';
  var portsArg = 'top100';
  var concurrency = 128;
  var timeoutMs = 1000;
  var banners = true;
  var dns = true;
  var json = false;

  try {
    for (var i = 0; i < args.length; i++) {
      final a = args[i];
      String next() {
        if (i + 1 >= args.length) throw FormatException('$a için değer eksik');
        return args[++i];
      }

      switch (a) {
        case '-h' || '--help':
          stdout.write(_usage);
          return;
        case '-p' || '--ports':
          portsArg = next();
        case '-c' || '--concurrency':
          concurrency = int.parse(next());
        case '-t' || '--timeout':
          timeoutMs = int.parse(next());
        case '--no-banner':
          banners = false;
        case '--no-dns':
          dns = false;
        case '--json':
          json = true;
        default:
          if (a.startsWith('-')) {
            throw FormatException('Bilinmeyen seçenek: $a');
          }
          target = a;
      }
    }

    final spec = TargetSpec.parse(target);
    final ports = switch (portsArg) {
      'top100' => portsForProfile(PortProfile.top100),
      'top1000' => portsForProfile(PortProfile.top1000),
      'all' => portsForProfile(PortProfile.all),
      'none' => <int>[],
      _ => parsePortList(portsArg),
    };
    if (spec.kind == TargetKind.singleHost && ports.isEmpty) {
      throw const FormatException('Tek host için en az bir port gerekli');
    }

    final scanner = Scanner(ScanOptions(
      concurrency: concurrency.clamp(1, 4096),
      timeout: Duration(milliseconds: timeoutMs),
      grabBanners: banners,
      resolveHostnames: dns,
    ));
    final sigint = ProcessSignal.sigint.watch().listen((_) {
      stderr.writeln('\nDurduruluyor...');
      scanner.cancel();
    });

    if (!json) stderr.writeln(spec.describe());
    var lastLine = '';
    try {
      await _consume(scanner.scan(spec, ports), json, (l) {
        if (l != lastLine) stderr.write(l.padRight(60));
        lastLine = l;
      });
    } finally {
      await sigint.cancel();
    }
  } on FormatException catch (e) {
    stderr.writeln('Hata: ${e.message}\n');
    stderr.write(_usage);
    exitCode = 64;
  }
}

Future<void> _consume(
  Stream<ScanEvent> events,
  bool json,
  void Function(String) progressLine,
) async {
  {
    await for (final e in events) {
      switch (e) {
        case ScanMessage(:final text):
          if (!json) stderr.writeln(text);
        case ScanProgress():
          if (!json && stderr.hasTerminal) {
            final line =
                '\r${e.phase.label}: ${e.done}/${e.total} (${(e.fraction * 100).toStringAsFixed(0)}%)';
            progressLine(line);
          }
        case HostUpdated():
          break;
        case ScanFailed(:final message):
          stderr.writeln('\nHata: $message');
          exitCode = 2;
          return;
        case ScanFinished(:final report):
          if (!json && stderr.hasTerminal) stderr.writeln();
          if (json) {
            stdout.writeln(
                const JsonEncoder.withIndent('  ').convert(report.toJson()));
          } else {
            _printReport(report);
          }
      }
    }
  }
}

void _printReport(ScanReport r) {
  final single = r.singlePort;
  if (single != null) {
    final h = r.hosts.first;
    final name =
        h.hostname != null ? '${h.hostname} (${h.address})' : h.address;
    stdout.writeln('$name:${single.port} → ${single.state.label.toUpperCase()}'
        '${single.latency != null ? '  ${single.latency!.inMilliseconds} ms' : ''}');
    _printService(single);
    return;
  }
  for (final h in r.hosts) {
    final name = h.hostname != null ? '${h.address}  ${h.hostname}' : h.address;
    final open = h.openPorts;
    stdout.writeln('\n$name  — ${open.length} açık port');
    for (final p in open) {
      final svc = p.service?.name ?? '';
      final risk = p.risk != null
          ? '  [${p.risk!.level.label} risk: ${p.risk!.title}]'
          : '';
      stdout.writeln(
          '  ${p.port.toString().padRight(6)} ${svc.padRight(18)}$risk');
      _printService(p, indent: '         ');
    }
  }
  stdout.writeln('\n${r.hosts.length} host, ${r.addressesChecked} adres, '
      '${(r.duration.inMilliseconds / 1000).toStringAsFixed(1)} sn'
      '${r.cancelled ? ' (durduruldu)' : ''}');
}

void _printService(PortResult p, {String indent = '  '}) {
  final s = p.service;
  if (s == null) return;
  if (s.banner != null) stdout.writeln('$indent${s.banner}');
  if (s.tls != null) stdout.writeln('$indent${s.tls!.summary()}');
  for (final t in s.techs) {
    stdout
        .writeln('$indent${t.version == null ? '${t.name} (sürüm gizli)' : t}');
  }
}
