// Sadece ekran görüntüsü için: DNS, Boş IP ve yazılım sürümü ekranlarını
// örnek veriyle çizer. SHOW=tech, 127.0.0.5 üzerindeki sahte servisleri tarar.
import 'dart:io';
import 'dart:math' as math;

import 'package:anyany/theme.dart';
import 'package:anyany/vulnemobil.dart';
import 'package:anyany/widgets/app_bar.dart';
import 'package:anyany/widgets/dns_view.dart';
import 'package:anyany/widgets/free_ip_view.dart';
import 'package:anyany/widgets/radar.dart';
import 'package:anyany/widgets/results.dart';
import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const _Show());

class _Show extends StatelessWidget {
  const _Show();
  @override
  Widget build(BuildContext context) {
    final light = Platform.environment['LIGHT'] == '1';
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(light ? Brightness.light : Brightness.dark),
      home: switch (Platform.environment['SHOW']) {
        'free' => const _Free(),
        'tech' => const _Tech(),
        _ => const _Dns(),
      },
    );
  }
}

Scaffold _page(BuildContext context, List<Widget> children) => Scaffold(
  appBar: AppBar(titleSpacing: 16, title: brandTitle()),
  body: ListView(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    children: children,
  ),
);

class _Dns extends StatefulWidget {
  const _Dns();
  @override
  State<_Dns> createState() => _DnsState();
}

class _DnsState extends State<_Dns> {
  final servers = const [systemDnsServer, ...publicDnsServers];
  final answers = <DnsAnswer>[];
  bool running = true;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random(4);
    final order = [...servers]..shuffle(rnd);
    for (final (i, s) in order.indexed) {
      Future.delayed(Duration(milliseconds: 1500 + i * 260), () {
        if (!mounted) return;
        final china = s.country == 'Çin';
        setState(() {
          answers.add(
            s.name == 'KT'
                ? DnsAnswer(
                    server: s,
                    status: DnsStatus.unreachable,
                    detail: 'yanıt yok (zaman aşımı)',
                  )
                : DnsAnswer(
                    server: s,
                    status: DnsStatus.ok,
                    values: [china ? '203.107.42.18' : '93.184.215.14'],
                    elapsed: Duration(
                      milliseconds: 20 + rnd.nextInt(china ? 380 : 160),
                    ),
                    via: 'UDP',
                  ),
          );
          running = answers.length < servers.length;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rc = RadarColors.of(context);
    final summary = summarizeDns(answers);
    final answered = summary.groups.fold<int>(
      0,
      (n, g) => n + g.answers.length,
    );
    return _page(context, [
      const SizedBox(height: 8),
      TextField(
        controller: TextEditingController(text: 'ornek.com'),
        style: monoStyle.copyWith(fontSize: 18, fontWeight: FontWeight.w500),
        decoration: const InputDecoration(
          labelText: 'Hedef',
          prefixIcon: Icon(Icons.travel_explore_rounded),
        ),
      ),
      const SizedBox(height: 20),
      Center(
        child: RadarView(
          size: 320,
          sweeping: running,
          blips: dnsRadarBlips(
            answers: answers,
            servers: servers,
            rc: rc,
            scheme: Theme.of(context).colorScheme,
          ),
          center: running
              ? RadarReadout(
                  value: '$answered',
                  label: '${servers.length} sunucudan cevap',
                )
              : RadarReadout(
                  value: '${summary.groups.length}',
                  label: summary.consistent
                      ? 'cevap, hepsi aynı'
                      : 'farklı cevap',
                ),
        ),
      ),
      const SizedBox(height: 16),
      DnsResultView(
        name: 'ornek.com',
        type: DnsType.a,
        answers: answers,
        total: servers.length,
        running: running,
        reverse: false,
      ),
      const SizedBox(height: 40),
    ]);
  }
}

class _Free extends StatelessWidget {
  const _Free();
  @override
  Widget build(BuildContext context) {
    final spec = TargetSpec.parse('192.168.1.0/24');
    final used = [
      1,
      2,
      10,
      11,
      12,
      20,
      21,
      33,
      34,
      35,
      36,
      50,
      64,
      80,
      81,
      100,
      101,
      102,
      150,
      200,
      201,
      254,
    ];
    final r = computeFreeIps(
      addresses: spec.addresses,
      responding: [for (final u in used) '192.168.1.$u'],
      arpTable: {'192.168.1.40', '192.168.1.41', '192.168.1.120'},
      names: {
        '192.168.1.1': const DeviceName('modem.lan', NameSource.dns),
        '192.168.1.80': const DeviceName('NAS', NameSource.netbios),
        '192.168.1.33': const DeviceName('ofis-yazici.local', NameSource.mdns),
      },
    );
    return _page(context, [
      const SizedBox(height: 8),
      FreeIpView(result: r, network: '192.168.1.0/24'),
      const SizedBox(height: 40),
    ]);
  }
}

class _Tech extends StatefulWidget {
  const _Tech();
  @override
  State<_Tech> createState() => _TechState();
}

class _TechState extends State<_Tech> {
  HostResult? _host;

  @override
  void initState() {
    super.initState();
    VulneMobil.instance.installed.value = true;
    _scan();
  }

  Future<void> _scan() async {
    final address = InternetAddress('127.0.0.5');
    final h = HostResult(address: address.address, hostname: 'kurumsal.ornek');
    for (final port in [21, 22, 80, 3306]) {
      final r = await probePort(address, port, const Duration(seconds: 1));
      if (r.state != PortState.open) continue;
      r.service = await grabService(address, port);
      h.ports.add(r);
    }
    setState(() => _host = h);
  }

  @override
  Widget build(BuildContext context) => _page(context, [
    const SizedBox(height: 12),
    if (_host != null) HostCard(host: _host!, initiallyExpanded: true),
  ]);
}
