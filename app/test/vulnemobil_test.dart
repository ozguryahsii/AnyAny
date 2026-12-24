import 'package:anyany/theme.dart';
import 'package:anyany/vulnemobil.dart';
import 'package:anyany/widgets/results.dart';
import 'package:anyany_core/anyany_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _nginx = Tech(product: 'nginx', name: 'nginx', version: '1.18.0');
const _ssh = Tech(
  product: 'openssh',
  name: 'OpenSSH',
  version: '9.6p1',
  distro: 'ubuntu',
);

HostResult _host() {
  final h = HostResult(
    address: '10.20.30.40',
    hostname: 'gizli-sunucu.sirket.local',
  );
  h.ports.addAll([
    PortResult(
      port: 22,
      state: PortState.open,
      service: const ServiceInfo(
        name: 'ssh',
        banner: 'SSH-2.0-OpenSSH_9.6p1 Ubuntu-3ubuntu13.5',
        techs: [_ssh],
      ),
    ),
    PortResult(
      port: 443,
      state: PortState.open,
      service: const ServiceInfo(
        name: 'https',
        banner: 'nginx/1.18.0 (200 OK)',
        techs: [
          _nginx,
          Tech(product: 'wordpress', name: 'WordPress'),
        ],
      ),
    ),
  ]);
  return h;
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: ListView(
          children: [HostCard(host: _host(), initiallyExpanded: true)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bağlantı', () {
    test('ANYANY.md biçimi', () {
      expect(
        vulneMobilUri(_nginx).toString(),
        'vulnemobil://incele?v=1&urun=nginx&surum=1.18.0&kaynak=anyany',
      );
      expect(
        vulneMobilUri(_ssh).toString(),
        'vulnemobil://incele?v=1&urun=openssh&surum=9.6p1&dagitim=ubuntu&kaynak=anyany',
      );
      expect(
        vulneMobilUri(const Tech(product: 'wordpress', name: 'WordPress'))
            .toString(),
        'vulnemobil://incele?v=1&urun=wordpress&kaynak=anyany',
      );
    });

    test('listede olmayan ad bir kez kodlanır', () {
      final u = vulneMobilUri(
        const Tech(product: 'Foo Server+', name: 'Foo Server+', version: '1.0'),
      )!;
      expect(u.query, 'v=1&urun=Foo+Server%2B&surum=1.0&kaynak=anyany');
      expect(u.queryParameters['urun'], 'Foo Server+');
    });

    test('kurala uymayan ürün adı için bağlantı yok', () {
      for (final bad in ['<script>', '../etc', 'a' * 65, 'ğüş', '']) {
        expect(
          vulneMobilUri(Tech(product: bad, name: bad)),
          isNull,
          reason: bad,
        );
      }
    });

    test('bağlantıda yalnız izin verilen alanlar var', () {
      for (final t in [_nginx, _ssh]) {
        final keys = vulneMobilUri(t)!.queryParameters.keys.toSet();
        expect(
          keys.difference({'v', 'urun', 'surum', 'dagitim', 'cpe', 'kaynak'}),
          isEmpty,
        );
      }
    });
  });

  testWidgets('VulneMobil yüklü değilse düğme yok, sürümler görünür', (
    tester,
  ) async {
    VulneMobil.instance.installed.value = false;
    await _pump(tester);
    expect(find.text('VulneMobil ile incele'), findsNothing);
    // Sürüm hem ürün etiketinde hem ham karşılama satırında geçer.
    expect(find.textContaining('1.18.0', findRichText: true), findsNWidgets(2));
    expect(find.textContaining('9.6p1', findRichText: true), findsNWidgets(2));
    expect(find.textContaining('ubuntu', findRichText: true), findsNWidgets(2));
    expect(
      find.textContaining('sürüm gizli', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('düğme açılan bağlantıda adres ve host adı yok', (tester) async {
    final opened = <Uri>[];
    final original = VulneMobil.instance.launcher;
    VulneMobil.instance.launcher = (uri) async {
      opened.add(uri);
      return true;
    };
    addTearDown(() => VulneMobil.instance.launcher = original);

    VulneMobil.instance.installed.value = true;
    addTearDown(() => VulneMobil.instance.installed.value = false);
    await _pump(tester);
    expect(find.text('VulneMobil ile incele'), findsNWidgets(3));
    await tester.tap(find.text('VulneMobil ile incele').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(opened, hasLength(1));
    final link = opened.single.toString();
    expect(
      link,
      'vulnemobil://incele?v=1&urun=openssh&surum=9.6p1&dagitim=ubuntu&kaynak=anyany',
    );
    expect(link, isNot(contains('10.20.30.40')));
    expect(link, isNot(contains('gizli-sunucu')));
  });

  test('yazılım gizliyse not', () {
    expect(
      hiddenSoftwareNote('cloudflare (301 Moved Permanently)'),
      startsWith('Cloudflare arkasında'),
    );
    expect(hiddenSoftwareNote('BigIP'), 'Yazılımını ve sürümünü göstermiyor');
  });
}
