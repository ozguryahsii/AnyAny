/// Tarama motoru. UI ve CLI bu sınıfı kullanır; olaylar [Stream] olarak akar.
///
/// Motor yalnızca tarar ve sonucu üretir. Önceki taramalarla karşılaştırma
/// bilinçli olarak burada yapılmaz; bu iş kayıtlı sonuçlar üzerinden sonradan
/// yapılır.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'ipv4.dart';
import 'models.dart';
import 'names.dart';
import 'network.dart';
import 'probe.dart';
import 'target.dart';

class ScanOptions {
  const ScanOptions({
    this.concurrency = 128,
    this.timeout = const Duration(milliseconds: 1000),
    this.discoveryTimeout = const Duration(milliseconds: 1200),
    this.grabBanners = true,
    this.resolveHostnames = true,
    this.discoveryPorts = defaultDiscoveryPorts,
    this.discoveryWakeDelay = const Duration(milliseconds: 2500),
  });

  /// Aynı anda açık tutulacak en fazla bağlantı sayısı.
  final int concurrency;

  /// Port taramasında bağlantı zaman aşımı.
  final Duration timeout;

  /// Host keşfinde bağlantı zaman aşımı.
  final Duration discoveryTimeout;
  final bool grabBanners;
  final bool resolveHostnames;

  /// ICMP kullanılamadığı için canlılık bu portlara TCP bağlantısıyla
  /// anlaşılır. Port açık VEYA bağlantı reddedildi (RST) ise host canlıdır.
  final List<int> discoveryPorts;

  /// Uyuyan cihazlar (telefonlar, akıllı cihazlar) ilk ARP sorusuna geç
  /// cevap verir. Keşif önce her adrese bir uyandırma bağlantısı gönderir,
  /// asıl soruları bu süre dolduktan sonra sorar.
  final Duration discoveryWakeDelay;

  static const defaultDiscoveryPorts = [
    80, 443, 22, 445, 139, 135, 3389, 8080, 53, 62078, 5000, 9100, 554, 8443, //
  ];
}

enum ScanPhase {
  resolving('Hedef çözümleniyor'),
  discovery('Canlı hostlar aranıyor'),
  portScan('Portlar taranıyor'),
  finishing('Sonuçlar tamamlanıyor');

  const ScanPhase(this.label);
  final String label;
}

sealed class ScanEvent {}

class ScanMessage extends ScanEvent {
  ScanMessage(this.text);
  final String text;
}

class ScanProgress extends ScanEvent {
  ScanProgress(this.phase, this.done, this.total);
  final ScanPhase phase;
  final int done;
  final int total;
  double get fraction => total == 0 ? 0 : done / total;
}

/// Yeni bir host bulundu veya bir host'un bilgisi (port, hostname) değişti.
class HostUpdated extends ScanEvent {
  HostUpdated(this.host);
  final HostResult host;
}

class ScanFinished extends ScanEvent {
  ScanFinished(this.report);
  final ScanReport report;
}

class ScanFailed extends ScanEvent {
  ScanFailed(this.message);
  final String message;
}

typedef PortProbe = Future<PortResult> Function(
    InternetAddress address, int port, Duration timeout);

class Scanner {
  Scanner([this.options = const ScanOptions(), PortProbe? probe])
      : _probe = probe ?? probePort;

  final ScanOptions options;

  /// Keşifte kullanılan bağlantı denemesi; testler sahte ağ verir.
  final PortProbe _probe;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  /// Taramayı durdurur; o ana kadarki sonuçlarla [ScanFinished] gelir.
  void cancel() => _cancelled = true;

  /// [target] için taramayı başlatır. [ports] tek port modunda yok sayılır;
  /// ağ modunda boşsa yalnızca host keşfi yapılır.
  Stream<ScanEvent> scan(TargetSpec target, List<int> ports) {
    final controller = StreamController<ScanEvent>();
    () async {
      try {
        await _run(target, ports, controller.add);
      } on _Failure catch (e) {
        controller.add(ScanFailed(e.message));
      } catch (e) {
        controller.add(ScanFailed('Beklenmeyen hata: $e'));
      } finally {
        await controller.close();
      }
    }();
    return controller.stream;
  }

