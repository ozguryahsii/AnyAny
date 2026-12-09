import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';

import '../store.dart';
import 'dialogs.dart';

/// Kayıtlı tarama ekleme / düzenleme penceresi.
///
/// [existing] verilirse düzenler; yoksa yeni kayıt ekler. [firstReport]
/// verilirse (Hızlı Tarama'dan "kaydet") geçmişin ilk taraması olur.
Future<SavedTarget?> showSavedTargetDialog(
  BuildContext context,
  SavedStore store, {
  SavedTarget? existing,
  String? initialTarget,
  PortProfile? initialProfile,
  String? initialCustomPorts,
  ScanReport? firstReport,
}) {
  return showDialog<SavedTarget>(
    context: context,
    builder: (_) => _SavedTargetDialog(
      store: store,
      existing: existing,
      initialTarget: existing?.target ?? initialTarget ?? '',
      initialProfile: existing?.profile ?? initialProfile ?? PortProfile.top100,
      initialCustomPorts: existing?.customPorts ?? initialCustomPorts ?? '',
      firstReport: firstReport,
    ),
  );
}

/// Boş hedef = bağlı olunan yerel ağ.
String defaultNameFor(String target) =>
    target.trim().isEmpty ? 'Bağlı olduğum ağ' : target.trim();

class _SavedTargetDialog extends StatefulWidget {
  const _SavedTargetDialog({
    required this.store,
    required this.existing,
    required this.initialTarget,
    required this.initialProfile,
    required this.initialCustomPorts,
    required this.firstReport,
  });

  final SavedStore store;
  final SavedTarget? existing;
  final String initialTarget;
  final PortProfile initialProfile;
  final String initialCustomPorts;
  final ScanReport? firstReport;

  @override
  State<_SavedTargetDialog> createState() => _SavedTargetDialogState();
}

class _SavedTargetDialogState extends State<_SavedTargetDialog> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _target = TextEditingController(text: widget.initialTarget);
  late final _custom = TextEditingController(text: widget.initialCustomPorts);
  late PortProfile _profile = widget.initialProfile;
  String? _error;

  @override
  void initState() {
    super.initState();
    _target.addListener(() => setState(() => _error = null));
    _custom.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _custom.dispose();
    super.dispose();
  }

  TargetSpec? get _spec {
    try {
      return TargetSpec.parse(_target.text);
    } on FormatException {
      return null;
    }
  }

  Future<void> _submit() async {
    final TargetSpec spec;
    try {
      spec = TargetSpec.parse(_target.text);
    } on FormatException catch (e) {
      return setState(() => _error = e.message);
    }
    if (spec.kind != TargetKind.singlePort) {
      try {
        final ports = portsForProfile(_profile, custom: _custom.text);
        if (spec.kind == TargetKind.singleHost && ports.isEmpty) {
          return setState(
            () => _error = 'Tek host için bir port profili seç (ör. Top 100).',
          );
        }
      } on FormatException catch (e) {
        return setState(() => _error = e.message);
      }
    }
    if (spec.kind == TargetKind.network &&
        spec.addresses.length > 1 &&
        spec.addresses.any((a) => !a.isPrivate && !a.isLoopback)) {
      if (!await confirmPublicRange(context, spec.addresses.length)) return;
    }
    if (!mounted) return;

    final name = _name.text.trim().isEmpty
        ? defaultNameFor(_target.text)
        : _name.text.trim();
    final existing = widget.existing;
    final SavedTarget result;
    if (existing != null) {
      widget.store.update(
        existing,
        name: name,
        target: _target.text.trim(),
        profile: _profile,
        customPorts: _custom.text.trim(),
      );
      result = existing;
    } else {
      result = widget.store.add(
        name: name,
        target: _target.text.trim(),
        profile: _profile,
        customPorts: _custom.text.trim(),
        firstReport: widget.firstReport,
      );
    }
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = _spec;
    final singlePort = spec?.kind == TargetKind.singlePort;
    return AlertDialog(
      title: Text(widget.existing == null ? 'Kayıtlı tarama' : 'Kaydı düzenle'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Ad',
                hintText: defaultNameFor(_target.text),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _target,
              autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Hedef',
                hintText: 'IP, DNS, 192.168.1.0/24 · boş = bağlı ağ',
              ),
            ),
            const SizedBox(height: 12),
            if (!singlePort)
              DropdownButtonFormField<PortProfile>(
                initialValue: _profile,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Portlar'),
                items: [
                  for (final p in PortProfile.values)
                    DropdownMenuItem(
                      value: p,
                      child: Text(p.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (p) => setState(() => _profile = p ?? _profile),
              ),
            if (!singlePort && _profile == PortProfile.custom) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _custom,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Özel portlar',
                  hintText: '22,80,443,8000-8100',
                ),
              ),
            ],
            if (widget.firstReport != null) ...[
              const SizedBox(height: 12),
              Text(
                'Az önceki tarama, geçmişin ilk kaydı olarak eklenecek.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.existing == null ? 'Kaydet' : 'Güncelle'),
        ),
      ],
    );
  }
}

/// Silme onayı.
Future<bool> confirmDelete(BuildContext context, String what) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Silinsin mi?'),
      content: Text(what),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Sil'),
        ),
      ],
    ),
  );
  return ok ?? false;
}
