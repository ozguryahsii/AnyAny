import 'dart:io';

import 'ipv4.dart';

/// Cihazın bağlı olduğu yerel ağ.
class LocalNetwork {
  const LocalNetwork({
    required this.interfaceName,
    required this.address,
    this.prefix = 24,
  });

  final String interfaceName;
  final Ipv4 address;

  /// dart:io ağ maskesini vermediği için /24 varsayılır; kullanıcı
  /// hedef kutusunda CIDR'ı değiştirebilir.
  final int prefix;

  String get cidr {
    final mask = (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    return '${Ipv4(address.value & mask)}/$prefix';
  }

  @override
  String toString() => '$cidr ($interfaceName, bu cihaz: $address)';
}

const _virtualHints = [
  'docker', 'veth', 'br-', 'vbox', 'vmnet', 'utun', 'tun', 'tap', 'virbr', //
  'vethernet', 'awdl', 'llw', 'bridge', 'zt', 'tailscale', 'wg', 'hyper-v',
  'virtual', 'vpn', 'loopback',
];

const _cellularHints = ['pdp_ip', 'rmnet', 'ccmni', 'wwan', 'ipsec'];

/// Özel (private) IPv4 adresi olan arayüzleri, gerçek ağ kartları önde
/// olacak şekilde döner.
Future<List<LocalNetwork>> detectLocalNetworks() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLoopback: false,
  );
  final result = <LocalNetwork>[];
  for (final iface in interfaces) {
    // Mobil (hücresel) veri arayüzleri operatör ağıdır, yerel ağ değil.
    final lower = iface.name.toLowerCase();
    if (_cellularHints.any(lower.startsWith)) continue;
    for (final addr in iface.addresses) {
      final ip = Ipv4.tryParse(addr.address);
      if (ip == null || ip.isLoopback || ip.isLinkLocal) continue;
      result.add(LocalNetwork(interfaceName: iface.name, address: ip));
    }
  }
  int score(LocalNetwork n) {
    final name = n.interfaceName.toLowerCase();
    var s = 0;
    if (_virtualHints.any(name.contains)) s += 10;
    if (!n.address.isPrivate) s += 5;
    if (name.startsWith('en') ||
        name.startsWith('eth') ||
        name.startsWith('wl') ||
        name.contains('wi-fi') ||
        name.contains('ethernet')) {
      s -= 1;
    }
    return s;
  }

  result.sort((a, b) => score(a).compareTo(score(b)));
  return result;
}