  Future<void> _run(
    TargetSpec target,
    List<int> ports,
    void Function(ScanEvent) emit,
  ) async {
    final startedAt = DateTime.now();
    final hosts = <String, HostResult>{};
    var lastProgress = DateTime.fromMillisecondsSinceEpoch(0);

    void progress(ScanPhase phase, int done, int total, {bool force = false}) {
      final now = DateTime.now();
      if (force ||
          done == total ||
          now.difference(lastProgress).inMilliseconds >= 80) {
        lastProgress = now;
        emit(ScanProgress(phase, done, total));
      }
    }

    ScanReport report({
      required int addressesChecked,
      required int portsScanned,
      PortResult? single,
    }) {
      final list = hosts.values.toList()..sort((a, b) => a.compareByAddress(b));
      return ScanReport(
        target: target.input.isEmpty ? '(yerel ağ)' : target.input,
        startedAt: startedAt,
        finishedAt: DateTime.now(),
        hosts: list,
        portsScanned: portsScanned,
        addressesChecked: addressesChecked,
        cancelled: _cancelled,
        singlePort: single,
      );
    }

    var spec = target;
    if (spec.kind == TargetKind.localNetwork) {
      progress(ScanPhase.resolving, 0, 1, force: true);
      final nets = await detectLocalNetworks();
      if (nets.isEmpty) {
        throw _Failure(
            'Bağlı bir yerel ağ bulunamadı. Wi-Fi/Ethernet bağlantını kontrol et.');
      }
      emit(ScanMessage('Ağ algılandı: ${nets.first}'));
      spec = TargetSpec.parse(nets.first.cidr);
    }

    switch (spec.kind) {
      case TargetKind.singlePort:
        progress(ScanPhase.resolving, 0, 1, force: true);
        final address = await _resolve(spec.host!);
        final host = HostResult(
          address: address.address,
          hostname: spec.isDnsName ? spec.host : null,
        );
        hosts[host.address] = host;
        progress(ScanPhase.portScan, 0, 1, force: true);
        final result = await probePort(address, spec.port!, options.timeout);
        if (result.state == PortState.open && options.grabBanners) {
          result.service =
              await grabService(address, spec.port!, hostName: spec.host);
        }
        host.ports.add(result);
        if (!spec.isDnsName && options.resolveHostnames) {
          final n = await lookupDeviceName(host.address);
          host
            ..hostname = n?.name
            ..nameSource = n?.source.label;
        }
        emit(HostUpdated(host));
        progress(ScanPhase.portScan, 1, 1, force: true);
        emit(ScanFinished(
            report(addressesChecked: 1, portsScanned: 1, single: result)));
        return;

      case TargetKind.singleHost:
        progress(ScanPhase.resolving, 0, 1, force: true);
        final address = await _resolve(spec.host!);
        final host = HostResult(
          address: address.address,
          hostname: spec.isDnsName ? spec.host : null,
        );
        hosts[host.address] = host;
        if (spec.isDnsName) {
          emit(ScanMessage('${spec.host} → ${address.address}'));
        }
        emit(HostUpdated(host));
        final hostnameFuture = (!spec.isDnsName && options.resolveHostnames)
            ? lookupDeviceName(host.address).then((n) {
                if (n != null) {
                  host
                    ..hostname = n.name
                    ..nameSource = n.source.label;
                  emit(HostUpdated(host));
                }
              })
            : Future<void>.value();
        await _scanPorts([(address, host, spec.host)], ports, emit, progress);
        await hostnameFuture;
        emit(ScanFinished(
            report(addressesChecked: 1, portsScanned: ports.length)));
        return;

      case TargetKind.network:
        final alive = await _discover(spec.addresses, hosts, emit, progress);
        // Ad: ters DNS, yoksa mDNS, yoksa NetBIOS (aynı anda en fazla 16
        // cihaz; her biri 3 UDP soketi açar).
        final hostnameFutures = <Future<void>>[
          if (options.resolveHostnames)
            forEachLimited(alive, 16, (h) async {
              if (_cancelled) return;
              final n = await lookupDeviceName(h.address);
              if (n != null) {
                h
                  ..hostname = n.name
                  ..nameSource = n.source.label;
                emit(HostUpdated(h));
              }
            }),
        ];
        if (ports.isNotEmpty && !_cancelled && alive.isNotEmpty) {
          await _scanPorts(
            [for (final h in alive) (InternetAddress(h.address), h, null)],
            ports,
            emit,
            progress,
          );
        }
        progress(ScanPhase.finishing, 0, 1, force: true);
        await Future.wait(hostnameFutures);
        emit(ScanFinished(report(
          addressesChecked: spec.addresses.length,
          portsScanned: ports.length,
        )));
        return;

      case TargetKind.localNetwork:
        throw StateError('unreachable');
    }
  }

  Future<InternetAddress> _resolve(String host) async {
    try {
      final list = await resolveHost(host);
      if (list.isEmpty) throw _Failure('"$host" çözümlenemedi');
      return list.first;
    } on _Failure {
      rethrow;
    } on TimeoutException {
      throw _Failure('"$host" DNS sorgusu zaman aşımına uğradı (8 sn). '
          'DNS sunucusuna ulaşılamıyor olabilir.');
    } catch (e) {
      throw _Failure('"$host" DNS ile çözümlenemedi. Bu ad yalnızca şirket '
          'ağında veya VPN üzerindeyken çözülüyor olabilir; bağlantını ve adı '
          'kontrol et.\nAyrıntı: ${dnsErrorDetail(e)}');
    }
  }

