import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

import '../settings.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/app_bar.dart';
import '../widgets/diff_view.dart';
import '../widgets/results.dart';
import '../widgets/saved_dialogs.dart';
import 'saved_screen.dart';

/// Bir kayıtlı taramanın ayrıntısı: tara, son karşılaştırma, beklenen
/// portlar ve geçmiş.
class SavedDetailScreen extends StatefulWidget {
  const SavedDetailScreen({
    super.key,
    required this.settings,
    required this.store,
    required this.targetId,
  });

  final AppSettings settings;
  final SavedStore store;
  final String targetId;

  @override
  State<SavedDetailScreen> createState() => _SavedDetailScreenState();
}

class _SavedDetailScreenState extends State<SavedDetailScreen> {
  bool _compareMode = false;
  final List<String> _selected = [];

  SavedStore get store => widget.store;

  Future<void> _edit(SavedTarget t) =>
      showSavedTargetDialog(context, store, existing: t);

  Future<void> _delete(SavedTarget t) async {
    if (!await confirmDelete(
      context,
      '"${t.name}" ve ${store.history(t.id).length} kayıtlı taraması silinecek.',
    )) {
      return;
    }
    store.remove(t.id);
    if (mounted) Navigator.of(context).pop();
  }

  void _toggleSelect(SavedScan s) {
    setState(() {
      if (!_selected.remove(s.id)) {
        _selected.add(s.id);
        if (_selected.length > 2) _selected.removeAt(0);
      }
    });
  }

  void _compareSelected(List<SavedScan> history) {
    final picked = history.where((s) => _selected.contains(s.id)).toList()
      ..sort((a, b) => a.report.startedAt.compareTo(b.report.startedAt));
    if (picked.length != 2) return;
    final t = store.byId(widget.targetId);
    final diff = ScanDiff.compare(
      picked[0].report,
      picked[1].report,
      expected: t?.expected ?? const {},
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Karşılaştırma')),
          body: ListView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              Centered(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: DiffView(diff: diff),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openScan(SavedScan s) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PastScanScreen(store: store, scan: s),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, store.runner]),
      builder: (context, _) {
        final t = store.byId(widget.targetId);
        if (t == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Bu kayıt silinmiş.')),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(t.name, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Düzenle',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => _edit(t),
              ),
              IconButton(
                tooltip: 'Kaydı sil',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => _delete(t),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: ListView(
            padding: EdgeInsets.only(
              top: 12,
              bottom: 32 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Centered(child: _header(context, t)),
              ..._lastDiff(context, t),
              ..._hosts(context, t),
              ..._history(context, t),
            ],
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, SavedTarget t) {
    final theme = Theme.of(context);
    final runner = store.runner;
    final running = store.isRunning(t.id);
    final mine = store.runningId == t.id;
    final latest = store.latest(t.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.target.isEmpty ? 'Bağlı olduğun ağ' : t.target,
                        style: theme.textTheme.titleMedium
                            ?.merge(monoStyle)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(t.profileLabel, style: theme.textTheme.bodySmall),
                      Text(
                        latest == null
                            ? 'Henüz taranmadı'
                            : 'Son tarama: ${formatDateTime(latest.report.startedAt)}'
                                  ' (${relativeTime(latest.report.startedAt)})',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                RunButton(store: store, settings: widget.settings, target: t),
              ],
            ),
            if (running) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: runner.fraction,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                [
                  runner.phase?.label ?? 'Başlatılıyor',
                  if (runner.total > 0) '${runner.done} / ${runner.total}',
                  '${runner.hosts.length} cihaz',
                  '${runner.openPortCount} açık port',
                ].join(' · '),
                style: theme.textTheme.bodySmall,
              ),
            ] else if (mine && runner.error != null) ...[
              const SizedBox(height: 12),
              Text(
                runner.error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ] else if (mine && (runner.report?.cancelled ?? false)) ...[
              const SizedBox(height: 12),
              Text(
                'Tarama durduruldu; yarım sonuç geçmişe kaydedilmedi.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _lastDiff(BuildContext context, SavedTarget t) {
    final diff = store.lastDiff(t.id);
    if (diff == null) return const [];
    return [
      _SectionTitle('Son tarama ne değişti?'),
      Centered(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: DiffView(
              diff: diff,
              firstScan: store.history(t.id).length < 2,
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _hosts(BuildContext context, SavedTarget t) {
    final latest = store.latest(t.id);
    if (latest == null) return const [];
    final hosts = latest.report.hosts;
    return [
      _SectionTitle(
        'Son taramadaki cihazlar',
        trailing: PopupMenuButton<String>(
          tooltip: 'Beklenen portlar',
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: (v) {
            if (v == 'all') store.expectAllFromLatest(t.id);
            if (v == 'clear') store.clearExpected(t.id);
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'all',
              child: Text('Şu an açık olanların hepsi beklenen'),
            ),
            PopupMenuItem(
              value: 'clear',
              enabled: t.hasExpectations,
              child: const Text('Beklenen işaretlerini temizle'),
            ),
          ],
        ),
      ),
      Centered(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            t.hasExpectations
                ? 'İşaretli (✓) portlar burada normal sayılır; '
                      'işaretsiz açık portlar "beklenmeyen" olarak çıkar.'
                : 'Burada açık olması normal olan portları ✓ ile işaretle. '
                      'Sonraki taramalarda işaretsiz açık portlar '
                      '"beklenmeyen" olarak gösterilir.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ),
      if (hosts.isEmpty)
        const Centered(child: Text('Bu taramada yanıt veren cihaz yoktu.')),
      for (final h in hosts)
        Centered(
          child: HostCard(
            key: ValueKey('${latest.id}-${h.address}'),
            host: h,
            initiallyExpanded: hosts.length <= 3,
            expectedPorts: t.hasExpectations
                ? (t.expected[h.address] ?? const <int>{})
                : null,
            onToggleExpected: (port) =>
                store.toggleExpected(t.id, h.address, port),
          ),
        ),
    ];
  }

  List<Widget> _history(BuildContext context, SavedTarget t) {
    final history = store.history(t.id);
    if (history.isEmpty) return const [];
    final theme = Theme.of(context);
    return [
      _SectionTitle(
        'Geçmiş (${history.length})',
        trailing: history.length < 2
            ? null
            : TextButton.icon(
                onPressed: () => setState(() {
                  _compareMode = !_compareMode;
                  _selected.clear();
                }),
                icon: Icon(
                  _compareMode ? Icons.close_rounded : Icons.compare_arrows,
                ),
                label: Text(_compareMode ? 'Vazgeç' : 'Karşılaştır'),
              ),
      ),
      if (_compareMode)
        Centered(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'İki tarama seç (${_selected.length}/2)',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                FilledButton(
                  onPressed: _selected.length == 2
                      ? () => _compareSelected(history)
                      : null,
                  child: const Text('Karşılaştır'),
                ),
              ],
            ),
          ),
        ),
      Centered(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final s in history)
                _HistoryTile(
                  scan: s,
                  diff: store.diffWithPrevious(s),
                  selectable: _compareMode,
                  selected: _selected.contains(s.id),
                  onTap: _compareMode
                      ? () => _toggleSelect(s)
                      : () => _openScan(s),
                ),
            ],
          ),
        ),
      ),
    ];
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Centered(
      child: Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 4, left: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.titleMedium),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.scan,
    required this.diff,
    required this.selectable,
    required this.selected,
    required this.onTap,
  });

