import 'dart:io';

import 'package:anyany/main.dart';
import 'package:anyany/settings.dart';
import 'package:anyany/store.dart';
import 'package:anyany/theme.dart';
import 'package:anyany/widgets/dns_view.dart';
import 'package:anyany/widgets/free_ip_view.dart';
import 'package:anyany_core/anyany_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void iphone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget host(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(body: ListView(children: [child])),
);

DnsAnswer ans(
  String name,
  DnsStatus status, {
  List<String> values = const [],
  String? address = '1.2.3.4',
  String? detail,
}) => DnsAnswer(
  server: DnsServer(name, 'Ülke', address),
  status: status,
  values: values,
  elapsed: const Duration(milliseconds: 24),
  detail: detail,
  via: 'UDP',
);

FilledButton button(WidgetTester tester, String label) => tester.widget(
  find.ancestor(of: find.text(label), matching: find.byType(FilledButton)),
);

void main() {
  testWidgets('üç düğme: yazılana göre etkin olur', (tester) async {
    iphone(tester);
    SharedPreferences.setMockInitialValues({'disclaimerAccepted': true});
    await tester.pumpWidget(
      AnyAnyApp(
        settings: await AppSettings.load(),
        store: SavedStore(
          File('${Directory.systemTemp.createTempSync('a').path}/k.json'),
        ),
        showSplash: false,
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField).first;

    await tester.enterText(field, 'sunucu.ornek.com');
    await tester.pump();
    expect(button(tester, 'Tara').onPressed, isNotNull);
    expect(button(tester, 'DNS sorgula').onPressed, isNotNull);
    expect(button(tester, 'Boş IP bul').onPressed, isNull);

    await tester.enterText(field, '10.0.0.5:443');
    await tester.pump();
    expect(button(tester, 'Kontrol et').onPressed, isNotNull);
    expect(button(tester, 'DNS sorgula').onPressed, isNotNull);

    await tester.enterText(field, '192.168.1.0/24');
    await tester.pump();
    expect(button(tester, 'Tara').onPressed, isNotNull);
    expect(button(tester, 'DNS sorgula').onPressed, isNull);
    expect(button(tester, 'Boş IP bul').onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DNS: herkes aynıysa tek grup, açınca sunucular', (tester) async {
    iphone(tester);
    await tester.pumpWidget(
      host(
        DnsResultView(
          name: 'ornek.com',
          type: DnsType.a,
          total: 4,
          running: false,
          reverse: false,
          answers: [
            ans(
              'Cihazının DNS\'i',
              DnsStatus.ok,
              values: ['93.184.215.14'],
              address: null,
            ),
            ans('Google', DnsStatus.ok, values: ['93.184.215.14']),
            ans('Yandex', DnsStatus.ok, values: ['93.184.215.14']),
            ans('KT', DnsStatus.unreachable, detail: 'yanıt yok (zaman aşımı)'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tüm sunucular aynı (3/3)'), findsOneWidget);
    expect(find.text('93.184.215.14'), findsOneWidget);
    expect(find.text('3 sunucu'), findsOneWidget);
    expect(find.textContaining('Yandex', findRichText: true), findsNothing);

    await tester.tap(find.text('93.184.215.14'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Yandex', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DNS: farklı cevaplar ayrı gruplanır', (tester) async {
    iphone(tester);
    await tester.pumpWidget(
      host(
        DnsResultView(
          name: 'btdestek.ornek.com.tr',
          type: DnsType.a,
          total: 4,
          running: false,
          reverse: false,
          answers: [
            ans(
              'Cihazının DNS\'i',
              DnsStatus.ok,
              values: ['10.20.1.5'],
              address: null,
            ),
            ans('Google', DnsStatus.notFound, detail: 'NXDOMAIN'),
            ans('Cloudflare', DnsStatus.notFound, detail: 'NXDOMAIN'),
            ans('Quad9', DnsStatus.notFound, detail: 'NXDOMAIN'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sunucular farklı cevap veriyor'), findsOneWidget);
    expect(find.text('10.20.1.5'), findsOneWidget);
    expect(find.text('1 sunucu: Cihazının DNS\'i'), findsOneWidget);
    expect(find.text('bulunamadı'), findsOneWidget);
    expect(find.text('3 sunucu: Google, Cloudflare, Quad9'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Boş IP sonucu iPhone boyutunda düzgün çizilir', (tester) async {
    iphone(tester);
    final spec = TargetSpec.parse('192.168.1.0/24');
    final r = computeFreeIps(
      addresses: spec.addresses,
      responding: ['192.168.1.1', '192.168.1.10', '192.168.1.80'],
      arpTable: {'192.168.1.20'},
      names: {
        '192.168.1.1': const DeviceName('modem.lan', NameSource.dns),
        '192.168.1.80': const DeviceName('NAS', NameSource.netbios),
      },
    );
    await tester.pumpWidget(
      host(FreeIpView(result: r, network: '192.168.1.0/24')),
    );
    await tester.pumpAndSettle();
    expect(find.text('250 boş IP'), findsOneWidget);
    expect(find.text('192.168.1.2 – 192.168.1.9'), findsOneWidget);
    expect(find.text('192.168.1.81 – 192.168.1.254'), findsOneWidget);
    expect(find.textContaining('1 sessiz cihaz'), findsOneWidget);

    await tester.ensureVisible(find.textContaining('Dolu: yanıt veren'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Dolu: yanıt veren'));
    await tester.pumpAndSettle();
    expect(find.text('192.168.1.80'), findsOneWidget);
    expect(
      find.textContaining('modem.lan', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('NAS  NetBIOS', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
