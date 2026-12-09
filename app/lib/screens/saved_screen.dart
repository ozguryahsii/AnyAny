import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

import '../settings.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/app_bar.dart';
import '../widgets/saved_dialogs.dart';
import 'saved_detail_screen.dart';

/// Kayıtlı Taramalar: arada bir girip "Tara"ya bastığın hedefler.
class SavedScreen extends StatelessWidget {
  const SavedScreen({super.key, required this.settings, required this.store});

  final AppSettings settings;
  final SavedStore store;

  static Future<void> openDetail(
    BuildContext context,
    AppSettings settings,
    SavedStore store,
    SavedTarget target,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SavedDetailScreen(
        settings: settings,
        store: store,
        targetId: target.id,
      ),
    ),
  );

  Future<void> _add(BuildContext context) async {
    final t = await showSavedTargetDialog(context, store);
    if (t != null && context.mounted) {
      await openDetail(context, settings, store, t);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: brandTitle(),
        actions: commonActions(context, settings),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'yeni-kayit',
        onPressed: () => _add(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Yeni kayıt'),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([store, store.runner]),
        builder: (context, _) {
          final targets = store.targets;
          if (targets.isEmpty) return _Empty(onAdd: () => _add(context));
          return ListView(
            padding: EdgeInsets.only(
              top: 12,
              bottom: 96 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (store.loadError != null)
                Centered(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        store.loadError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                ),
              for (final t in targets)
                Centered(
                  child: SavedTargetCard(
                    key: ValueKey(t.id),
                    target: t,
                    store: store,
                    settings: settings,
                    onOpen: () => openDetail(context, settings, store, t),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/mascot.png', width: 96, height: 96),
              const SizedBox(height: 16),
              Text(
                'Henüz kayıtlı tarama yok',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Düzenli kontrol ettiğin ağları ve sunucuları buraya ekle. '
                'Arada bir girip "Tara"ya bas; AnyAny bir önceki taramaya göre '
                'neyin değiştiğini ve beklemediğin açık portları gösterir.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Hızlı Tarama\'da bir tarama bitince 🔖 düğmesiyle de '
                'ekleyebilirsin.',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Yeni kayıt'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kayıtlı hedefi kısaca özetleyen kart: son tarama, değişiklik sayısı,
/// beklenmeyen portlar ve "Tara" düğmesi.
class SavedTargetCard extends StatelessWidget {
  const SavedTargetCard({
    super.key,
    required this.target,
    required this.store,
    required this.settings,
    required this.onOpen,
  });

  final SavedTarget target;
  final SavedStore store;
  final AppSettings settings;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final latest = store.latest(target.id);
    final diff = store.lastDiff(target.id);
    final running = store.isRunning(target.id);
    final firstScan = store.history(target.id).length < 2;

    final chips = <Widget>[];
    if (latest != null) {
      final r = latest.report;
      chips.add(
        _Pill('${r.hosts.length} cihaz · ${r.openPortCount} açık port'),
      );
      if (!firstScan && diff != null) {
        chips.add(
          diff.hasChanges
              ? _Pill(
                  '${diff.changeCount} değişiklik',
                  color: riskColor(RiskLevel.medium, scheme),
                )
              : _Pill('Değişiklik yok', color: stateColor(PortState.open)),
        );
      }
      if (diff != null && diff.unexpected.isNotEmpty) {
        chips.add(
          _Pill(
            '${diff.unexpected.length} beklenmeyen',
            color: riskColor(RiskLevel.high, scheme),
          ),
        );
      }
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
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
                          target.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${target.target.isEmpty ? 'bağlı ağ' : target.target}'
                          ' · ${target.profileLabel}',
                          style: theme.textTheme.bodySmall
                              ?.merge(monoStyle)
                              .copyWith(color: scheme.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          latest == null
                              ? 'Henüz taranmadı'
                              : 'Son tarama: ${relativeTime(latest.report.startedAt)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  RunButton(store: store, settings: settings, target: target),
                ],
              ),
              if (running) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: store.runner.fraction,
                    minHeight: 5,
                  ),
                ),
              ],
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: chips),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Tara" / "Durdur" düğmesi. Aynı anda yalnızca bir kayıtlı tarama çalışır.
class RunButton extends StatelessWidget {
  const RunButton({
    super.key,
    required this.store,
    required this.settings,
    required this.target,
  });

  final SavedStore store;
  final AppSettings settings;
  final SavedTarget target;

  @override
  Widget build(BuildContext context) {
    if (store.isRunning(target.id)) {
      return FilledButton.tonalIcon(
        onPressed: store.runner.cancel,
        icon: const Icon(Icons.stop_rounded),
        label: const Text('Durdur'),
      );
    }
    final busy = store.runner.running;
    return FilledButton.icon(
      onPressed: busy ? null : () => store.run(target, settings.scanOptions()),
      icon: const Icon(Icons.radar_rounded),
      label: const Text('Tara'),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: c, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// "az önce", "12 dk önce", "3 saat önce", "dün", "4 gün önce", sonra tarih.
String relativeTime(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'az önce';
  if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
  if (d.inHours < 24) return '${d.inHours} saat önce';
  if (d.inDays == 1) return 'dün';
  if (d.inDays < 7) return '${d.inDays} gün önce';
  return formatDateTime(t);
}
