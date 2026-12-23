import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'radar.dart';

/// DNS sorgusu sonucu: herkes aynıysa tek grup, farklılık varsa her cevap
/// ayrı grup. Gruba basınca hangi sunucuların o cevabı verdiği açılır.
class DnsResultView extends StatelessWidget {
  const DnsResultView({
    super.key,
    required this.name,
    required this.type,
    required this.answers,
    required this.total,
    required this.running,
    required this.reverse,
    this.onTypeChanged,
  });

  final String name;
  final DnsType type;
  final List<DnsAnswer> answers;
  final int total;
  final bool running;
  final bool reverse;
  final ValueChanged<DnsType>? onTypeChanged;

  static const selectableTypes = [
    DnsType.a,
    DnsType.aaaa,
    DnsType.cname,
    DnsType.mx,
    DnsType.txt,
    DnsType.ns,
    DnsType.soa,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = summarizeDns(answers);
    final palette = radarGroupColors(RadarColors.of(context));
    final answered = answers.where((a) => a.answered).length;

    final (IconData icon, Color color, String title) = switch (summary) {
      _ when answers.isEmpty => (
        Icons.hourglass_top_rounded,
        scheme.primary,
        'Sorgulanıyor…',
      ),
      DnsSummary(groups: []) when running => (
        Icons.hourglass_top_rounded,
        scheme.primary,
        'Sorgulanıyor…',
      ),
      DnsSummary(groups: []) => (
        Icons.cloud_off_rounded,
        scheme.error,
        'Hiçbir sunucuya ulaşılamadı',
      ),
      DnsSummary(consistent: true)
          when summary.groups.single.status == DnsStatus.ok =>
        (
          Icons.check_circle_rounded,
          stateColor(PortState.open),
          'Tüm sunucular aynı ($answered/$answered)',
        ),
      DnsSummary(consistent: true) => (
        Icons.cancel_rounded,
        scheme.error,
        'Hiçbir sunucuda bulunamadı',
      ),
      _ => (
        Icons.warning_amber_rounded,
        riskColor(RiskLevel.medium, scheme),
        'Sunucular farklı cevap veriyor',
      ),
    };

    final notes = <String>[
      if (!running && summary.groups.isEmpty && answers.isNotEmpty)
        'Ağın dışarıya DNS sorgusunu engelliyor olabilir.',
      if (!summary.consistent &&
          (type == DnsType.a || type == DnsType.aaaa) &&
          !reverse)
        'Büyük siteler (CDN) konuma göre farklı IP verebilir; bu normal '
            'olabilir. Yalnızca cihazının DNS\'i farklıysa isim büyük '
            'ihtimalle şirket içi / VPN DNS\'inde tanımlı.',
    ];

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
                    const Icon(Icons.dns_rounded, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        style: theme.textTheme.titleMedium
                            ?.merge(monoStyle)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (reverse)
                      Text('PTR (ters)', style: theme.textTheme.labelLarge)
                    else
                      DropdownButton<DnsType>(
                        value: type,
                        underline: const SizedBox(),
                        borderRadius: BorderRadius.circular(12),
                        items: [
                          for (final t in selectableTypes)
                            DropdownMenuItem(value: t, child: Text(t.label)),
                        ],
                        onChanged: onTypeChanged == null
                            ? null
                            : (t) => onTypeChanged!(t!),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: total == 0 ? null : answers.length / total,
                    minHeight: 4,
                    backgroundColor: theme.colorScheme.outlineVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(icon, color: color, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(title, style: theme.textTheme.titleSmall),
                    ),
                    Text(
                      '${answers.length}/$total',
                      style: theme.textTheme.bodySmall?.merge(monoStyle),
                    ),
                  ],
                ),
                for (final n in notes) ...[
                  const SizedBox(height: 6),
                  Text(n, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
        ),
        for (final (i, g) in summary.groups.indexed)
          _GroupCard(
            key: ValueKey('${type.name}-${g.status.name}-${g.values.join()}'),
            group: g,
            highlight: !summary.consistent,
            radarColor: palette[i % palette.length],
          ),
        if (summary.failed.isNotEmpty)
          _FailedCard(
            key: ValueKey('failed-${type.name}'),
            answers: summary.failed,
          ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    super.key,
    required this.group,
    required this.highlight,
    required this.radarColor,
  });

  final DnsGroup group;
  final bool highlight;

  /// Radarda bu cevabı veren sunucuların rengi.
  final Color radarColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ok = group.status == DnsStatus.ok;
    final color = ok
        ? stateColor(PortState.open)
        : group.status == DnsStatus.notFound
        ? scheme.error
        : riskColor(RiskLevel.medium, scheme);
    final n = group.answers.length;
    final names = group.answers.map((a) => a.server.name).toList();
    final who = highlight && n <= 3 ? ': ${names.join(', ')}' : '';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: radarColor.withValues(alpha: 0.22),
              border: Border.all(color: radarColor, width: 2),
            ),
            child: Icon(
              ok ? Icons.check_rounded : Icons.close_rounded,
              color: ok ? radarColor : color,
              size: 16,
            ),
          ),
          title: ok
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final v in group.values)
                      Text(
                        v,
                        style: theme.textTheme.titleSmall
                            ?.merge(monoStyle)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                  ],
                )
              : Text(
                  group.status == DnsStatus.notFound
                      ? 'bulunamadı'
                      : 'sunucu hatası',
                  style: theme.textTheme.titleSmall?.copyWith(color: color),
                ),
          subtitle: Text(
            '$n sunucu$who',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: group.includesSystem ? FontWeight.w700 : null,
            ),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [for (final a in group.answers) _ServerRow(answer: a)],
        ),
      ),
    );
  }
}

class _FailedCard extends StatelessWidget {
  const _FailedCard({super.key, required this.answers});

  final List<DnsAnswer> answers;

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
          leading: Icon(
            Icons.cloud_off_rounded,
            color: theme.colorScheme.outline,
          ),
          title: Text(
            'Cevap alınamadı',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          subtitle: Text(
            '${answers.length} sunucu · karşılaştırmaya katılmadı',
            style: theme.textTheme.bodySmall,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [for (final a in answers) _ServerRow(answer: a)],
        ),
      ),
    );
  }
}

class _ServerRow extends StatelessWidget {
  const _ServerRow({required this.answer});

  final DnsAnswer answer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final a = answer;
    final meta = [
      if (a.elapsed != null) '${a.elapsed!.inMilliseconds} ms',
      if (a.ttl != null) 'TTL ${a.ttl}',
      ?a.via,
    ].join(' · ');
    final chain = a.cnameChain;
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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: a.server.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: a.server.isSystem
                              ? FontWeight.w800
                              : null,
                        ),
                      ),
                      TextSpan(text: '  ${a.server.country}', style: muted),
                    ],
                  ),
                ),
                if (a.server.address != null)
                  Text(
                    a.server.address!,
                    style: muted?.merge(monoStyle).copyWith(fontSize: 11),
                  ),
                if (chain.isNotEmpty)
                  Text('CNAME → ${chain.join(' → ')}', style: muted),
                if (a.detail != null) Text(a.detail!, style: muted),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(meta, style: muted),
        ],
      ),
    );
  }
}
