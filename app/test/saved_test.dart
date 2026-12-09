import 'dart:io';

import 'package:anyany/main.dart';
import 'package:anyany/screens/saved_screen.dart';
import 'package:anyany/settings.dart';
import 'package:anyany/store.dart';
import 'package:anyany_core/anyany_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

File tempFile() =>
    File('${Directory.systemTemp.createTempSync('anyany').path}/kayit.json');

ScanReport report(DateTime at, Map<String, List<int>> open) => ScanReport(
  target: '192.168.1.0/24',
  startedAt: at,
  finishedAt: at.add(const Duration(seconds: 3)),
  portsScanned: 100,
  addressesChecked: 254,
  hosts: [
    for (final e in open.entries)
      HostResult(address: e.key)
        ..ports.addAll([
          for (final p in e.value)
            PortResult(
              port: p,
              state: PortState.open,
              service: ServiceInfo(name: serviceNameForPort(p)),
            ),
        ]),
  ],
);

void main() {
  group('SavedStore', () {
    test('kayıt, geçmiş ve beklenenler dosyaya yazılıp geri okunur', () {
      final file = tempFile();
      final a = SavedStore(file);
      final t = a.add(
        name: 'Ev',
        target: '192.168.1.0/24',
        profile: PortProfile.top100,
        firstReport: report(DateTime(2026, 12, 1), {
          '192.168.1.1': [80, 443],
        }),
      );
      a.toggleExpected(t.id, '192.168.1.1', 443);

      final b = SavedStore(file);
      expect(b.targets.single.name, 'Ev');
      expect(b.history(t.id), hasLength(1));
      expect(b.byId(t.id)!.isExpected('192.168.1.1', 443), isTrue);
      expect(b.byId(t.id)!.isExpected('192.168.1.1', 80), isFalse);
      // Tek tarama: beklenmeyen hesaplanır, değişiklik yoktur.
      final d = b.lastDiff(t.id)!;
      expect(d.hasChanges, isFalse);
      expect(d.unexpected.map((c) => c.port.port), [80]);
    });

    test('bozuk dosya kenara alınır, uygulama boş listeyle açılır', () {
      final file = tempFile()..writeAsStringSync('{bozuk');
      final s = SavedStore(file);
      expect(s.targets, isEmpty);
      expect(s.loadError, isNotNull);
      expect(file.existsSync(), isFalse);
      expect(
        file.parent.listSync().any((f) => f.path.contains('.bozuk-')),
        isTrue,
      );
    });

    test(
      'hedef başına en fazla ${SavedStore.maxScansPerTarget} tarama tutulur',
      () {
        final s = SavedStore(tempFile());
        final t = s.add(
          name: 'x',
          target: '10.0.0.1',
          profile: PortProfile.top100,
        );
        for (var i = 0; i < SavedStore.maxScansPerTarget + 5; i++) {
          s.addReport(t.id, report(DateTime(2026, 1, 1, 0, i), {}));
        }
        expect(s.history(t.id), hasLength(SavedStore.maxScansPerTarget));
        expect(
          s.latest(t.id)!.report.startedAt.minute,
          SavedStore.maxScansPerTarget + 4,
        );
        s.remove(t.id);
        expect(s.byId(t.id), isNull);
        expect(SavedStore(s.file).targets, isEmpty);
      },
    );

    test('kayıtlı hedef gerçekten taranır ve geçmişe eklenir', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((c) => c.destroy());
      addTearDown(server.close);

      final s = SavedStore(tempFile());
      final t = s.add(
        name: 'yerel',
        target: '127.0.0.1',
        profile: PortProfile.custom,
        customPorts: '${server.port}',
      );
      await s.run(
        t,
        const ScanOptions(grabBanners: false, resolveHostnames: false),
      );
      while (s.runner.running) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final latest = s.latest(t.id)!;
      expect(latest.report.hosts.single.openPorts.single.port, server.port);
    });
  });

  test('göreli zaman', () {
    final now = DateTime(2026, 12, 9, 12);
    expect(relativeTime(now, now: now), 'az önce');
    expect(
      relativeTime(now.subtract(const Duration(minutes: 5)), now: now),
      '5 dk önce',
    );
    expect(
      relativeTime(now.subtract(const Duration(days: 1)), now: now),
      'dün',
    );
  });

  testWidgets('Kayıtlı Taramalar: ekle, değişiklikleri ve geçmişi gör', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532); // iPhone
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'disclaimerAccepted': true});
    final settings = await AppSettings.load();
    final store = SavedStore(tempFile());

    // İki geçmiş taraması olan bir kayıt: 22 yeni açılmış, 80 kapanmış.
    final t = store.add(
      name: 'Ofis ağı',
      target: '192.168.1.0/24',
      profile: PortProfile.top100,
      firstReport: report(DateTime(2026, 12, 1, 9), {
        '192.168.1.1': [80, 443],
      }),
    );
    store.toggleExpected(t.id, '192.168.1.1', 443);
    store.add(name: 'Boş', target: '10.9.9.9', profile: PortProfile.top100);
    store.addReport(
      t.id,
      report(DateTime(2026, 12, 8, 9), {
        '192.168.1.1': [22, 443],
      }),
    );
    // Dosyadan yeniden yüklenen hâliyle çalışsın.
    final loaded = SavedStore(store.file);

    await tester.pumpWidget(
      AnyAnyApp(settings: settings, store: loaded, showSplash: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kayıtlı Taramalar'));
    await tester.pumpAndSettle();
    expect(find.text('Ofis ağı'), findsOneWidget);
    expect(find.text('2 değişiklik'), findsOneWidget);
    expect(find.text('1 beklenmeyen'), findsOneWidget);
    expect(find.text('Henüz taranmadı'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Ofis ağı'));
    await tester.pumpAndSettle();
    expect(find.text('Son tarama ne değişti?'), findsOneWidget);
    expect(find.text('Yeni açılan portlar (1)'), findsOneWidget);
    expect(find.text('Kapanan portlar (1)'), findsOneWidget);
    expect(find.text('Beklenmeyen açık portlar (1)'), findsOneWidget);
    expect(find.text('Beklenen'), findsOneWidget); // 443
    expect(find.text('Beklenmeyen'), findsOneWidget); // 22
    expect(tester.takeException(), isNull);

    // 22'yi beklenen yap → beklenmeyen bölümü kaybolur.
    final toggle = find.byTooltip(
      'Bu port burada normal: beklenen olarak işaretle',
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.textContaining('Beklenmeyen açık portlar'), findsNothing);
    expect(loaded.byId(t.id)!.isExpected('192.168.1.1', 22), isTrue);

    // Geçmiş: iki taramayı seçip karşılaştır.
    final compare = find.widgetWithText(TextButton, 'Karşılaştır');
    await tester.scrollUntilVisible(compare, 300);
    await tester.tap(compare);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(Checkbox).last, 300);
    await tester.tap(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Karşılaştır'));
    await tester.pumpAndSettle();
    expect(find.text('2 değişiklik'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('yeni kayıt penceresi hedefi doğrular', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'disclaimerAccepted': true});
    final store = SavedStore(tempFile());
    await tester.pumpWidget(
      AnyAnyApp(
        settings: await AppSettings.load(),
        store: store,
        showSplash: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kayıtlı Taramalar'));
    await tester.pumpAndSettle();
    expect(find.text('Henüz kayıtlı tarama yok'), findsOneWidget);

    await tester.tap(find.text('Yeni kayıt').last);
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextField)).at(1),
      '999.1.1.1',
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('Geçersiz IPv4 adresi'), findsOneWidget);

    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextField)).at(1),
      '192.168.1.1',
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(store.targets.single.name, '192.168.1.1');
    // Kaydedince ayrıntı ekranı açılır.
    expect(find.text('Henüz taranmadı'), findsOneWidget);
    expect(find.text('Tara'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
