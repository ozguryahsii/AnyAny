/// Kullanıcının yazdığı tek satırlık hedef ifadesini çözümler.
///
/// Desteklenen biçimler:
/// * boş                      -> yerel ağ keşfi
/// * `192.168.1.10:443`       -> tek port kontrolü
/// * `ornek.com:22`           -> tek port kontrolü (DNS)
/// * `[2001:db8::1]:443`      -> tek port kontrolü (IPv6)
/// * `192.168.1.10`           -> tek host port taraması
/// * `ornek.com`              -> tek host port taraması (DNS)
/// * `192.168.1.0/24`         -> ağ taraması (CIDR)
/// * `192.168.1.10-50`        -> ağ taraması (aralık)
/// * `192.168.1.10-192.168.1.50`
/// * `https://ornek.com/sayfa` -> tek host port taraması (yol yok sayılır)
/// * `https://ornek.com:8443`  -> tek port kontrolü
library;

import 'ipv4.dart';

enum TargetKind {
  /// Hiçbir şey yazılmadı: bağlı olunan ağ keşfedilecek.
  localNetwork,

  /// Belirli bir host üzerinde tek bir port kontrol edilecek.
  singlePort,

  /// Tek bir host üzerinde port profili taranacak.
  singleHost,

  /// Birden çok adres: önce canlı host keşfi, sonra port taraması.
  network,
}

class TargetSpec {
  TargetSpec._({
    required this.kind,
    required this.input,
    this.host,
    this.port,
    this.addresses = const [],
  });

  final TargetKind kind;

  /// Kullanıcının yazdığı (kırpılmış) metin.
  final String input;

  /// [TargetKind.singlePort] ve [TargetKind.singleHost] için IP veya DNS adı.
  final String? host;

  /// [TargetKind.singlePort] için port.
  final int? port;

  /// [TargetKind.network] için genişletilmiş IPv4 adresleri.
  final List<Ipv4> addresses;

  bool get isDnsName => host != null && !isIpLiteral(host!);

  /// Kullanıcıya gösterilecek kısa açıklama.
  String describe() {
    switch (kind) {
      case TargetKind.localNetwork:
        return 'Bağlı olduğun ağ keşfedilecek';
      case TargetKind.singlePort:
        return 'Tek port kontrolü: $host → $port';
      case TargetKind.singleHost:
        return isDnsName
            ? 'Host taraması (DNS): $host'
            : 'Host taraması: $host';
      case TargetKind.network:
        return 'Ağ taraması: ${addresses.length} adres';
    }
  }

  /// Bu kadar adresin üzerindeki ağ taramaları reddedilir (/16).
  static const maxNetworkSize = 65536;

