// File: lib/features/letterhead/presentation/letterhead_page.dart
// Purpose: Doctor-only Letterhead Studio — upload PNG/JPG (<= 5 MB), edit A4
// LetterheadLayoutSpec margins, preview side-by-side & opacity overlay, and approve.
// Used by: app_router.dart (/my-settings/letterhead, Doctor only).
// Security note: Only Doctor can upload, edit layout, or approve templates.

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/single_line_field_row.dart';
import '../../../core/widgets/state_views.dart';
import '../data/letterhead_repository.dart';
import '../domain/letterhead_models.dart';

final letterheadTemplatesProvider = FutureProvider<List<LetterheadTemplate>>((
  ref,
) {
  return ref.watch(letterheadRepositoryProvider).listTemplates();
});

/// Doctor-only letterhead upload, A4 layout comparison, and approval screen.
class LetterheadPage extends ConsumerStatefulWidget {
  const LetterheadPage({super.key});

  @override
  ConsumerState<LetterheadPage> createState() => _LetterheadPageState();
}

class _LetterheadPageState extends ConsumerState<LetterheadPage> {
  final _headerCtrl = TextEditingController(text: '32');
  final _footerCtrl = TextEditingController(text: '18');
  final _leftCtrl = TextEditingController(text: '14');
  final _rightCtrl = TextEditingController(text: '14');
  bool _busy = false;
  String? _loadedId;
  double _previewOpacity = 0.45;

