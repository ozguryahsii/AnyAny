import 'package:material_ui/material_ui.dart';

import '../settings.dart';
import 'dialogs.dart';

/// Maskot + "AnyAny" başlığı. Bölüm adı alttaki gezinme çubuğunda yazdığı
/// için burada tekrarlanmaz.
Widget brandTitle() => Row(
  children: [
    Image.asset('assets/mascot.png', width: 34, height: 34),
    const SizedBox(width: 10),
    const Text('AnyAny', style: TextStyle(fontWeight: FontWeight.w800)),
  ],
);

/// Tüm ana ekranlarda ortak sağ üst düğmeler: tema, tarama ayarları, hakkında.
List<Widget> commonActions(BuildContext context, AppSettings settings) => [
  ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return IconButton(
        tooltip: dark ? 'Açık tema' : 'Koyu tema',
        icon: Icon(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
        onPressed: () =>
            settings.themeMode = dark ? ThemeMode.light : ThemeMode.dark,
      );
    },
  ),
  IconButton(
    tooltip: 'Tarama ayarları',
    icon: const Icon(Icons.tune_rounded),
    onPressed: () => SettingsSheet.show(context, settings),
  ),
  IconButton(
    tooltip: 'Hakkında',
    icon: const Icon(Icons.info_outline_rounded),
    onPressed: () => showAbout(context),
  ),
  const SizedBox(width: 8),
];

/// İçeriği geniş ekranlarda ortalayıp en fazla [maxWidth] genişlikte tutar.
class Centered extends StatelessWidget {
  const Centered({super.key, required this.child, this.maxWidth = 1000});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}
