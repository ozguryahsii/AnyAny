/// "VulneMobil ile incele" bağlantısı (VulneMobil docs/ANYANY.md, sürüm 1).
///
/// Bağlantıya yalnız ürün bilgisi konur: ürün, sürüm, dağıtım ve kaynak.
/// Taranan adres, IP, host adı, port ve banner asla konmaz.
library;

import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

final _urunOk = RegExp(r'^[A-Za-z0-9 ._\-+/]{1,64}$');
final _surumOk = RegExp(r'^[A-Za-z0-9._\-+:~]{1,32}$');
final _dagitimOk = RegExp(r'^[A-Za-z0-9\-]{1,24}$');

/// [tech] için VulneMobil bağlantısı. Ürün adı kurallara uymuyorsa null.
Uri? vulneMobilUri(Tech tech) {
  final urun = tech.product;
  if (!_urunOk.hasMatch(urun) || urun.contains('..')) return null;
  final surum = tech.version;
  final dagitim = tech.distro;
  return Uri(
    scheme: 'vulnemobil',
    host: 'incele',
    queryParameters: {
      'v': '1',
      'urun': urun,
      if (surum != null && _surumOk.hasMatch(surum)) 'surum': surum,
      if (dagitim != null && _dagitimOk.hasMatch(dagitim)) 'dagitim': dagitim,
      'kaynak': 'anyany',
    },
  );
}

/// VulneMobil'in bu cihazda yüklü olup olmadığını izler. Uygulama öne
/// geldiğinde yeniden bakar: kullanıcı VulneMobil'i sonradan kurabilir.
class VulneMobil {
  VulneMobil._();
  static final instance = VulneMobil._();

  final installed = ValueNotifier<bool>(false);

  /// Bağlantıyı açan fonksiyon; testlerde değiştirilir.
  @visibleForTesting
  Future<bool> Function(Uri uri) launcher = (uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
  AppLifecycleListener? _listener;

  void start() {
    _listener ??= AppLifecycleListener(onResume: refresh);
    refresh();
  }

  Future<void> refresh() async {
    try {
      installed.value = await canLaunchUrl(Uri.parse('vulnemobil://incele'));
    } catch (_) {
      installed.value = false;
    }
  }

  Future<void> open(BuildContext context, Tech tech) async {
    final uri = vulneMobilUri(tech);
    var ok = false;
    if (uri != null) {
      try {
        ok = await launcher(uri);
      } catch (_) {
        ok = false;
      }
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('VulneMobil açılamadı')));
      refresh();
    }
  }
}
