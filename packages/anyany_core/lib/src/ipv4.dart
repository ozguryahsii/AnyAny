/// Küçük, bağımlılıksız IPv4 yardımcı sınıfı.
class Ipv4 implements Comparable<Ipv4> {
  const Ipv4(this.value);

  /// 32 bit işaretsiz değer.
  final int value;

  static Ipv4? tryParse(String s) {
    final parts = s.split('.');
    if (parts.length != 4) return null;
    var v = 0;
    for (final p in parts) {
      if (p.isEmpty || p.length > 3 || !RegExp(r'^\d+$').hasMatch(p)) {
        return null;
      }
      final n = int.parse(p);
      if (n > 255) return null;
      v = (v << 8) | n;
    }
    return Ipv4(v);
  }

  /// CIDR içindeki kullanılabilir host adresleri.
  /// /31 ve /32 için tüm adresler, diğerlerinde ağ ve broadcast hariç.
  static List<Ipv4> cidrHosts(Ipv4 base, int prefix) {
    final size = 1 << (32 - prefix);
    final mask = prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    final network = base.value & mask;
    if (prefix >= 31) {
      return [for (var i = 0; i < size; i++) Ipv4(network + i)];
    }
    return [for (var i = 1; i < size - 1; i++) Ipv4(network + i)];
  }

  bool get isPrivate {
    final a = value >> 24, b = (value >> 16) & 0xFF;
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 100 && b >= 64 && b <= 127); // CGNAT
  }

  bool get isLoopback => value >> 24 == 127;
  bool get isLinkLocal => (value >> 16) == 0xA9FE; // 169.254/16

  @override
  int compareTo(Ipv4 other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) => other is Ipv4 && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() =>
      '${value >> 24 & 0xFF}.${value >> 16 & 0xFF}.${value >> 8 & 0xFF}.${value & 0xFF}';
}

/// IP metnini sıralama için karşılaştırır (IPv4 sayısal, diğerleri metin).
int compareAddresses(String a, String b) {
  final x = Ipv4.tryParse(a), y = Ipv4.tryParse(b);
  if (x != null && y != null) return x.compareTo(y);
  if (x != null) return -1;
  if (y != null) return 1;
  return a.compareTo(b);
}
