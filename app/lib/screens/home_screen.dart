import 'dart:io';

import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

import '../scan_controller.dart';
import '../settings.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/results.dart';

enum _SortBy { address, openPorts, risk }

/// Hızlı Tarama: aklına ne gelirse yazıp baktığın ekran.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.settings});

  final AppSettings settings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scan = ScanController();
  final _target = TextEditingController();
  late final _customPorts = TextEditingController(
    text: widget.settings.customPorts,
  );
  final _filter = TextEditingController();

  late PortProfile _profile = PortProfile.values.firstWhere(
    (p) => p.name == widget.settings.lastProfile,
    orElse: () => PortProfile.top100,
  );
  List<LocalNetwork> _networks = const [];
  bool _onlyRisky = false;
  bool _onlyWithOpen = false;
  _SortBy _sort = _SortBy.address;

  @override
  void initState() {
    super.initState();
    _target.addListener(() => setState(() {}));
    _customPorts.addListener(() => setState(() {}));
    _filter.addListener(() => setState(() {}));
    detectLocalNetworks()
        .then((n) {
          if (mounted) setState(() => _networks = n);
        })
        .catchError((_) {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!widget.settings.disclaimerAccepted && mounted) {
        showDisclaimer(context, widget.settings);
      }
    });
  }

  @override
  void dispose() {
    _scan.dispose();
    _target.dispose();
    _customPorts.dispose();
    _filter.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- girdi

  (TargetSpec?, String?) _parsedTarget() {
    try {
      return (TargetSpec.parse(_target.text), null);
    } on FormatException catch (e) {
      return (null, e.message);
    }
  }

  (List<int>?, String?) _parsedPorts() {
    try {
      return (portsForProfile(_profile, custom: _customPorts.text), null);
    } on FormatException catch (e) {
      return (null, e.message);
    }
  }

  String _hint(TargetSpec spec, List<int>? ports) {
    final n = ports?.length ?? 0;
    switch (spec.kind) {
      case TargetKind.singlePort:
        return 'Tek port kontrolü → ${spec.host} : ${spec.port}';
      case TargetKind.singleHost:
        return '${spec.isDnsName ? 'DNS adı' : 'Tek host'} → ${spec.host} · $n port taranacak';
      case TargetKind.network:
        final ports = _profile == PortProfile.discoveryOnly
            ? 'sadece canlı host keşfi'
            : 'canlı hostlarda $n port';
        return 'Ağ taraması → ${spec.addresses.length} adres · $ports';
      case TargetKind.localNetwork:
        final net = _networks.isEmpty ? 'yerel ağ' : _networks.first.cidr;
        final ports = _profile == PortProfile.discoveryOnly
            ? 'sadece canlı host keşfi'
            : 'canlı hostlarda $n port';
        return 'Boş bırakıldı → bağlı olduğun ağ ($net) · $ports';
    }
  }

  Future<void> _start() async {
    final (spec, targetError) = _parsedTarget();
    if (spec == null) return _snack(targetError!);
    var ports = <int>[];
    if (spec.kind != TargetKind.singlePort) {
      final (p, portError) = _parsedPorts();
      if (p == null) return _snack(portError!);
      ports = p;
      if (spec.kind == TargetKind.singleHost && ports.isEmpty) {
        return _snack('Tek host için bir port profili seç (ör. Top 100).');
      }
    }
    if (spec.kind == TargetKind.network &&
        spec.addresses.length > 1 &&
        spec.addresses.any((a) => !a.isPrivate && !a.isLoopback)) {
      if (!await confirmPublicRange(context, spec.addresses.length)) return;
    }
    widget.settings
      ..lastProfile = _profile.name
      ..customPorts = _customPorts.text;
    final s = widget.settings;
    await _scan.start(
      spec,
      ports,
      ScanOptions(
        concurrency: s.concurrency,
        timeout: Duration(milliseconds: s.timeoutMs),
        discoveryTimeout: Duration(milliseconds: (s.timeoutMs * 1.2).round()),
        grabBanners: s.grabBanners,
        resolveHostnames: s.resolveHostnames,
      ),
    );
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Image.asset('assets/mascot.png', width: 34, height: 34),
            const SizedBox(width: 10),
            const Text('AnyAny', style: TextStyle(fontWeight: FontWeight.w800)),
            if (MediaQuery.sizeOf(context).width >= 520) ...[
              const SizedBox(width: 10),
              Text(
                'Hızlı Tarama',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 15,
                ),
              ),
            ],
          ],
        ),
        actions: [
          ListenableBuilder(
            listenable: widget.settings,
            builder: (context, _) {
              final dark = Theme.of(context).brightness == Brightness.dark;
              return IconButton(
                tooltip: dark ? 'Açık tema' : 'Koyu tema',
                icon: Icon(
                  dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                ),
                onPressed: () => widget.settings.themeMode = dark
                    ? ThemeMode.light
                    : ThemeMode.dark,
              );
            },
          ),
          IconButton(
            tooltip: 'Tarama ayarları',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => SettingsSheet.show(context, widget.settings),
          ),
          IconButton(
            tooltip: 'Hakkında',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => showAbout(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListenableBuilder(
        listenable: _scan,
        builder: (context, _) => CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _Centered(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    _buildInputCard(context),
                    if (_scan.spec != null) ...[
                      const SizedBox(height: 12),
                      _buildStatus(context),
                    ],
                  ],
                ),
              ),
            ),
            ..._buildResults(context),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 32 + MediaQuery.paddingOf(context).bottom,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputCard(BuildContext context) {
    final theme = Theme.of(context);
    final (spec, targetError) = _parsedTarget();
    final (ports, portError) = _parsedPorts();
    final singlePort = spec?.kind == TargetKind.singlePort;
    final running = _scan.running;

    final targetField = TextField(
      controller: _target,
      enabled: !running,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.url,
      style: monoStyle.copyWith(fontSize: 16),
      textInputAction: TextInputAction.go,
      onSubmitted: (_) => running ? null : _start(),
      decoration: InputDecoration(
        labelText: 'Hedef',
        hintText: 'IP, DNS, IP:port, 192.168.1.0/24 … ya da boş bırak',
        prefixIcon: const Icon(Icons.travel_explore_rounded),
        suffixIcon: _target.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Temizle',
                icon: const Icon(Icons.close_rounded),
                onPressed: running ? null : _target.clear,
              ),
      ),
    );

    final profileField = DropdownButtonFormField<PortProfile>(
      initialValue: _profile,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Port profili',
        helperText: singlePort ? 'Port hedefte belirtildi' : null,
      ),
      items: [
        for (final p in PortProfile.values)
          DropdownMenuItem(
            value: p,
            child: Text(p.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: running || singlePort
          ? null
          : (p) => setState(() => _profile = p!),
    );

    final button = SizedBox(
      height: 48,
      child: running
          ? FilledButton.tonalIcon(
              onPressed: _scan.cancel,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('Durdur'),
            )
          : FilledButton.icon(
              onPressed: spec == null ? null : _start,
              icon: Icon(singlePort ? Icons.bolt_rounded : Icons.radar_rounded),
              label: Text(singlePort ? 'Kontrol et' : 'Tara'),
            ),
    );

    final hintText =
        targetError ??
        (portError != null && !singlePort ? portError : _hint(spec!, ports));
    final hintIsError =
        targetError != null || (portError != null && !singlePort);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, c) {
                if (c.maxWidth < 640) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      targetField,
                      const SizedBox(height: 12),
                      profileField,
                      const SizedBox(height: 12),
                      button,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: targetField),
                    const SizedBox(width: 12),
                    SizedBox(width: 230, child: profileField),
                    const SizedBox(width: 12),
                    button,
                  ],
                );
              },
            ),
            if (_profile == PortProfile.custom && !singlePort) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _customPorts,
                enabled: !running,
                style: monoStyle,
                decoration: const InputDecoration(
                  labelText: 'Portlar',
                  hintText: '22,80,443,8000-8100',
                  prefixIcon: Icon(Icons.numbers_rounded),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  hintIsError
                      ? Icons.error_outline_rounded
                      : Icons.lightbulb_outline_rounded,
                  size: 16,
                  color: hintIsError
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hintText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: hintIsError ? theme.colorScheme.error : null,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in _networks.take(3))
                  ActionChip(
                    avatar: const Icon(Icons.wifi_rounded, size: 16),
                    label: Text('Ağımı keşfet: ${n.cidr}'),
                    tooltip: '${n.interfaceName} · bu cihaz ${n.address}',
                    onPressed: running ? null : () => _target.text = n.cidr,
                  ),
                for (final ex in const ['127.0.0.1', 'scanme.nmap.org:22'])
                  ActionChip(
                    avatar: const Icon(Icons.edit_note_rounded, size: 16),
                    label: Text(ex, style: monoStyle.copyWith(fontSize: 12)),
                    onPressed: running ? null : () => _target.text = ex,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatus(BuildContext context) {
    final theme = Theme.of(context);
    final s = _scan;
    final secs = (s.elapsed.inMilliseconds / 1000).toStringAsFixed(1);
    final String title;
    if (s.error != null) {
      title = 'Tarama başarısız';
    } else if (s.running) {
      title = s.phase?.label ?? 'Başlatılıyor';
    } else if (s.report?.cancelled ?? false) {
      title = 'Durduruldu';
    } else {
      title = 'Tamamlandı';
    }
    final isSingle = s.spec?.kind == TargetKind.singlePort;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (s.running)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                else
                  Icon(
                    s.error != null
                        ? Icons.error_rounded
                        : Icons.check_circle_rounded,
                    color: s.error != null
                        ? theme.colorScheme.error
                        : stateColor(PortState.open),
                    size: 20,
                  ),
                const SizedBox(width: 10),
                Text(title, style: theme.textTheme.titleSmall),
                if (s.running && s.total > 0) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${s.done} / ${s.total}',
                    style: theme.textTheme.bodySmall?.merge(monoStyle),
                  ),
                ],
                const Spacer(),
                Text(
                  '$secs sn',
                  style: theme.textTheme.bodySmall?.merge(monoStyle),
                ),
                if (!s.running && s.report != null && !isSingle) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'JSON olarak kopyala',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy_all_rounded, size: 20),
                    onPressed: () => copyReportJson(context, s.report!),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: s.running ? s.fraction : 1,
                minHeight: 6,
                color: s.error != null ? theme.colorScheme.error : null,
              ),
            ),
            const SizedBox(height: 10),
            if (s.error != null)
              Text(s.error!, style: TextStyle(color: theme.colorScheme.error))
            else
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  if (s.message != null)
                    Text(s.message!, style: theme.textTheme.bodySmall),
                  if (!isSingle) ...[
                    Text(
                      '${s.hosts.length} host',
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      '${s.openPortCount} açık port',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (s.report != null)
                      Text(
                        '${s.report!.addressesChecked} adres kontrol edildi',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildResults(BuildContext context) {
    final s = _scan;
    if (s.spec == null || s.error != null) return const [];

    // Tek port kontrolü
    if (s.spec!.kind == TargetKind.singlePort) {
      final r = s.report?.singlePort;
      if (r == null) return const [];
      return [
        SliverToBoxAdapter(
          child: _Centered(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SinglePortCard(host: s.report!.hosts.first, result: r),
            ),
          ),
        ),
      ];
    }

    final isNetwork = s.spec!.kind != TargetKind.singleHost;
    var hosts = s.hosts;
    final q = _filter.text.trim().toLowerCase();
    hosts = hosts.where((h) {
      final open = h.openPorts;
      if (_onlyRisky && h.maxRisk == RiskLevel.none) return false;
      if (_onlyWithOpen && open.isEmpty) return false;
      if (q.isEmpty) return true;
      if (h.address.contains(q) ||
          (h.hostname?.toLowerCase().contains(q) ?? false)) {
        return true;
      }
      return open.any(
        (p) =>
            '${p.port}' == q ||
            (p.service?.name?.toLowerCase().contains(q) ?? false) ||
            (p.service?.banner?.toLowerCase().contains(q) ?? false),
      );
    }).toList();
    switch (_sort) {
      case _SortBy.address:
        hosts.sort((a, b) => a.compareByAddress(b));
      case _SortBy.openPorts:
        hosts.sort((a, b) => b.openPorts.length.compareTo(a.openPorts.length));
      case _SortBy.risk:
        hosts.sort((a, b) {
          final c = b.maxRisk.index.compareTo(a.maxRisk.index);
          return c != 0 ? c : b.openPorts.length.compareTo(a.openPorts.length);
        });
    }

    final toolbar = SliverToBoxAdapter(
      child: _Centered(
        child: Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _filter,
                  decoration: const InputDecoration(
                    hintText: 'Filtrele: IP, ad, port, servis',
                    prefixIcon: Icon(Icons.filter_list_rounded),
                  ),
                ),
              ),
              FilterChip(
                label: const Text('Sadece riskliler'),
                selected: _onlyRisky,
                onSelected: (v) => setState(() => _onlyRisky = v),
              ),
              if (isNetwork)
                FilterChip(
                  label: const Text('Açık portu olanlar'),
                  selected: _onlyWithOpen,
                  onSelected: (v) => setState(() => _onlyWithOpen = v),
                ),
              if (isNetwork)
                DropdownButton<_SortBy>(
                  value: _sort,
                  borderRadius: BorderRadius.circular(12),
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(
                      value: _SortBy.address,
                      child: Text('Sırala: IP'),
                    ),
                    DropdownMenuItem(
                      value: _SortBy.openPorts,
                      child: Text('Sırala: Açık port'),
                    ),
                    DropdownMenuItem(
                      value: _SortBy.risk,
                      child: Text('Sırala: Risk'),
                    ),
                  ],
                  onChanged: (v) => setState(() => _sort = v!),
                ),
            ],
          ),
        ),
      ),
    );

    if (hosts.isEmpty) {
      final empty = s.running
          ? 'Aranıyor…'
          : s.hosts.isEmpty
          ? (isNetwork
                ? (Platform.isIOS
                      ? 'Canlı host bulunamadı. iPhone\'da Ayarlar → Gizlilik ve Güvenlik → Yerel Ağ altında AnyAny\'ye izin verdiğinden emin ol.'
                      : 'Canlı host bulunamadı. Güvenlik duvarı TCP isteklerini düşürüyor olabilir.')
                : 'Açık port bulunamadı.')
          : 'Filtreye uyan sonuç yok.';
      return [
        toolbar,
        SliverToBoxAdapter(
          child: _Centered(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  Opacity(
                    opacity: 0.5,
                    child: Image.asset(
                      'assets/mascot.png',
                      width: 96,
                      height: 96,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(empty, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    return [
      toolbar,
      SliverList.separated(
        itemCount: hosts.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) => _Centered(
          child: HostCard(
            key: ValueKey(hosts[i].address),
            host: hosts[i],
            initiallyExpanded: !isNetwork || hosts.length <= 3,
            scanning: s.running,
          ),
        ),
      ),
    ];
  }
}

/// İçeriği geniş ekranlarda ortalar ve yatay boşluk verir.
class _Centered extends StatelessWidget {
  const _Centered({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}
