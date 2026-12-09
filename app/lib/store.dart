import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'scan_controller.dart';

/// Kayıtlı (düzenli tekrar taranan) bir hedef.
class SavedTarget {
  SavedTarget({
    required this.id,
    required this.name,
    required this.target,
    required this.profile,
    this.customPorts = '',
    Map<String, Set<int>>? expected,
    DateTime? createdAt,
  }) : expected = expected ?? {},
       createdAt = createdAt ?? DateTime.now();

  final String id;
  String name;
  String target;
  PortProfile profile;
  String customPorts;

  /// Host adresi → açık olması normal sayılan portlar.
  final Map<String, Set<int>> expected;
  final DateTime createdAt;

  TargetSpec get spec => TargetSpec.parse(target);

  bool get hasExpectations => expected.values.any((s) => s.isNotEmpty);

  List<int> ports() => spec.kind == TargetKind.singlePort
      ? const []
      : portsForProfile(profile, custom: customPorts);

  String get profileLabel => spec.kind == TargetKind.singlePort
      ? 'Tek port'
      : profile == PortProfile.custom
      ? 'Özel: $customPorts'
      : profile.label;

  bool isExpected(String address, int port) =>
      expected[address]?.contains(port) ?? false;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'target': target,
    'profile': profile.name,
    'customPorts': customPorts,
    'createdAt': createdAt.toIso8601String(),
    'expected': {
      for (final e in expected.entries)
        if (e.value.isNotEmpty) e.key: (e.value.toList()..sort()),
    },
  };

  factory SavedTarget.fromJson(Map<String, Object?> j) => SavedTarget(
    id: j['id']! as String,
    name: j['name'] as String? ?? '',
    target: j['target'] as String? ?? '',
    profile: PortProfile.values.firstWhere(
      (p) => p.name == j['profile'],
      orElse: () => PortProfile.top100,
    ),
    customPorts: j['customPorts'] as String? ?? '',
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
    expected: {
      for (final e in ((j['expected'] as Map?) ?? const {}).entries)
        e.key as String: {for (final p in e.value as List) (p as num).toInt()},
    },
  );
}

/// Kayıtlı bir hedefin tek bir tarama sonucu.
class SavedScan {
  SavedScan({required this.id, required this.targetId, required this.report});

  final String id;
  final String targetId;
  final ScanReport report;

  Map<String, Object?> toJson() => {
    'id': id,
    'targetId': targetId,
    'report': report.toJson(),
  };

  factory SavedScan.fromJson(Map<String, Object?> j) => SavedScan(
    id: j['id']! as String,
    targetId: j['targetId']! as String,
    report: ScanReport.fromJson((j['report']! as Map).cast<String, Object?>()),
  );
}

/// Kayıtlı hedefler ve geçmiş taramaları; cihazda tek bir JSON dosyasında
/// saklanır. Karşılaştırma tarama sırasında değil, burada kayıtlı sonuçlar
/// üzerinden sonradan yapılır.
class SavedStore extends ChangeNotifier {
  SavedStore(this.file) {
    _load();
  }

  /// Hedef başına saklanan en fazla tarama.
  static const maxScansPerTarget = 30;

