/// İki tarama sonucunun karşılaştırması.
///
/// Tarama sırasında değil, kayıtlı iki rapor üzerinden sonradan yapılır;
/// bu yüzden geçmişteki herhangi iki tarama karşılaştırılabilir.
library;

import 'ipv4.dart';
import 'models.dart';

class PortChange {
  const PortChange(this.address, this.hostname, this.port);

  final String address;
  final String? hostname;
  final PortResult port;
}

class ScanDiff {
  ScanDiff._({
    required this.older,
    required this.newer,
    required this.newlyOpened,
    required this.closed,
    required this.hostsAppeared,
    required this.hostsDisappeared,
    required this.unexpected,
    required this.missingExpected,
  });

  final ScanReport older;
  final ScanReport newer;

  /// Eskide kapalı/yokken yenide açık olan portlar.
  final List<PortChange> newlyOpened;

  /// Eskide açıkken yenide açık olmayan portlar (host hâlâ yanıt veriyor).
  final List<PortChange> closed;

  /// Yalnızca yeni taramada görülen hostlar.
  final List<HostResult> hostsAppeared;

  /// Eskide olup yeni taramada yanıt vermeyen hostlar.
  final List<HostResult> hostsDisappeared;

  /// Yeni taramada açık olup "beklenen" olarak işaretlenmemiş portlar.
  /// Hiç beklenen port tanımlanmamışsa boştur.
  final List<PortChange> unexpected;

  /// Beklenen olarak işaretlenmiş ama yeni taramada açık olmayan portlar.
  final List<(String address, int port)> missingExpected;

  bool get hasChanges =>
      newlyOpened.isNotEmpty ||
      closed.isNotEmpty ||
      hostsAppeared.isNotEmpty ||
      hostsDisappeared.isNotEmpty;

  int get changeCount =>
      newlyOpened.length +
      closed.length +
      hostsAppeared.length +
      hostsDisappeared.length;

  /// [expected]: host adresi → o host'ta açık olması normal sayılan portlar.
  static ScanDiff compare(
    ScanReport older,
    ScanReport newer, {
    Map<String, Set<int>> expected = const {},
  }) {
    final oldHosts = {for (final h in older.hosts) h.address: h};
    final newHosts = {for (final h in newer.hosts) h.address: h};

    final opened = <PortChange>[];
    final closed = <PortChange>[];
    final appeared = <HostResult>[];
    final disappeared = <HostResult>[];

    for (final h in newer.hosts) {
      final before = oldHosts[h.address];
      if (before == null) {
        appeared.add(h);
        for (final p in h.openPorts) {
          opened.add(PortChange(h.address, h.hostname, p));
        }
        continue;
      }
      final wasOpen = {for (final p in before.openPorts) p.port};
      final isOpen = {for (final p in h.openPorts) p.port};
      for (final p in h.openPorts) {
        if (!wasOpen.contains(p.port)) {
          opened.add(PortChange(h.address, h.hostname, p));
        }
      }
      for (final p in before.openPorts) {
        if (!isOpen.contains(p.port)) {
          closed.add(PortChange(h.address, h.hostname ?? before.hostname, p));
        }
      }
    }
    for (final h in older.hosts) {
      if (!newHosts.containsKey(h.address)) disappeared.add(h);
    }

    final unexpected = <PortChange>[];
    final missing = <(String, int)>[];
    if (expected.values.any((s) => s.isNotEmpty)) {
      for (final h in newer.hosts) {
        final allowed = expected[h.address] ?? const <int>{};
        for (final p in h.openPorts) {
          if (!allowed.contains(p.port)) {
            unexpected.add(PortChange(h.address, h.hostname, p));
          }
        }
      }
      for (final e in expected.entries) {
        final open = {
          for (final p in newHosts[e.key]?.openPorts ?? const <PortResult>[])
            p.port,
        };
        for (final port in e.value) {
          if (!open.contains(port)) missing.add((e.key, port));
        }
      }
    }

    int byChange(PortChange a, PortChange b) {
      final c = compareAddresses(a.address, b.address);
      return c != 0 ? c : a.port.port.compareTo(b.port.port);
    }

    int byHost(HostResult a, HostResult b) => a.compareByAddress(b);

    missing.sort((a, b) {
      final c = compareAddresses(a.$1, b.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });

    return ScanDiff._(
      older: older,
      newer: newer,
      newlyOpened: opened..sort(byChange),
      closed: closed..sort(byChange),
      hostsAppeared: appeared..sort(byHost),
      hostsDisappeared: disappeared..sort(byHost),
      unexpected: unexpected..sort(byChange),
      missingExpected: missing,
    );
  }
}
