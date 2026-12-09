import 'dart:io';

import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

import '../dns_controller.dart';
import '../scan_controller.dart';
import '../store.dart';
import '../settings.dart';
import '../theme.dart';
import '../widgets/app_bar.dart';
import '../widgets/dialogs.dart';
import '../widgets/dns_view.dart';
import '../widgets/free_ip_view.dart';
import '../widgets/saved_dialogs.dart';
import '../widgets/results.dart';

enum _SortBy { address, openPorts, risk }

/// Son basılan düğme: sonuç alanında ne gösterileceği.
enum _Mode { scan, dns, free }

/// Hızlı Tarama: aklına ne gelirse yazıp baktığın ekran.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.settings,
    required this.store,
    this.onOpenSaved,
  });

  final AppSettings settings;
  final SavedStore store;

  /// Kayıtlı taramaya eklendikten sonra o kaydı açar.
  final void Function(SavedTarget target)? onOpenSaved;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scan = ScanController();
  final _dns = DnsController();
  _Mode _mode = _Mode.scan;
  FreeIpResult? _free;
  String? _freeNetwork;

  /// Tarama bitti, sessiz adreslere mDNS/NetBIOS soruluyor.
  bool _freeProbing = false;
  int _freeGeneration = 0;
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
    _dns.dispose();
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
    setState(() {
      _mode = _Mode.scan;
      _freeGeneration++;
      _freeProbing = false;
    });
    await _scan.start(spec, ports, widget.settings.scanOptions());
  }

  /// DNS sorgusu yapılabilecek isim/IP (ip:port'ta port yok sayılır).
  String? _dnsName(TargetSpec? spec) =>
      spec != null &&
          (spec.kind == TargetKind.singleHost ||
              spec.kind == TargetKind.singlePort)
      ? spec.host
      : null;

  Future<void> _startDns() async {
    final name = _dnsName(_parsedTarget().$1);
    if (name == null) {
      return _snack('DNS sorgusu için bir alan adı ya da IP yaz.');
    }
    setState(() => _mode = _Mode.dns);
    await _dns.start(name);
  }

  /// Boş IP bulunacak ağ (boş kutu → bağlı olunan ağ).
  TargetSpec? _freeSpec(TargetSpec? spec) {
    if (spec == null) return null;
    if (spec.kind == TargetKind.network) return spec;
    if (spec.kind == TargetKind.localNetwork && _networks.isNotEmpty) {
      return TargetSpec.parse(_networks.first.cidr);
    }
    return null;
  }

  Future<void> _startFree() async {
    final spec = _freeSpec(_parsedTarget().$1);
    if (spec == null) {
      return _snack('Boş IP için bir ağ yaz (ör. 192.168.1.0/24).');
    }
    if (spec.addresses.any((a) => !a.isPrivate && !a.isLoopback)) {
      if (!await confirmPublicRange(context, spec.addresses.length)) return;
    }
    final addresses = spec.addresses;
    final gen = ++_freeGeneration;
    setState(() {
      _mode = _Mode.free;
      _free = null;
      _freeProbing = false;
      _freeNetwork = spec.input;
    });
    await _scan.start(
      spec,
      const [],
      widget.settings.scanOptions(),
      onFinished: (report) async {
        if (!mounted || gen != _freeGeneration) return;
        setState(() => _freeProbing = true);
        final responding = {for (final h in report.hosts) h.address};
        final arp = await readArpTable();
        // TCP'ye yanıt vermeyenlere mDNS / NetBIOS ile sor: cevap veren
        // cihaz ağdadır ve adını da söyler.
        final silentNames = await askSilentDevices([
          for (final a in addresses)
            if (!responding.contains('$a')) '$a',
        ], cancelled: () => !mounted || gen != _freeGeneration);
        if (!mounted || gen != _freeGeneration) return;
        setState(() {
          _freeProbing = false;
          _free = computeFreeIps(
            addresses: addresses,
            responding: responding,
            arpTable: arp,
            answeredByName: silentNames.keys.toSet(),
            names: {
              for (final h in report.hosts)
                if (h.hostname != null)
                  h.address: DeviceName(
                    h.hostname!,
                    NameSource.values.firstWhere(
                      (n) => n.label == h.nameSource,
                      orElse: () => NameSource.dns,
                    ),
                  ),
              ...silentNames,
            },
          );
        });
      },
    );
  }

  /// Biten taramayı, ilk geçmiş kaydı olarak Kayıtlı Taramalar'a ekler.
  Future<void> _saveCurrent() async {
    final report = _scan.report;
    final spec = _scan.spec;
    if (report == null || spec == null) return;
    final saved = await showSavedTargetDialog(
      context,
      widget.store,
      initialTarget: spec.input,
      initialProfile: _profile,
      initialCustomPorts: _customPorts.text,
      firstReport: report,
    );
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('"${saved.name}" kayıtlı taramalara eklendi'),
          action: widget.onOpenSaved == null
              ? null
              : SnackBarAction(
                  label: 'Aç',
                  onPressed: () => widget.onOpenSaved!(saved),
                ),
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
        title: brandTitle(),
        actions: commonActions(context, widget.settings),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_scan, _dns]),
        builder: (context, _) => CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Centered(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    _buildInputCard(context),
                    if (_scan.spec != null && _mode != _Mode.dns) ...[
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
    final running = _scan.running || _dns.running;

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

    Widget action({
      required String label,
      required IconData icon,
      required bool primary,
      required bool isRunning,
      required VoidCallback? onStart,
      required VoidCallback onStop,
      String? tooltip,
    }) {
      final style = ButtonStyle(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 8),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
      );
      Widget content(IconData i, String l) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [Icon(i, size: 18), const SizedBox(width: 6), Text(l)],
        ),
      );
      final Widget b;
      if (isRunning) {
        b = FilledButton.tonal(
          style: style,
          onPressed: onStop,
          child: content(Icons.stop_rounded, 'Durdur'),
        );
      } else if (primary) {
        b = FilledButton(
          style: style,
          onPressed: running ? null : onStart,
          child: content(icon, label),
        );
      } else {
        b = FilledButton.tonal(
          style: style,
          onPressed: running ? null : onStart,
          child: content(icon, label),
        );
      }
      return Expanded(
        child: tooltip == null ? b : Tooltip(message: tooltip, child: b),
      );
    }

    final dnsName = _dnsName(spec);
    final freeSpec = _freeSpec(spec);
    final buttons = Row(
      children: [
        action(
          label: singlePort ? 'Kontrol et' : 'Tara',
          icon: singlePort ? Icons.bolt_rounded : Icons.radar_rounded,
          primary: true,
          isRunning: _scan.running && _mode == _Mode.scan,
          onStart: spec == null ? null : _start,
          onStop: _scan.cancel,
        ),
        const SizedBox(width: 8),
        action(
          label: 'DNS sorgula',
          icon: Icons.dns_rounded,
          primary: false,
          isRunning: _dns.running,
          onStart: dnsName == null ? null : _startDns,
          onStop: _dns.cancel,
          tooltip: dnsName == null
              ? 'Bir alan adı ya da IP yaz'
              : 'İsmi dünyadaki DNS sunucularında çöz',
        ),
        const SizedBox(width: 8),
        action(
          label: 'Boş IP bul',
          icon: Icons.event_available_rounded,
          primary: false,
          isRunning: _scan.running && _mode == _Mode.free,
          onStart: freeSpec == null ? null : _startFree,
          onStop: _scan.cancel,
          tooltip: freeSpec == null
              ? 'Bir ağ yaz (ör. 192.168.1.0/24) ya da kutuyu boş bırak'
              : '${freeSpec.input} içinde yanıt vermeyen adresleri bul',
        ),
      ],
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
                      buttons,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: targetField),
                        const SizedBox(width: 12),
                        SizedBox(width: 230, child: profileField),
                      ],
                    ),
                    const SizedBox(height: 12),
                    buttons,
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
                if (!s.running &&
                    s.report != null &&
                    !isSingle &&
                    _mode == _Mode.scan) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'JSON olarak kopyala',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy_all_rounded, size: 20),
                    onPressed: () => copyReportJson(context, s.report!),
                  ),
                ],
                if (!s.running &&
                    s.report != null &&
                    !s.report!.cancelled &&
                    _mode == _Mode.scan)
                  IconButton(
                    tooltip: 'Kayıtlı taramalara ekle',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                    onPressed: _saveCurrent,
                  ),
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
    if (_mode == _Mode.dns) {
      if (_dns.name == null) return const [];
      return [
        SliverToBoxAdapter(
          child: Centered(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DnsResultView(
                name: _dns.name!,
                type: _dns.type,
                answers: List.of(_dns.answers),
                total: _dns.total,
                running: _dns.running,
                reverse: _dns.isReverse,
                onTypeChanged: (t) => _dns.start(_dns.name!, type: t),
              ),
            ),
          ),
        ),
      ];
    }
    final s = _scan;
    if (s.spec == null || s.error != null) return const [];
    if (_mode == _Mode.free) {
      final free = _free;
      if (_freeProbing) {
        return [
          SliverToBoxAdapter(
            child: Centered(
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Yanıt vermeyen adreslere mDNS / NetBIOS ile '
                        'soruluyor…',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ];
      }
      if (free == null) return const [];
      return [
        SliverToBoxAdapter(
          child: Centered(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FreeIpView(result: free, network: _freeNetwork ?? ''),
            ),
          ),
        ),
      ];
    }

    // Tek port kontrolü
    if (s.spec!.kind == TargetKind.singlePort) {
      final r = s.report?.singlePort;
      if (r == null) return const [];
      return [
        SliverToBoxAdapter(
          child: Centered(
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
      child: Centered(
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
          child: Centered(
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
        itemBuilder: (context, i) => Centered(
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