  final SavedScan scan;
  final ScanDiff? diff;
  final bool selectable;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = scan.report;
    final d = diff;
    final changeText = d == null
        ? 'ilk tarama'
        : d.hasChanges
        ? '${d.changeCount} değişiklik'
        : 'değişiklik yok';
    return ListTile(
      onTap: onTap,
      leading: selectable
          ? Checkbox(value: selected, onChanged: (_) => onTap())
          : Icon(
              d == null
                  ? Icons.flag_rounded
                  : d.hasChanges
                  ? Icons.change_circle_rounded
                  : Icons.check_circle_outline_rounded,
              color: d != null && d.hasChanges
                  ? riskColor(RiskLevel.medium, scheme)
                  : scheme.onSurfaceVariant,
            ),
      title: Text(formatDateTime(r.startedAt), style: monoStyle),
      subtitle: Text(
        '${r.hosts.length} cihaz · ${r.openPortCount} açık port · $changeText',
      ),
      trailing: selectable ? null : const Icon(Icons.chevron_right_rounded),
    );
  }
}

/// Geçmişteki tek bir tarama: bir öncekine göre fark ve cihazlar.
class PastScanScreen extends StatelessWidget {
  const PastScanScreen({super.key, required this.store, required this.scan});

  final SavedStore store;
  final SavedScan scan;

  @override
  Widget build(BuildContext context) {
    final diff = store.diffWithPrevious(scan);
    final r = scan.report;
    return Scaffold(
      appBar: AppBar(
        title: Text(formatDateTime(r.startedAt)),
        actions: [
          IconButton(
            tooltip: 'JSON olarak kopyala',
            icon: const Icon(Icons.copy_all_rounded),
            onPressed: () => copyReportJson(context, r),
          ),
          IconButton(
            tooltip: 'Bu taramayı sil',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              if (!await confirmDelete(
                context,
                '${formatDateTime(r.startedAt)} taraması geçmişten silinecek.',
              )) {
                return;
              }
              store.removeScan(scan);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.only(
          top: 12,
          bottom: 32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Centered(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: diff == null
                    ? Text(
                        'Bu, geçmişteki ilk tarama; karşılaştırılacak önceki '
                        'tarama yok.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      )
                    : DiffView(diff: diff),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final h in r.hosts)
            Centered(
              child: HostCard(
                key: ValueKey(h.address),
                host: h,
                initiallyExpanded: r.hosts.length <= 3,
              ),
            ),
        ],
      ),
    );
  }
}
