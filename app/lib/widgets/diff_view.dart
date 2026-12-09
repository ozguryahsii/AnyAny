import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../theme.dart';

/// İki taramanın farkını bölümler hâlinde gösterir.
///
/// [firstScan] true ise karşılaştırılacak önceki tarama yoktur; yalnızca
/// beklenmeyen / eksik beklenen portlar gösterilir.
class DiffView extends StatelessWidget {
  const DiffView({
    super.key,
    required this.diff,
    this.firstScan = false,
    this.showDates = true,
  });

  final ScanDiff diff;
  final bool firstScan;
  final bool showDates;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sections = <Widget>[];

    void section(IconData icon, Color color, String title, List<Widget> lines) {
      if (lines.isEmpty) return;
      sections.add(
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$title (${lines.length})',
                      style: theme.textTheme.titleSmall?.copyWith(color: color),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ...lines,
            ],
          ),
        ),
      );
    }

    if (!firstScan) {
      section(
        Icons.add_circle_rounded,
        riskColor(RiskLevel.high, scheme),
        'Yeni açılan portlar',
        [for (final c in diff.newlyOpened) _ChangeLine(c)],
      );
      section(
        Icons.remove_circle_outline_rounded,
        scheme.onSurfaceVariant,
        'Kapanan portlar',
        [for (final c in diff.closed) _ChangeLine(c)],
      );
      section(
        Icons.devices_other_rounded,
        scheme.primary,
        'Yeni görülen cihazlar',
        [for (final h in diff.hostsAppeared) _HostLine(h)],
      );
      section(
        Icons.portable_wifi_off_rounded,
        scheme.onSurfaceVariant,
        'Yanıt vermeyen cihazlar',
        [for (final h in diff.hostsDisappeared) _HostLine(h)],
      );
    }
    section(
      Icons.report_rounded,
      riskColor(RiskLevel.medium, scheme),
      'Beklenmeyen açık portlar',
      [for (final c in diff.unexpected) _ChangeLine(c)],
    );
    section(
      Icons.help_outline_rounded,
      riskColor(RiskLevel.low, scheme),
      'Beklenen ama kapalı',
      [
        for (final (address, port) in diff.missingExpected)
          _Line(
            address: address,
            port: port,
            service: serviceNameForPort(port),
          ),
      ],
    );

    final String summary;
    final IconData summaryIcon;
    final Color summaryColor;
    if (firstScan) {
      summary = 'İlk tarama. Değişiklikleri görmek için bir tarama daha yap.';
      summaryIcon = Icons.flag_rounded;
      summaryColor = scheme.primary;
    } else if (diff.hasChanges) {
      summary = '${diff.changeCount} değişiklik';
      summaryIcon = Icons.change_circle_rounded;
      summaryColor = riskColor(RiskLevel.medium, scheme);
    } else {
      summary = 'Değişiklik yok';
      summaryIcon = Icons.check_circle_rounded;
      summaryColor = stateColor(PortState.open);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(summaryIcon, color: summaryColor, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(summary, style: theme.textTheme.titleSmall)),
          ],
        ),
        if (showDates && !firstScan) ...[
          const SizedBox(height: 4),
          Text(
            '${formatDateTime(diff.older.startedAt)}  →  '
            '${formatDateTime(diff.newer.startedAt)}',
            style: theme.textTheme.bodySmall?.merge(monoStyle),
          ),
        ],
        ...sections,
      ],
    );
  }
}

class _ChangeLine extends StatelessWidget {
  const _ChangeLine(this.change);
  final PortChange change;

  @override
  Widget build(BuildContext context) {
    final p = change.port;
    return _Line(
      address: change.address,
      hostname: change.hostname,
      port: p.port,
      service: p.service?.name ?? serviceNameForPort(p.port),
      risk: p.risk,
    );
  }
}

class _HostLine extends StatelessWidget {
  const _HostLine(this.host);
  final HostResult host;

  @override
  Widget build(BuildContext context) {
    final open = host.openPorts.map((p) => p.port).join(', ');
    return _Line(
      address: host.address,
      hostname: host.hostname,
      extra: open.isEmpty ? 'açık port yok' : 'açık: $open',
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.address,
    this.hostname,
    this.port,
    this.service,
    this.risk,
    this.extra,
  });

  final String address;
  final String? hostname;
  final int? port;
  final String? service;
  final RiskRule? risk;
  final String? extra;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(left: 26, top: 2, bottom: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: port == null ? address : '$address : $port',
              style: theme.textTheme.bodyMedium
                  ?.merge(monoStyle)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
            if (service != null) TextSpan(text: '  $service', style: muted),
            if (hostname != null && hostname != address)
              TextSpan(text: '  ($hostname)', style: muted),
            if (extra != null) TextSpan(text: '  $extra', style: muted),
            if (risk != null)
              TextSpan(
                text: '  ${risk!.level.label}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: riskColor(risk!.level, theme.colorScheme),
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
