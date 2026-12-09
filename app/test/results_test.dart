import 'package:anyany/theme.dart';
import 'package:anyany/widgets/results.dart';
import 'package:anyany_core/anyany_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

HostResult _host() {
  final h = HostResult(address: '192.168.1.80', hostname: 'nas.local');
  h.ports.addAll([
    PortResult(
      port: 5000,
      state: PortState.open,
      latency: const Duration(milliseconds: 20),
      service: const ServiceInfo(name: 'http', banner: 'nginx (200 OK)'),
    ),
    PortResult(
      port: 443,
      state: PortState.open,
      service: ServiceInfo(
        name: 'https',
        banner: 'Apache',
        tls: TlsInfo(
          subject: 'CN=nas.local',
          issuer: 'CN=nas.local',
          validUntil: DateTime(2030),
        ),
      ),
    ),
    PortResult(port: 23, state: PortState.open),
  ]);
  return h;
}

void main() {
  for (final expanded in [false, true]) {
    testWidgets('HostCard hatasız çizilir (açık: $expanded)', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: ListView(
              children: [
                HostCard(host: _host(), initiallyExpanded: expanded),
                HostCard(
                  host: _host(),
                  expectedPorts: {5000},
                  onToggleExpected: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Kapalı kartı aç.
      await tester.tap(find.text('192.168.1.80').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('nginx (200 OK)'), findsWidgets);
    });
  }
}
