import 'package:anyany_core/anyany_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// "Boş IP bul" sonucu: boş görünen adresler (aralıklar hâlinde), dolu
/// olanlar ve ARP'ta görünenler.
class FreeIpView extends StatelessWidget {
  const FreeIpView({super.key, required this.result, required this.network});

  final FreeIpResult result;
  final String network;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(
      ClipboardData(text: result.free.map((a) => '$a').join('\n')),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${result.free.length} boş IP kopyalandı')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = result;
    final ranges = r.freeRanges;
    final mono = theme.textTheme.bodyMedium?.merge(monoStyle);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.grid_view_rounded,
                      color: stateColor(PortState.open),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${r.free.length} boş IP',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (r.free.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => _copy(context),
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('Kopyala'),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    '$network, ${r.checked} adres',
                    '${r.responding.length} yanıt verdi',
                    if (r.silent.isNotEmpty) '${r.silent.length} sessiz cihaz',
                  ].join(', '),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        r.arpChecked
                            ? 'Yanıt vermeyen ama ağda görünen (ARP, mDNS, '
                                  'NetBIOS) cihazlar boş sayılmadı. Kapalı olan '
                                  'cihazlar yine de boş görünebilir; IP '
                                  'vermeden önce modem/DHCP listesine de bak.'
                            : 'Ağın ARP tablosu okunamadı (iPhone ve '
                                  'Android buna izin vermiyor); mDNS / NetBIOS '
                                  'cevabı verenler yine de boş sayılmadı. '
                                  'Kapalı ya da bağlantıları '
                                  'sessizce düşüren cihazlar boş görünebilir; '
                                  'IP vermeden önce modem/DHCP listesine de bak.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (r.checked <= AddressMap.maxCells) ...[
          const SizedBox(height: 8),
          AddressMap(result: r),
        ],
        if (ranges.isNotEmpty) const SizedBox(height: 8),
        if (ranges.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  for (final range in ranges)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$range',
                              style: mono?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            range.count == 1 ? '' : '${range.count} adres',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (r.responding.isNotEmpty)
          _AddressList(
            title: 'Dolu: yanıt veren ${r.responding.length} adres',
            icon: Icons.devices_rounded,
            addresses: r.responding,
            names: r.names,
          ),
        if (r.silent.isNotEmpty)
          _AddressList(
            title:
                'Dolu: sessiz ${r.silent.length} cihaz (ARP / mDNS / NetBIOS)',
            icon: Icons.visibility_off_rounded,
            addresses: r.silent,
            names: r.names,
          ),
      ],
    );
  }
}

class _AddressList extends StatelessWidget {
  const _AddressList({
    required this.title,
    required this.icon,
    required this.addresses,
    required this.names,
  });

  final String title;
  final IconData icon;
  final List<Ipv4> addresses;
  final Map<String, DeviceName> names;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Icon(icon, color: theme.colorScheme.onSurfaceVariant),
          title: Text(title, style: theme.textTheme.titleSmall),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final a in addresses)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 118,
                      child: Text(
                        '$a',
                        style: theme.textTheme.bodySmall
                            ?.merge(monoStyle)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(
                      child: names['$a'] == null
                          ? Text(
                              '—',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.outline,
                              ),
                            )
                          : Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: names['$a']!.name,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  TextSpan(
                                    text: '  ${names['$a']!.source.label}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.outline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Ağdaki her adres için bir kare: dolu, sessiz ama dolu, boş.
/// Sonuç geldiğinde kareler adres sırasıyla bir kez dolar.
class AddressMap extends StatelessWidget {
  const AddressMap({super.key, required this.result});

  final FreeIpResult result;

  static const maxCells = 1024;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rc = RadarColors.of(context);
    final r = result;
    final used = {for (final a in r.responding) a.value};
    final silent = {for (final a in r.silent) a.value};
    final all = [...r.responding, ...r.silent, ...r.free]
      ..sort((a, b) => a.value.compareTo(b.value));
    final reduce = MediaQuery.of(context).disableAnimations;
    final perRow = all.length <= 64 ? 8 : 16;

    Widget legend(Color fill, Color border, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: border, width: 1.5),
          ),
        ),
        const SizedBox(width: 6),
        Text(text, style: theme.textTheme.bodySmall),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: reduce ? 1 : 0, end: 1),
              duration: Duration(milliseconds: reduce ? 0 : 900),
              curve: Curves.easeOut,
              builder: (context, t, _) {
                // Satırlar adres sınırına hizalı: .0, .16, .32 …
                final lead = all.isEmpty ? 0 : all.first.value % perRow;
                final cells = <Widget>[
                  for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                  for (final (i, a) in all.indexed)
                    _cell(
                      context,
                      a,
                      used.contains(a.value)
                          ? 2
                          : silent.contains(a.value)
                          ? 1
                          : 0,
                      // Kare sırası geldiyse görünür.
                      ((t * (all.length + 12) - i) / 12).clamp(0.0, 1.0),
                      scheme,
                      rc,
                    ),
                ];
                final rows = (cells.length / perRow).ceil();
                final labelStyle = theme.textTheme.labelSmall?.merge(
                  monoStyle.copyWith(color: scheme.onSurfaceVariant),
                );
                return Column(
                  children: [
                    for (var row = 0; row < rows; row++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 34,
                              child: Text(
                                '.${(all.first.value - lead + row * perRow) & 0xFF}',
                                style: labelStyle,
                              ),
                            ),
                            for (var col = 0; col < perRow; col++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 3),
                                  child: AspectRatio(
                                    aspectRatio: 1,
                                    child: row * perRow + col < cells.length
                                        ? cells[row * perRow + col]
                                        : const SizedBox.shrink(),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                legend(rc.blip, rc.blip, 'Yanıt verdi'),
                legend(
                  rc.sweep.withValues(alpha: 0.35),
                  rc.sweep,
                  'Sessiz ama ağda',
                ),
                legend(Colors.transparent, scheme.outlineVariant, 'Boş'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    Ipv4 a,
    int kind,
    double shown,
    ColorScheme scheme,
    RadarColors rc,
  ) {
    final name = result.names['$a']?.name;
    final (fill, border) = switch (kind) {
      2 => (rc.blip, rc.blip),
      1 => (rc.sweep.withValues(alpha: 0.35), rc.sweep),
      _ => (Colors.transparent, scheme.outlineVariant),
    };
    return Tooltip(
      message: [
        '$a',
        ?name,
        switch (kind) {
          2 => 'yanıt verdi',
          1 => 'sessiz ama ağda',
          _ => 'boş görünüyor',
        },
      ].join('\n'),
      child: Transform.scale(
        scale: 0.4 + 0.6 * shown,
        child: Opacity(
          opacity: shown,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: border, width: 1.5),
            ),
          ),
        ),
      ),
    );
  }
}
