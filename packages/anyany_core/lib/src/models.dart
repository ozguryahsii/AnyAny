import 'ipv4.dart';
import 'risk.dart';
import 'tech.dart';

enum PortState {
  open('Açık'),
  closed('Kapalı'),
  filtered('Yanıt yok');

  const PortState(this.label);
  final String label;
}

class ServiceInfo {
  const ServiceInfo({this.name, this.banner, this.tls, this.techs = const []});

  /// Tahmini servis adı (ör. "ssh", "http").
  final String? name;

  /// Sunucudan okunan ilk satır veya HTTP Server başlığı.
  final String? banner;

  /// TLS sertifikası özeti (varsa).
  final TlsInfo? tls;

  /// Yanıttan anlaşılan yazılımlar ve sürümleri.
  final List<Tech> techs;

  factory ServiceInfo.fromJson(Map<String, Object?> j) => ServiceInfo(
        name: j['name'] as String?,
        banner: j['banner'] as String?,
        tls: j['tls'] == null
            ? null
            : TlsInfo.fromJson((j['tls']! as Map).cast<String, Object?>()),
        techs: [
          for (final t in (j['techs'] as List? ?? const []))
            Tech.fromJson((t as Map).cast<String, Object?>()),
        ],
      );

  Map<String, Object?> toJson() => {
        if (name != null) 'name': name,
        if (banner != null) 'banner': banner,
        if (tls != null) 'tls': tls!.toJson(),
        if (techs.isNotEmpty) 'techs': [for (final t in techs) t.toJson()],
      };
}

class TlsInfo {
  const TlsInfo({
    required this.subject,
    required this.issuer,
    required this.validUntil,
  });

  final String subject;
  final String issuer;
  final DateTime validUntil;

  bool get selfSigned => subject == issuer;
  bool get expired => validUntil.isBefore(DateTime.now());
  int get daysLeft => validUntil.difference(DateTime.now()).inDays;

  String summary() {
    final cn = RegExp(r'CN=([^,/]+)').firstMatch(subject)?.group(1) ?? subject;
    final parts = <String>['TLS: $cn'];
    if (expired) {
      parts.add('SÜRESİ DOLMUŞ');
    } else {
      parts.add('$daysLeft gün geçerli');
    }
    if (selfSigned) parts.add('self-signed');
    return parts.join(' · ');
  }

  factory TlsInfo.fromJson(Map<String, Object?> j) => TlsInfo(
        subject: j['subject'] as String? ?? '',
        issuer: j['issuer'] as String? ?? '',
        validUntil: DateTime.parse(j['validUntil']! as String),
      );

  Map<String, Object?> toJson() => {
        'subject': subject,
        'issuer': issuer,
        'validUntil': validUntil.toIso8601String(),
        'selfSigned': selfSigned,
      };
}

class PortResult {
  PortResult({
    required this.port,
    required this.state,
    this.latency,
    this.service,
  });

  final int port;
  final PortState state;
  final Duration? latency;
  ServiceInfo? service;

  RiskRule? get risk => state == PortState.open ? riskForPort(port) : null;
  RiskLevel get riskLevel => risk?.level ?? RiskLevel.none;

  factory PortResult.fromJson(Map<String, Object?> j) => PortResult(
        port: (j['port']! as num).toInt(),
        state: PortState.values.byName(j['state'] as String? ?? 'open'),
        latency: j['latencyMs'] == null
            ? null
            : Duration(milliseconds: (j['latencyMs']! as num).toInt()),
        service: j['service'] == null
            ? null
            : ServiceInfo.fromJson(
                (j['service']! as Map).cast<String, Object?>()),
      );

  Map<String, Object?> toJson() => {
        'port': port,
        'state': state.name,
        if (latency != null) 'latencyMs': latency!.inMilliseconds,
        if (service != null) 'service': service!.toJson(),
        if (risk != null) 'risk': risk!.toJson(),
      };
}

class HostResult {
  HostResult({required this.address, this.hostname, this.nameSource});

  final String address;
  String? hostname;

  /// Adın nereden geldiği: "DNS", "mDNS", "NetBIOS".
  String? nameSource;
  final List<PortResult> ports = [];

  List<PortResult> get openPorts =>
      ports.where((p) => p.state == PortState.open).toList()
        ..sort((a, b) => a.port.compareTo(b.port));

  RiskLevel get maxRisk {
    var max = RiskLevel.none;
    for (final p in ports) {
      if (p.riskLevel.index > max.index) max = p.riskLevel;
    }
    return max;
  }

  int compareByAddress(HostResult other) =>
      compareAddresses(address, other.address);

  factory HostResult.fromJson(Map<String, Object?> j) {
    final h = HostResult(
      address: j['address']! as String,
      hostname: j['hostname'] as String?,
      nameSource: j['nameSource'] as String?,
    );
    for (final p in (j['ports'] as List? ?? const [])) {
      h.ports.add(PortResult.fromJson((p as Map).cast<String, Object?>()));
    }
    return h;
  }

  Map<String, Object?> toJson() => {
        'address': address,
        if (hostname != null) 'hostname': hostname,
        if (nameSource != null) 'nameSource': nameSource,
        'ports': [for (final p in openPorts) p.toJson()],
      };
}

/// Tamamlanmış (veya durdurulmuş) bir taramanın çıktısı.
class ScanReport {
  ScanReport({
    required this.target,
    required this.startedAt,
    required this.finishedAt,
    required this.hosts,
    required this.portsScanned,
    required this.addressesChecked,
    this.cancelled = false,
    this.singlePort,
  });

  final String target;
  final DateTime startedAt;
  final DateTime finishedAt;
  final List<HostResult> hosts;
  final int portsScanned;
  final int addressesChecked;
  final bool cancelled;

  /// Tek port kontrolünün sonucu (yalnızca o modda dolu).
  final PortResult? singlePort;

  Duration get duration => finishedAt.difference(startedAt);

  int get openPortCount => hosts.fold(0, (n, h) => n + h.openPorts.length);

  /// [toJson] çıktısından (ör. kayıtlı geçmiş veya CLI --json) geri okur.
  factory ScanReport.fromJson(Map<String, Object?> j) => ScanReport(
        target: j['target'] as String? ?? '',
        startedAt: DateTime.parse(j['startedAt']! as String),
        finishedAt: DateTime.parse(j['finishedAt']! as String),
        hosts: [
          for (final h in (j['hosts'] as List? ?? const []))
            HostResult.fromJson((h as Map).cast<String, Object?>()),
        ],
        portsScanned: (j['portsPerHost'] as num? ?? 0).toInt(),
        addressesChecked: (j['addressesChecked'] as num? ?? 0).toInt(),
        cancelled: j['cancelled'] as bool? ?? false,
        singlePort: j['singlePort'] == null
            ? null
            : PortResult.fromJson(
                (j['singlePort']! as Map).cast<String, Object?>()),
      );

  Map<String, Object?> toJson() => {
        'tool': 'AnyAny',
        'target': target,
        'startedAt': startedAt.toIso8601String(),
        'finishedAt': finishedAt.toIso8601String(),
        'durationMs': duration.inMilliseconds,
        'cancelled': cancelled,
        'addressesChecked': addressesChecked,
        'portsPerHost': portsScanned,
        if (singlePort != null) 'singlePort': singlePort!.toJson(),
        'hosts': [for (final h in hosts) h.toJson()],
      };
}
