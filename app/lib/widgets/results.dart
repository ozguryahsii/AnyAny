import 'dart:convert';

import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Risk seviyesi rozeti; tıklanınca açıklamayı gösterir.
class RiskChip extends StatelessWidget {
  const RiskChip({super.key, required this.rule, this.compact = false});

  final RiskRule rule;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = riskColor(rule.level, Theme.of(context).colorScheme);
    return Tooltip(
      message: rule.description,
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            icon: Icon(Icons.warning_amber_rounded, color: color, size: 36),
            title: Text('${rule.title} · ${rule.level.label} risk'),
            content: SizedBox(width: 420, child: Text(rule.description)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tamam'),
              ),
            ],
          ),
        ),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.warning_amber_rounded, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                compact
                    ? rule.level.label
                    : '${rule.level.label} · ${rule.title}',
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tek port kontrolünün büyük sonuç kartı.
class SinglePortCard extends StatelessWidget {
  const SinglePortCard({super.key, required this.host, required this.result});

  final HostResult host;
  final PortResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = stateColor(result.state);
    final icon = switch (result.state) {
      PortState.open => Icons.lock_open_rounded,
      PortState.closed => Icons.block_rounded,
      PortState.filtered => Icons.hourglass_empty_rounded,
    };
    final explain = switch (result.state) {
      PortState.open => 'Bağlantı kuruldu; bu portta bir servis dinliyor.',
      PortState.closed => 'Host yanıt verdi ama bu portta dinleyen bir servis yok (bağlantı reddedildi).',
      PortState.filtered => 'Zaman aşımı: güvenlik duvarı paketleri düşürüyor olabilir ya da host kapalı/erişilemez.',
    };
    final name = host.hostname != null && host.hostname != host.address
        ? '${host.hostname}  (${host.address})'
        : host.address;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 38),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        result.state.label.toUpperCase(),
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        '$name : ${result.port}',
                        style: theme.textTheme.titleMedium?.merge(monoStyle),
                      ),
                    ],
                  ),
                ),
                if (result.latency != null)
                  Text(
                    '${result.latency!.inMilliseconds} ms',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(explain, style: theme.textTheme.bodyMedium),
            if (result.service != null || result.risk != null) ...[
              const Divider(height: 32),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (result.service?.name != null)
                    Chip(
                      avatar: const Icon(Icons.dns_rounded, size: 16),
                      label: Text(result.service!.name!),
                      visualDensity: VisualDensity.compact,
                    ),
                  if (result.risk != null) RiskChip(rule: result.risk!),
                ],
              ),
              _ServiceDetails(result: result),
            ],
          ],
        ),
      ),
    );
  }
}

class _ServiceDetails extends StatelessWidget {
  const _ServiceDetails({required this.result});
  final PortResult result;

  @override
  Widget build(BuildContext context) {
    final s = result.service;
    final style = Theme.of(context).textTheme.bodySmall
        ?.merge(monoStyle)
        .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final lines = <Widget>[];
    if (s?.banner != null) lines.add(SelectableText(s!.banner!, style: style));
    final tls = s?.tls;
    if (tls != null) {
      final warn = tls.expired || tls.selfSigned || tls.daysLeft < 15;
      lines.add(
        Row(
          children: [
            Icon(
              warn ? Icons.gpp_maybe_rounded : Icons.verified_user_rounded,
              size: 14,
              color: warn ? const Color(0xFFF59E0B) : const Color(0xFF16A34A),
            ),
            const SizedBox(width: 4),
            Flexible(child: SelectableText(tls.summary(), style: style)),
          ],
        ),
      );
    }
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines)
            Padding(padding: const EdgeInsets.only(top: 2), child: l),
        ],
      ),
    );
  }
}

/// Bir host'un açık portlarını gösteren genişletilebilir kart.
class HostCard extends StatelessWidget {
  const HostCard({
    super.key,
    required this.host,
    this.initiallyExpanded = false,
    this.scanning = false,
  });

  final HostResult host;
  final bool initiallyExpanded;
  final bool scanning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final open = host.openPorts;
    final maxRisk = host.maxRisk;
    final accent = maxRisk == RiskLevel.none
        ? (open.isEmpty
              ? theme.colorScheme.outlineVariant
              : stateColor(PortState.open))
        : riskColor(maxRisk, theme.colorScheme);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: accent),
            Expanded(
              child: Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: PageStorageKey(host.address),
                  initiallyExpanded: initiallyExpanded,
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                  title: Row(
                    children: [
                      SelectableText(
                        host.address,
                        style: theme.textTheme.titleMedium
                            ?.merge(monoStyle)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 12),
                      if (host.hostname != null &&
                          host.hostname != host.address)
                        Flexible(
                          child: Text(
                            host.hostname!,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Text(
                          open.isEmpty
                              ? (scanning ? 'taranıyor…' : 'açık port yok')
                              : '${open.length} açık port',
                          style: theme.textTheme.bodySmall,
                        ),
                        for (final p in open.take(12))
                          Text(
                            '${p.port}',
                            style: theme.textTheme.bodySmall
                                ?.merge(monoStyle)
                                .copyWith(
                                  color: p.risk != null
                                      ? riskColor(
                                          p.riskLevel,
                                          theme.colorScheme,
                                        )
                                      : theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        if (open.length > 12)
                          Text(
                            '+${open.length - 12}',
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  trailing: maxRisk == RiskLevel.none
                      ? null
                      : RiskChip(
                          rule: open
                              .firstWhere((p) => p.riskLevel == maxRisk)
                              .risk!,
                          compact: true,
                        ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    if (open.isEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'Host canlı ama seçilen portlarda açık servis bulunamadı.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ),
                    for (final p in open) PortRow(result: p),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PortRow extends StatelessWidget {
  const PortRow({super.key, required this.result});
  final PortResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 70,
            child: Text(
              '${result.port}',
              style: theme.textTheme.titleSmall
                  ?.merge(monoStyle)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      result.service?.name ?? 'bilinmiyor',
                      style: theme.textTheme.titleSmall,
                    ),
                    if (result.risk != null) RiskChip(rule: result.risk!),
                  ],
                ),
                _ServiceDetails(result: result),
              ],
            ),
          ),
          if (result.latency != null)
            Text(
              '${result.latency!.inMilliseconds} ms',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
        ],
      ),
    );
  }
}

/// Sonuçları panoya JSON olarak kopyalar.
Future<void> copyReportJson(BuildContext context, ScanReport report) async {
  const encoder = JsonEncoder.withIndent('  ');
  await Clipboard.setData(
    ClipboardData(text: encoder.convert(report.toJson())),
  );
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sonuç JSON olarak panoya kopyalandı')),
    );
  }
}
