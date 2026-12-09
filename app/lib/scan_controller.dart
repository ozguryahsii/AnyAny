import 'dart:async';

import 'package:anyany_core/anyany_core.dart';
import 'package:flutter/foundation.dart';

/// Hızlı Tarama ekranının durumu. Tarama motorunu çalıştırır ve olayları
/// UI'ın okuyabileceği alanlara çevirir.
class ScanController extends ChangeNotifier {
  Scanner? _scanner;
  StreamSubscription<ScanEvent>? _sub;
  Timer? _ticker;

  bool running = false;
  TargetSpec? spec;
  ScanPhase? phase;
  int done = 0;
  int total = 0;
  DateTime? startedAt;
  Duration elapsed = Duration.zero;
  String? message;
  String? error;
  ScanReport? report;
  final Map<String, HostResult> _hosts = {};

  List<HostResult> get hosts => _hosts.values.toList();
  int get openPortCount =>
      _hosts.values.fold(0, (n, h) => n + h.openPorts.length);
  bool get hasResults => report != null || _hosts.isNotEmpty || error != null;

  double? get fraction =>
      total == 0 ? (running ? null : 0) : (done / total).clamp(0, 1);

  void Function(ScanReport report)? _onFinished;

  /// [onFinished] yalnızca tarama hatasız ve durdurulmadan biterse çağrılır.
  Future<void> start(
    TargetSpec target,
    List<int> ports,
    ScanOptions options, {
    void Function(ScanReport report)? onFinished,
  }) async {
    await stop();
    _onFinished = onFinished;
    _scanner = Scanner(options);
    spec = target;
    running = true;
    phase = null;
    done = 0;
    total = 0;
    message = null;
    error = null;
    report = null;
    _hosts.clear();
    startedAt = DateTime.now();
    elapsed = Duration.zero;
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      elapsed = DateTime.now().difference(startedAt!);
      notifyListeners();
    });
    notifyListeners();

    _sub = _scanner!.scan(target, ports).listen(_onEvent, onDone: _finish);
  }

  void _onEvent(ScanEvent e) {
    switch (e) {
      case ScanMessage(:final text):
        message = text;
      case ScanProgress():
        phase = e.phase;
        done = e.done;
        total = e.total;
      case HostUpdated(:final host):
        _hosts[host.address] = host;
      case ScanFinished(report: final r):
        report = r;
        for (final h in r.hosts) {
          _hosts[h.address] = h;
        }
        if (!r.cancelled) _onFinished?.call(r);
      case ScanFailed(message: final m):
        error = m;
    }
    notifyListeners();
  }

  void _finish() {
    running = false;
    _ticker?.cancel();
    if (startedAt != null) elapsed = DateTime.now().difference(startedAt!);
    notifyListeners();
  }

  /// Taramayı durdurur; motor o ana kadarki sonuçlarla raporu tamamlar.
  void cancel() => _scanner?.cancel();

  Future<void> stop() async {
    _scanner?.cancel();
    await _sub?.cancel();
    _sub = null;
    _ticker?.cancel();
    running = false;
  }

  void clear() {
    stop();
    spec = null;
    report = null;
    error = null;
    message = null;
    _hosts.clear();
    done = total = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
