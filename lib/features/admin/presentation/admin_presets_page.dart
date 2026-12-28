// File: lib/features/admin/presentation/admin_presets_page.dart
// Purpose: VEAYOS Admin -> Presets & Atlas Defaults screen: CSV validation/paste
// (blocking duplicate codes and duplicate names), versioned publish (showing only
// active version), and Adult/Child 2D Atlas defaults with live preview.
// Used by: app_router.dart (/admin/presets).
// Security note: Admin-only screen; zero patient PHI access.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/state_views.dart';
import '../../consultation/domain/lesion_pin_controller.dart';
import '../../consultation/presentation/body_map_widget.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';
import '../domain/csv_preset_validator.dart';

/// Admin Presets & Adult/Child Atlas Defaults screen.
class AdminPresetsPage extends ConsumerStatefulWidget {
  const AdminPresetsPage({super.key});

  @override
  ConsumerState<AdminPresetsPage> createState() => _AdminPresetsPageState();
}

class _AdminPresetsPageState extends ConsumerState<AdminPresetsPage> {
  final _csvCtrl = TextEditingController();
  List<AdminWorkspace> _workspaces = const [];
  String? _selectedClinicId;
  AdminPresetsBundle? _bundle;
  String _category = 'Diagnosis';
  String _adultMode = 'front';
  String _childMode = 'child_body';
  CsvValidationResult? _validation;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _csvCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ws = await ref.read(adminRepositoryProvider).listWorkspaces();
      final cid = ws.workspaces.firstOrNull?.clinicId;
      AdminPresetsBundle? pb;
      if (cid != null) {
        pb = await ref.read(adminRepositoryProvider).fetchPresets(cid);
      }
      if (mounted) {
        setState(() {
          _workspaces = ws.workspaces;
          _selectedClinicId = cid;
          _bundle = pb;
          if (pb != null) {
            _adultMode = pb.adultDefaultAtlasMode;
            _childMode = pb.childDefaultAtlasMode;
          }
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadClinicPresets(String clinicId) async {
    setState(() => _busy = true);
    try {
      final pb = await ref.read(adminRepositoryProvider).fetchPresets(clinicId);
      if (mounted) {
        setState(() {
          _selectedClinicId = clinicId;
          _bundle = pb;
          _adultMode = pb.adultDefaultAtlasMode;
          _childMode = pb.childDefaultAtlasMode;
        });
      }
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _validateCsv() {
    setState(() {
      _validation = CsvPresetValidator.validateCsv(_csvCtrl.text, _category);
    });
  }

  Future<void> _publishPresets() async {
    final cid = _selectedClinicId;
    final val = CsvPresetValidator.validateCsv(_csvCtrl.text, _category);
    setState(() => _validation = val);
    if (cid == null || !val.isValid || _busy) return;

    setState(() => _busy = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .publishPresets(clinicId: cid, category: _category, items: val.items);
      _csvCtrl.clear();
      _validation = null;
      await _loadClinicPresets(cid);
      _msg('Published new active $_category presets.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveAtlasDefaults() async {
    final cid = _selectedClinicId;
    if (cid == null || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .updateAtlasDefaults(
            clinicId: cid,
            adultDefaultAtlasMode: _adultMode,
            childDefaultAtlasMode: _childMode,
          );
      _msg('Adult & Child atlas defaults updated.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final activeForCat = (_bundle?.presets ?? const [])
        .where((p) => p.category == _category && p.isActive)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Presets & Atlas Defaults',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        if (_loading)
          const LoadingView(message: 'Loading clinic presets...')
        else if (_error != null)
          ErrorView(message: _error!, onRetry: _loadInitial)
        else ...[
          DropdownButtonFormField<String>(
            value: _selectedClinicId,
            decoration: const InputDecoration(labelText: 'Target Clinic'),
            items: _workspaces
                .map(
                  (w) => DropdownMenuItem(
                    value: w.clinicId,
                    child: Text('${w.clinicCode} • ${w.clinicName}'),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) _loadClinicPresets(v);
            },
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Adult & Child Default 2D Atlas Modes',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _adultMode,
                          decoration: const InputDecoration(
                            labelText: 'Adult default atlas',
                          ),
                          items: AtlasMode.values
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m.key,
                                  child: Text(m.label),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _adultMode = v ?? 'front'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _childMode,
                          decoration: const InputDecoration(
                            labelText: 'Child default atlas',
                          ),
                          items: AtlasMode.values
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m.key,
                                  child: Text(m.label),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _childMode = v ?? 'child_body'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 240),
                            child: BodyMapWidget(
                              side: _adultMode,
                              skinType: 'III',
                              pins: const [],
                              selectedPinIndex: null,
                              draftX: null,
                              draftY: null,
                              onTapSkin: (_, __, ___) {},
                              onSelectPin: (_) {},
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 240),
                            child: BodyMapWidget(
                              side: _childMode,
                              skinType: 'III',
                              pins: const [],
                              selectedPinIndex: null,
                              draftX: null,
                              draftY: null,
                              onTapSkin: (_, __, ___) {},
                              onSelectPin: (_) {},
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _busy ? null : _saveAtlasDefaults,
                    child: const Text('Save atlas defaults'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedButton<String>(
                    segments: ['Diagnosis', 'Procedures', 'Medicines']
                        .map((c) => ButtonSegment(value: c, label: Text(c)))
                        .toList(),
                    selected: {_category},
                    onSelectionChanged: (s) => setState(() {
                      _category = s.first;
                      _validation = null;
                    }),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _csvCtrl,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: _category == 'Procedures'
                          ? 'Paste CSV (code,name,feeRupees)'
                          : 'Paste CSV (code,name[,form])',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _validateCsv,
                        child: const Text('Validate CSV'),
                      ),
                      ElevatedButton(
                        onPressed: _busy ? null : _publishPresets,
                        child: const Text('Publish configuration'),
                      ),
                    ],
                  ),
                  if (_validation != null &&
                      _validation!.errors.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ..._validation!.errors.map(
                      (e) => Text(e, style: const TextStyle(color: Colors.red)),
                    ),
                  ],
                  const Divider(height: 24),
                  Text(
                    'Active $_category presets (${activeForCat.length})',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  ...activeForCat.map(
                    (p) => ListTile(
                      dense: true,
                      title: Text('${p.code} • ${p.name} (v${p.version})'),
                      trailing: p.defaultFeePaise > 0
                          ? Text('₹${p.defaultFeePaise ~/ 100}')
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