  @override
  void dispose() {
    _headerCtrl.dispose();
    _footerCtrl.dispose();
    _leftCtrl.dispose();
    _rightCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadLetterhead() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      _msg('Letterhead image must be 5 MB or smaller.');
      return;
    }
    final isPng = file.name.toLowerCase().endsWith('.png');
    setState(() => _busy = true);
    try {
      await ref
          .read(letterheadRepositoryProvider)
          .uploadAndCreateTemplate(
            bytes: bytes,
            contentType: isPng ? 'image/png' : 'image/jpeg',
          );
      ref.invalidate(letterheadTemplatesProvider);
      _msg('Uploaded new letterhead version (awaiting approval).');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  LetterheadLayoutSpec _currentSpecFromFields() {
    return LetterheadLayoutSpec(
      headerHeightMm: double.tryParse(_headerCtrl.text.trim()) ?? 32,
      footerHeightMm: double.tryParse(_footerCtrl.text.trim()) ?? 18,
      marginLeftMm: double.tryParse(_leftCtrl.text.trim()) ?? 14,
      marginRightMm: double.tryParse(_rightCtrl.text.trim()) ?? 14,
      previewOpacity: _previewOpacity,
    );
  }

  Future<void> _saveLayout(LetterheadTemplate t) async {
    final spec = _currentSpecFromFields();
    setState(() => _busy = true);
    try {
      await ref.read(letterheadRepositoryProvider).updateLayout(t.id, spec);
      ref.invalidate(letterheadTemplatesProvider);
      _msg('A4 layout margins saved.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve(LetterheadTemplate t) async {
    setState(() => _busy = true);
    try {
      await ref.read(letterheadRepositoryProvider).approveTemplate(t.id);
      ref.invalidate(letterheadTemplatesProvider);
      _msg('Letterhead v${t.version} approved as active template.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openPreviewDialog(
    LetterheadTemplate t, {
    LetterheadLayoutSpec? liveSpec,
  }) {
    final isCurrent = liveSpec != null || t.id == _loadedId;
    final initialOpacity = isCurrent
        ? _previewOpacity
        : t.layoutSpec.previewOpacity;
    showDialog<void>(
      context: context,
      builder: (_) => _A4PreviewComparisonDialog(
        template: t,
        overrideSpec: liveSpec,
        initialOpacity: initialOpacity,
        onOpacityChanged: isCurrent
            ? (v) => setState(() => _previewOpacity = v)
            : null,
      ),
    );
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final asyncList = ref.watch(letterheadTemplatesProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Clinic Letterhead & A4 Layout',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'Upload PNG/JPG (<= 5 MB), adjust A4 margins, preview overlay & approve',
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _busy ? null : _uploadLetterhead,
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('Upload letterhead'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        asyncList.when(
          loading: () =>
              const LoadingView(message: 'Loading letterhead versions...'),
          error: (err, _) => ErrorView(
            message: err.toString().replaceFirst('Exception: ', ''),
            onRetry: () => ref.invalidate(letterheadTemplatesProvider),
          ),
          data: (templates) {
            if (templates.isEmpty) {
              return const EmptyView(
                message:
                    'No letterhead uploaded yet. Upload a PNG/JPG to configure A4 margins.',
              );
            }
            final active = templates.first;
            if (_loadedId != active.id) {
              _loadedId = active.id;
              _previewOpacity = active.layoutSpec.previewOpacity.clamp(
                0.0,
                1.0,
              );
              _headerCtrl.text = active.layoutSpec.headerHeightMm
                  .toStringAsFixed(0);
              _footerCtrl.text = active.layoutSpec.footerHeightMm
                  .toStringAsFixed(0);
              _leftCtrl.text = active.layoutSpec.marginLeftMm.toStringAsFixed(
                0,
              );
              _rightCtrl.text = active.layoutSpec.marginRightMm.toStringAsFixed(
                0,
              );
            }

            return Column(
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'A4 Safe Writing Area (v${active.version})',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Step 1: Adjust mm below  •  Step 2: Save A4 margins  •  Step 3: Approve template',
                        ),
                        const SizedBox(height: 10),
                        SingleLineFieldRow(
                          items: [
                            LineFieldItem(
                              minWidth: 120,
                              child: TextField(
                                controller: _headerCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Header mm',
                                ),
                              ),
                            ),
                            LineFieldItem(
                              minWidth: 120,
                              child: TextField(
                                controller: _footerCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Footer mm',
                                ),
                              ),
                            ),
                            LineFieldItem(
                              minWidth: 120,
                              child: TextField(
                                controller: _leftCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Left mm',
                                ),
                              ),
                            ),
                            LineFieldItem(
                              minWidth: 120,
                              child: TextField(
                                controller: _rightCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Right mm',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          children: [
                            OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _saveLayout(active),
                              child: const Text('Save A4 margins'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _openPreviewDialog(
                                active,
                                liveSpec: _currentSpecFromFields(),
                              ),
                              icon: const Icon(Icons.compare_outlined),
                              label: const Text('A4 Preview Comparison'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Column(
                    children: templates.map((t) {
                      return ListTile(
                        leading: Icon(
                          t.isApproved ? Icons.verified : Icons.history,
                          color: t.isApproved ? VeayosColors.brandTeal : null,
                        ),
                        title: Text('Version v${t.version} (${t.status})'),
                        subtitle: Text(
                          'Header ${t.layoutSpec.headerHeightMm.toInt()}mm • Footer ${t.layoutSpec.footerHeightMm.toInt()}mm',
                        ),
                        trailing: Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: () => _openPreviewDialog(t),
                              child: const Text('Preview'),
                            ),
                            if (!t.isApproved)
                              ElevatedButton(
                                onPressed: _busy ? null : () => _approve(t),
                                child: const Text('Approve template'),
                              ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _A4PreviewComparisonDialog extends StatefulWidget {
  const _A4PreviewComparisonDialog({
    required this.template,
    this.overrideSpec,
    this.initialOpacity = 0.45,
    this.onOpacityChanged,
  });
  final LetterheadTemplate template;
  final LetterheadLayoutSpec? overrideSpec;
  final double initialOpacity;
  final ValueChanged<double>? onOpacityChanged;

  @override
  State<_A4PreviewComparisonDialog> createState() =>
      _A4PreviewComparisonDialogState();
}

class _A4PreviewComparisonDialogState
    extends State<_A4PreviewComparisonDialog> {
  late double _opacity;
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _opacity = widget.initialOpacity.clamp(0.0, 1.0);
    _load();
  }

  Future<void> _load() async {
    final url = widget.template.viewUrl;
    if (url == null || url.isEmpty) return;
    final res = await http.get(Uri.parse(url));
    if (mounted && res.statusCode >= 200 && res.statusCode < 300) {
      setState(() => _bytes = res.bodyBytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.overrideSpec ?? widget.template.layoutSpec;
    return AlertDialog(
      title: Text('A4 Overlay Preview — v${widget.template.version}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Overlay opacity: ${(_opacity * 100).round()}%'),
            Slider(
              value: _opacity,
              onChanged: (v) {
                setState(() => _opacity = v);
                widget.onOpacityChanged?.call(v);
              },
            ),
            AspectRatio(
              aspectRatio: 210 / 297,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final pxPerMm = constraints.maxWidth / 210.0;
                  return Container(
                    color: Colors.white,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (widget.template.viewUrl != null)
                          Opacity(
                            opacity: _opacity,
                            child: _bytes != null
                                ? Image.memory(_bytes!, fit: BoxFit.contain)
                                : Image.network(
                                    widget.template.viewUrl!,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => const Center(
                                      child: Text('Preview unavailable'),
                                    ),
                                  ),
                          ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            spec.marginLeftMm * pxPerMm,
                            (spec.marginTopMm + spec.headerHeightMm) * pxPerMm,
                            spec.marginRightMm * pxPerMm,
                            (spec.marginBottomMm + spec.footerHeightMm) *
                                pxPerMm,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: VeayosColors.brandTeal,
                                width: 1.2,
                              ),
                            ),
                            padding: const EdgeInsets.all(8),
                            child: const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'SAFE WRITING AREA',
                                  style: TextStyle(
                                    color: VeayosColors.brandTealDeep,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                  ),
                                ),
                                SizedBox(height: 6),
                                Text(
                                  'Patient: Sample Patient, 28 F\nDiagnosis: Acne vulgaris\nRx: Adapalene 0.1% gel — Nightly',
                                  style: TextStyle(
                                    color: VeayosColors.lightText,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
