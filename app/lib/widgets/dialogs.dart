import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../settings.dart';

/// İlk açılışta gösterilen yetki uyarısı. Kabul edilmeden kapanmaz.
Future<void> showDisclaimer(BuildContext context, AppSettings settings) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        icon: const Icon(Icons.gpp_maybe_rounded, size: 40),
        title: const Text('Sadece yetkili olduğun sistemleri tara'),
        content: const SizedBox(
          width: 460,
          child: Text(
            'AnyAny, kendi ağındaki açık portları ve beklenmeyen servisleri '
            'bulman için bir güvenlik aracıdır.\n\n'
            'Sahibi olmadığın veya yazılı izin almadığın sistemleri taramak '
            'birçok ülkede (Türkiye dahil, TCK 243-244) suç sayılabilir ve '
            'kurum politikalarını ihlal edebilir.\n\n'
            'Devam ederek yalnızca yetkili olduğun ağları ve sistemleri '
            'tarayacağını kabul edersin.',
          ),
        ),
        actions: [
          // iOS/Android'de uygulamanın kendini kapatması mağaza kurallarına aykırı.
          if (!Platform.isIOS && !Platform.isAndroid)
            TextButton(onPressed: () => exit(0), child: const Text('Çık')),
          FilledButton(
            onPressed: () {
              settings.disclaimerAccepted = true;
              Navigator.of(context).pop();
            },
            child: const Text('Anladım, kabul ediyorum'),
          ),
        ],
      ),
    ),
  );
}

/// Herkese açık (public) bir ağ aralığı taranmadan önce onay ister.
Future<bool> confirmPublicRange(BuildContext context, int count) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.public_rounded),
      title: const Text('İnternetteki bir aralığı tarıyorsun'),
      content: Text(
        'Hedef $count adres içeriyor ve bunların bir kısmı özel (yerel) ağ '
        'adresi değil. Bu adreslerin sahibi olduğundan veya tarama izni '
        'aldığından emin misin?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Evet, yetkiliyim'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class SettingsSheet extends StatelessWidget {
  const SettingsSheet({super.key, required this.settings});

  final AppSettings settings;

  static Future<void> show(BuildContext context, AppSettings settings) =>
      showModalBottomSheet(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (_) => SettingsSheet(settings: settings),
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tarama ayarları', style: text.titleLarge),
              const SizedBox(height: 16),
              Text(
                'Eşzamanlı bağlantı: ${settings.concurrency}',
                style: text.titleSmall,
              ),
              Slider(
                value: settings.concurrency.toDouble(),
                min: 8,
                max: 512,
                divisions: 63,
                label: '${settings.concurrency}',
                onChanged: (v) => settings.concurrency = v.round(),
              ),
              Text(
                'Yüksek değer daha hızlıdır ama ağı ve cihazı zorlar. '
                'macOS\'ta 200 üstü "çok fazla açık dosya" hatasına yol açabilir.',
                style: text.bodySmall,
              ),
              const SizedBox(height: 16),
              Text(
                'Zaman aşımı: ${settings.timeoutMs} ms',
                style: text.titleSmall,
              ),
              Slider(
                value: settings.timeoutMs.toDouble(),
                min: 200,
                max: 5000,
                divisions: 48,
                label: '${settings.timeoutMs} ms',
                onChanged: (v) => settings.timeoutMs = v.round(),
              ),
              Text(
                'Yerel ağda 500-1000 ms yeterli. İnternetteki hedefler için '
                '1500-3000 ms önerilir.',
                style: text.bodySmall,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Servis tespiti (banner)'),
                subtitle: const Text(
                  'Açık portlara bağlanıp servisi tanımaya çalışır',
                ),
                value: settings.grabBanners,
                onChanged: (v) => settings.grabBanners = v,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Host adlarını çözümle (ters DNS)'),
                value: settings.resolveHostnames,
                onChanged: (v) => settings.resolveHostnames = v,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text('Tema', style: text.titleSmall),
                  const Spacer(),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto),
                        label: Text('Sistem'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode),
                        label: Text('Açık'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode),
                        label: Text('Koyu'),
                      ),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (s) => settings.themeMode = s.first,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: settings.resetScanDefaults,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Varsayılanlara dön'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void showAbout(BuildContext context) {
  showAboutDialog(
    context: context,
    applicationName: 'AnyAny',
    applicationVersion: '0.1.0',
    applicationIcon: Image.asset('assets/mascot.png', width: 56, height: 56),
    applicationLegalese:
        'MIT Lisansı · Açık kaynak\n'
        'Yalnızca yetkili olduğun sistemleri tara.',
    children: const [
      SizedBox(height: 12),
      Text(
        'TCP connect taraması yapar: bağlantı kurulursa port açık, '
        'reddedilirse kapalı, yanıt gelmezse "yanıt yok" (filtreli) sayılır. '
        'Host keşfi ICMP yerine TCP ile yapılır; tüm portları güvenlik '
        'duvarıyla kapalı cihazlar listede görünmeyebilir.',
      ),
    ],
  );
}