  static Future<SavedStore> open() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return SavedStore(File('${dir.path}/anyany_kayitli_taramalar.json'));
  }

  final File file;
  final List<SavedTarget> _targets = [];
  final Map<String, List<SavedScan>> _scans = {}; // en yeni başta

  /// Kayıtlı taramaları çalıştıran tek denetleyici (aynı anda bir tane).
  final ScanController runner = ScanController();
  String? runningId;
  String? loadError;

  List<SavedTarget> get targets => List.unmodifiable(_targets);

  SavedTarget? byId(String id) {
    for (final t in _targets) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<SavedScan> history(String targetId) =>
      List.unmodifiable(_scans[targetId] ?? const []);

  SavedScan? latest(String targetId) {
    final h = _scans[targetId];
    return (h == null || h.isEmpty) ? null : h.first;
  }

  /// En son tarama ile bir öncekinin karşılaştırması.
  ScanDiff? lastDiff(String targetId) {
    final h = _scans[targetId];
    if (h == null || h.isEmpty) return null;
    final t = byId(targetId);
    if (h.length < 2) {
      // Tek tarama: değişiklik yok ama beklenmeyenler hesaplansın.
      return ScanDiff.compare(
        h.first.report,
        h.first.report,
        expected: t?.expected ?? const {},
      );
    }
    return ScanDiff.compare(
      h[1].report,
      h.first.report,
      expected: t?.expected ?? const {},
    );
  }

  /// [scan] ile geçmişte ondan bir önceki taramanın karşılaştırması.
  ScanDiff? diffWithPrevious(SavedScan scan) {
    final h = _scans[scan.targetId] ?? const <SavedScan>[];
    final i = h.indexWhere((s) => s.id == scan.id);
    if (i < 0 || i + 1 >= h.length) return null;
    return ScanDiff.compare(
      h[i + 1].report,
      scan.report,
      expected: byId(scan.targetId)?.expected ?? const {},
    );
  }

  SavedTarget add({
    required String name,
    required String target,
    required PortProfile profile,
    String customPorts = '',
    ScanReport? firstReport,
  }) {
    final t = SavedTarget(
      id: _newId(),
      name: name,
      target: target,
      profile: profile,
      customPorts: customPorts,
    );
    _targets.add(t);
    if (firstReport != null && !firstReport.cancelled) {
      _insertReport(t.id, firstReport);
    }
    _changed();
    return t;
  }

  void update(
    SavedTarget t, {
    required String name,
    required String target,
    required PortProfile profile,
    required String customPorts,
  }) {
    t
      ..name = name
      ..target = target
      ..profile = profile
      ..customPorts = customPorts;
    _changed();
  }

  void remove(String targetId) {
    if (runningId == targetId) runner.cancel();
    _targets.removeWhere((t) => t.id == targetId);
    _scans.remove(targetId);
    _changed();
  }

  void removeScan(SavedScan scan) {
    _scans[scan.targetId]?.removeWhere((s) => s.id == scan.id);
    _changed();
  }

  void toggleExpected(String targetId, String address, int port) {
    final t = byId(targetId);
    if (t == null) return;
    final set = t.expected.putIfAbsent(address, () => <int>{});
    if (!set.remove(port)) set.add(port);
    if (set.isEmpty) t.expected.remove(address);
    _changed();
  }

  /// Son taramada açık olan tüm portları beklenen olarak işaretler.
  void expectAllFromLatest(String targetId) {
    final t = byId(targetId);
    final scan = latest(targetId);
    if (t == null || scan == null) return;
    for (final h in scan.report.hosts) {
      final open = h.openPorts.map((p) => p.port);
      if (open.isEmpty) continue;
      t.expected.putIfAbsent(h.address, () => <int>{}).addAll(open);
    }
    _changed();
  }

  void clearExpected(String targetId) {
    byId(targetId)?.expected.clear();
    _changed();
  }

  bool isRunning(String targetId) => runner.running && runningId == targetId;

  /// Kayıtlı hedefi tarar; bitince sonuç geçmişe eklenir.
  Future<void> run(SavedTarget t, ScanOptions options) async {
    final spec = t.spec;
    runningId = t.id;
    await runner.start(
      spec,
      t.ports(),
      options,
      onFinished: (report) {
        if (byId(t.id) == null) return; // tarama sürerken silindi
        addReport(t.id, report);
      },
    );
    notifyListeners();
  }

  /// Bir tarama sonucunu hedefin geçmişine (en yeni olarak) ekler.
  void addReport(String targetId, ScanReport report) {
    if (byId(targetId) == null) return;
    _insertReport(targetId, report);
    _changed();
  }

  void _insertReport(String targetId, ScanReport report) {
    final list = _scans.putIfAbsent(targetId, () => []);
    list.insert(0, SavedScan(id: _newId(), targetId: targetId, report: report));
    if (list.length > maxScansPerTarget) {
      list.removeRange(maxScansPerTarget, list.length);
    }
  }

  void _changed() {
    _save();
    notifyListeners();
  }

  void _load() {
    try {
      if (!file.existsSync()) return;
      final j = (jsonDecode(file.readAsStringSync()) as Map)
          .cast<String, Object?>();
      for (final t in (j['targets'] as List? ?? const [])) {
        _targets.add(SavedTarget.fromJson((t as Map).cast<String, Object?>()));
      }
      for (final s in (j['scans'] as List? ?? const [])) {
        try {
          final scan = SavedScan.fromJson((s as Map).cast<String, Object?>());
          _scans.putIfAbsent(scan.targetId, () => []).add(scan);
        } catch (_) {
          // Bozuk tek bir kayıt diğerlerini engellemesin.
        }
      }
      for (final list in _scans.values) {
        list.sort((a, b) => b.report.startedAt.compareTo(a.report.startedAt));
      }
    } catch (e) {
      loadError = 'Kayıtlı taramalar okunamadı: $e';
      // Bozuk dosyayı ezmeden kenara al.
      try {
        file.renameSync(
          '${file.path}.bozuk-${DateTime.now().millisecondsSinceEpoch}',
        );
      } catch (_) {}
    }
  }

  void _save() {
    final data = {
      'version': 1,
      'targets': [for (final t in _targets) t.toJson()],
      'scans': [
        for (final list in _scans.values)
          for (final s in list) s.toJson(),
      ],
    };
    final tmp = File('${file.path}.tmp');
    tmp.writeAsStringSync(jsonEncode(data), flush: true);
    tmp.renameSync(file.path);
  }

  static final _rand = Random();
  static String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_rand.nextInt(1 << 20).toRadixString(36)}';

  @override
  void dispose() {
    runner.dispose();
    super.dispose();
  }
}

/// "09.12.2026 12:05"
String formatDateTime(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final l = d.toLocal();
  return '${two(l.day)}.${two(l.month)}.${l.year} ${two(l.hour)}:${two(l.minute)}';
}