  /// TCP tabanlı canlı host keşfi.
  ///
  /// Uyuyan cihazlar ilk ARP sorusuna geç cevap verir; tek seferlik bir
  /// denemede "yok" sayılır, ikinci taramada bulunurlardı. Bu yüzden adresler
  /// 256'lık gruplar halinde işlenir: önce her adrese tek bir uyandırma
  /// bağlantısı, [ScanOptions.discoveryWakeDelay] dolunca asıl sorular.
  Future<List<HostResult>> _discover(
    List<Ipv4> addresses,
    Map<String, HostResult> hosts,
    void Function(ScanEvent) emit,
    void Function(ScanPhase, int, int, {bool force}) progress,
  ) async {
    final probes = options.discoveryPorts;
    final hostConcurrency =
        (options.concurrency ~/ probes.length).clamp(4, 512);
    var done = 0;
    final alive = <HostResult>[];
    progress(ScanPhase.discovery, 0, addresses.length, force: true);

    void found(Ipv4 ip) {
      final h = HostResult(address: ip.toString());
      hosts[h.address] = h;
      alive.add(h);
      emit(HostUpdated(h));
    }

    const chunkSize = 256;
    for (var i = 0; i < addresses.length && !_cancelled; i += chunkSize) {
      final chunk =
          addresses.sublist(i, math.min(i + chunkSize, addresses.length));
      final wakeStart = DateTime.now();
      final pending = <Ipv4>[];

      // Uyandırma: adres başına tek bağlantı. Cevap veren zaten canlıdır.
      await _pool<Ipv4>(chunk, options.concurrency, (ip) async {
        final r = await _probe(InternetAddress(ip.toString()), probes.first,
            options.discoveryTimeout);
        if (_cancelled) return;
        if (r.state != PortState.filtered) {
          found(ip);
          done++;
          progress(ScanPhase.discovery, done, addresses.length);
        } else {
          pending.add(ip);
        }
      });

      final left =
          options.discoveryWakeDelay - DateTime.now().difference(wakeStart);
      if (left > Duration.zero && !_cancelled && pending.isNotEmpty) {
        await Future<void>.delayed(left);
      }

      pending.sort();
      await _pool<Ipv4>(pending, hostConcurrency, (ip) async {
        final isAlive =
            await _anyResponds(InternetAddress(ip.toString()), probes);
        done++;
        if (isAlive && !_cancelled) found(ip);
        progress(ScanPhase.discovery, done, addresses.length);
      });
    }
    alive.sort((a, b) => a.compareByAddress(b));
    return alive;
  }

  /// Portlardan herhangi biri açık ya da reddediyorsa true; ilk yanıtta döner.
  Future<bool> _anyResponds(InternetAddress address, List<int> ports) {
    final completer = Completer<bool>();
    var pending = ports.length;
    for (final port in ports) {
      _probe(address, port, options.discoveryTimeout).then((r) {
        pending--;
        if (completer.isCompleted) return;
        if (r.state != PortState.filtered) {
          completer.complete(true);
        } else if (pending == 0) {
          completer.complete(false);
        }
      });
    }
    return completer.future;
  }

  Future<void> _scanPorts(
    List<(InternetAddress, HostResult, String?)> targets,
    List<int> ports,
    void Function(ScanEvent) emit,
    void Function(ScanPhase, int, int, {bool force}) progress,
  ) async {
    final total = targets.length * ports.length;
    var done = 0;
    progress(ScanPhase.portScan, 0, total, force: true);

    Iterable<(InternetAddress, HostResult, String?, int)> jobs() sync* {
      // Portları host'lar arasında dağıt: bir host'a aynı anda yüklenme.
      for (final port in ports) {
        for (final t in targets) {
          yield (t.$1, t.$2, t.$3, port);
        }
      }
    }

    await _pool(jobs(), options.concurrency, (job) async {
      final (address, host, name, port) = job;
      final r = await probePort(address, port, options.timeout);
      if (r.state == PortState.open && !_cancelled) {
        if (options.grabBanners) {
          r.service = await grabService(address, port, hostName: name);
        }
        host.ports.add(r);
        emit(HostUpdated(host));
      }
      done++;
      progress(ScanPhase.portScan, done, total);
    });
  }

  /// Sınırlı eşzamanlılıkla iş kuyruğu çalıştırır.
  Future<void> _pool<T>(
    Iterable<T> items,
    int concurrency,
    Future<void> Function(T) task,
  ) async {
    final it = items.iterator;
    Future<void> worker() async {
      while (!_cancelled && it.moveNext()) {
        await task(it.current);
      }
    }

    await Future.wait([for (var i = 0; i < concurrency; i++) worker()]);
  }
}

/// DNS hatasının teknik ayrıntısı (işletim sistemi mesajı ve kodu).
String dnsErrorDetail(Object e) {
  if (e is SocketException) {
    final os = e.osError;
    if (os != null) return '${os.message} (kod ${os.errorCode})';
    return e.message;
  }
  return e.toString();
}

class _Failure implements Exception {
  _Failure(this.message);
  final String message;
}