  /// Web adresini "host" ya da "host:port" biçimine indirir. Adres değilse
  /// null döner.
  static String? _stripUrl(String input) {
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*://').hasMatch(input)) {
      final uri = Uri.tryParse(input);
      if (uri == null || uri.host.isEmpty) {
        throw const FormatException('Geçersiz adres (örn. https://ornek.com)');
      }
      final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
      final explicitPort =
          RegExp(r'^[^/]*://(?:[^@/]*@)?(?:\[[^\]]*\]|[^:/]*):\d+')
              .hasMatch(input);
      return explicitPort ? '$host:${uri.port}' : host;
    }
    // "ornek.com/sayfa": yolu at. CIDR (192.168.1.0/24) dokunulmaz.
    final slash = input.indexOf('/');
    if (slash > 0) {
      final head = input.substring(0, slash);
      if (RegExp(r'[a-zA-Z]').hasMatch(head) && !head.contains(':')) {
        return head;
      }
      if (RegExp(r'^[a-zA-Z0-9.\-]+:\d+$').hasMatch(head) &&
          RegExp(r'[a-zA-Z]').hasMatch(head)) {
        return head;
      }
    }
    return null;
  }

  static TargetSpec parse(String raw) {
    final input = raw.trim();
    if (input.isEmpty) {
      return TargetSpec._(kind: TargetKind.localNetwork, input: input);
    }
    if (RegExp(r'\s').hasMatch(input)) {
      throw const FormatException('Hedef boşluk içeremez');
    }
    final fromUrl = _stripUrl(input);
    if (fromUrl != null) return parse(fromUrl);

    // CIDR: 192.168.1.0/24
    if (input.contains('/')) {
      final parts = input.split('/');
      if (parts.length != 2) throw const FormatException('Geçersiz CIDR');
      final base = Ipv4.tryParse(parts[0]);
      final prefix = int.tryParse(parts[1]);
      if (base == null || prefix == null || prefix < 0 || prefix > 32) {
        throw const FormatException('Geçersiz CIDR (örn. 192.168.1.0/24)');
      }
      // Boyut, liste kurulmadan önce kontrol edilir: "/2" yazarken bir
      // milyar adreslik liste kurmaya çalışıp donmasın.
      final size = 1 << (32 - prefix);
      _checkSize(prefix >= 31 ? size : size - 2);
      final hosts = Ipv4.cidrHosts(base, prefix);
      return TargetSpec._(
          kind: TargetKind.network, input: input, addresses: hosts);
    }

    // Aralık: 192.168.1.10-50 veya 192.168.1.10-192.168.1.50
    final range =
        RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3})-(\S+)$').firstMatch(input);
    if (range != null) {
      final start = Ipv4.tryParse(range.group(1)!);
      if (start == null) throw const FormatException('Geçersiz başlangıç IP');
      final endText = range.group(2)!;
      Ipv4? end;
      if (RegExp(r'^\d{1,3}$').hasMatch(endText)) {
        final last = int.parse(endText);
        if (last > 255) throw const FormatException('Geçersiz aralık sonu');
        end = Ipv4((start.value & 0xFFFFFF00) | last);
      } else {
        end = Ipv4.tryParse(endText);
      }
      if (end == null) throw const FormatException('Geçersiz aralık sonu');
      if (end.value < start.value) {
        throw const FormatException('Aralık sonu başlangıçtan küçük olamaz');
      }
      _checkSize(end.value - start.value + 1);
      return TargetSpec._(
        kind: TargetKind.network,
        input: input,
        addresses: [
          for (var v = start.value; v <= end.value; v++) Ipv4(v),
        ],
      );
    }

    // [IPv6]:port
    final v6Port = RegExp(r'^\[([0-9a-fA-F:.]+)\]:(\d+)$').firstMatch(input);
    if (v6Port != null) {
      return TargetSpec._(
        kind: TargetKind.singlePort,
        input: input,
        host: v6Port.group(1),
        port: _parsePort(v6Port.group(2)!),
      );
    }

    // Çıplak IPv6
    if (input.contains(':') && input.indexOf(':') != input.lastIndexOf(':')) {
      if (!_looksLikeIpv6(input)) {
        throw const FormatException('Geçersiz IPv6 adresi');
      }
      return TargetSpec._(
          kind: TargetKind.singleHost, input: input, host: input);
    }

    // host:port
    if (input.contains(':')) {
      final idx = input.lastIndexOf(':');
      final host = input.substring(0, idx);
      final port = _parsePort(input.substring(idx + 1));
      _checkHost(host);
      return TargetSpec._(
          kind: TargetKind.singlePort, input: input, host: host, port: port);
    }

    _checkHost(input);
    return TargetSpec._(kind: TargetKind.singleHost, input: input, host: input);
  }

  static void _checkSize(int n) {
    if (n > maxNetworkSize) {
      throw FormatException(
          'Çok büyük ağ ($n adres). En fazla $maxNetworkSize adres (/16) taranabilir.');
    }
  }

  static int _parsePort(String s) {
    final p = int.tryParse(s);
    if (p == null || p < 1 || p > 65535) {
      throw const FormatException('Port 1-65535 arasında olmalı');
    }
    return p;
  }

  static void _checkHost(String host) {
    if (RegExp(r'^[\d.]+$').hasMatch(host)) {
      if (Ipv4.tryParse(host) == null) {
        throw const FormatException('Geçersiz IPv4 adresi');
      }
      return;
    }
    final label = r'[A-Za-z0-9_](?:[A-Za-z0-9_-]{0,61}[A-Za-z0-9_])?';
    if (host.length > 253 ||
        !RegExp('^$label(?:\\.$label)*\\.?\$').hasMatch(host)) {
      throw const FormatException('Geçersiz IP veya DNS adı');
    }
  }

  static bool _looksLikeIpv6(String s) =>
      RegExp(r'^[0-9a-fA-F:.]+$').hasMatch(s) && s.contains(':');
}

bool isIpLiteral(String host) =>
    Ipv4.tryParse(host) != null ||
    (host.contains(':') && RegExp(r'^[0-9a-fA-F:.]+$').hasMatch(host));
