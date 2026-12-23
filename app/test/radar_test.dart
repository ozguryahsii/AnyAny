import 'package:anyany/theme.dart';
import 'package:anyany/widgets/radar.dart';
import 'package:anyany_core/anyany_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Scaffold(body: Center(child: child)),
  ),
);

const blip = RadarBlip(id: 'a', angle: 0.2, radius: 0.6, color: brandMint);

void main() {
  testWidgets('tarama bitince radar durur (boşa çizim yok)', (tester) async {
    await tester.pumpWidget(host(const RadarView(blips: [], sweeping: true)));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(
      host(const RadarView(blips: [blip], sweeping: false)),
    );
    // Yeni noktanın halkası biter, sonra hiçbir şey çizilmez.
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('hareketi azalt açıkken radar hiç dönmez', (tester) async {
    await tester.pumpWidget(
      host(const RadarView(blips: [blip], sweeping: true), reduceMotion: true),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  test('DNS: aynı cevabı verenler aynı renk, ulaşılamayan en dışta', () {
    const a = DnsServer('A', 'X', '1.1.1.1');
    const b = DnsServer('B', 'X', '2.2.2.2');
    const c = DnsServer('C', 'X', '3.3.3.3');
    DnsAnswer ok(DnsServer s, String v) => DnsAnswer(
      server: s,
      status: DnsStatus.ok,
      values: [v],
      elapsed: const Duration(milliseconds: 40),
    );
    const rc = RadarColors(
      ring: Colors.grey,
      sweep: Colors.yellow,
      blip: Colors.green,
      label: Colors.white,
    );
    final blips = dnsRadarBlips(
      answers: [
        ok(a, '1.2.3.4'),
        ok(b, '1.2.3.4'),
        const DnsAnswer(server: c, status: DnsStatus.unreachable),
      ],
      servers: const [a, b, c],
      rc: rc,
      scheme: const ColorScheme.dark(),
    );
    expect(blips[0].color, blips[1].color);
    expect(blips[2].radius, greaterThan(0.9));
    expect(blips.map((b) => b.angle).toSet().length, 3);
  });
}
