import 'package:anyany/main.dart';

import 'dart:io';

import 'package:anyany/settings.dart';
import 'package:anyany/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

SavedStore tempStore() => SavedStore(
  File('${Directory.systemTemp.createTempSync('anyany').path}/kayit.json'),
);

void main() {
  Future<AppSettings> settings({bool accepted = true}) async {
    SharedPreferences.setMockInitialValues({'disclaimerAccepted': accepted});
    return AppSettings.load();
  }

  testWidgets('açılış ekranı kendiliğinden kaybolur', (tester) async {
    await tester.pumpWidget(
      AnyAnyApp(store: tempStore(), settings: await settings()),
    );
    expect(find.text('geçmek için tıkla'), findsOneWidget);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    expect(find.text('geçmek için tıkla'), findsNothing);
    expect(find.text('Hızlı Tarama'), findsOneWidget);
  });

  testWidgets('ilk açılışta yetki uyarısı çıkar', (tester) async {
    final s = await settings(accepted: false);
    await tester.pumpWidget(
      AnyAnyApp(store: tempStore(), settings: s, showSplash: false),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sadece yetkili olduğun sistemleri tara'), findsOneWidget);
    await tester.tap(find.text('Anladım, kabul ediyorum'));
    await tester.pumpAndSettle();
    expect(s.disclaimerAccepted, isTrue);
  });

  testWidgets('hedef ne yazıldığına göre yorumlanır', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AnyAnyApp(
        store: tempStore(),
        settings: await settings(),
        showSplash: false,
      ),
    );
    await tester.pumpAndSettle();

    final field = find.byType(TextField).first;
    await tester.enterText(field, '192.168.1.10:443');
    await tester.pump();
    expect(find.textContaining('Tek port kontrolü'), findsOneWidget);
    expect(find.text('Kontrol et'), findsOneWidget);

    await tester.enterText(field, 'sunucu.ornek.com');
    await tester.pump();
    expect(find.textContaining('DNS adı'), findsOneWidget);
    expect(find.text('Tara'), findsOneWidget);

    await tester.enterText(field, '10.0.0.0/24');
    await tester.pump();
    expect(find.textContaining('254 adres'), findsOneWidget);

    await tester.enterText(field, '999.1.1.1');
    await tester.pump();
    expect(find.text('Geçersiz IPv4 adresi'), findsOneWidget);
  });

  testWidgets('iPhone boyutunda taşma olmaz', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532); // iPhone 13/14
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AnyAnyApp(
        store: tempStore(),
        settings: await settings(),
        showSplash: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '192.168.1.0/24');
    await tester.pump();
    expect(find.textContaining('254 adres'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('açılış ekranı iPhone boyutunda taşmaz', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AnyAnyApp(store: tempStore(), settings: await settings()),
    );
    await tester.pump(const Duration(milliseconds: 600));
    // Arka plan tüm ekranı kaplamalı (önceden sol üste küçülüyordu).
    final background = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).gradient != null,
    );
    expect(tester.getSize(background), const Size(390, 844));
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(find.text('geçmek için tıkla'), findsNothing);
  });
}
