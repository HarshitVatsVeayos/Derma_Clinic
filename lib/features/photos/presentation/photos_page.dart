// File: lib/features/photos/presentation/photos_page.dart
// Purpose: Clinical photos screen requiring server Photo consent, camera/file capture,
// EXIF/location removal & resizing, presigned S3 upload linked to visit/lesion,
// and side-by-side Before/After comparison.
// Used by: app_router.dart (/photos, Doctor & Assistant only).
// Security note: Consent is verified on the server; URLs expire in 5 minutes.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../consultation/presentation/consultation_page.dart';
import '../../patients/data/patient_repository.dart';
import '../../patients/presentation/patients_page.dart';
import '../data/photo_processor.dart';
import '../data/photo_repository.dart';

/// Clinical photos, consent, upload, and before/after comparison screen.
class PhotosPage extends ConsumerStatefulWidget {
  const PhotosPage({super.key, this.initialPatientId});
  final String? initialPatientId;

  @override
  ConsumerState<PhotosPage> createState() => _PhotosPageState();
}

class _PhotosPageState extends ConsumerState<PhotosPage> {
  final _picker = ImagePicker();
  String? _selectedPatientId;
  String? _selectedLesionId;
  String _category = 'Before';
  bool _busy = false;
  String? _statusMessage;
  List<PhotoRecord> _photos = [];
  String? _beforeUrl;

  @override
  void initState() {
    super.initState();
    _selectedPatientId = widget.initialPatientId;
  }

  String? _afterUrl;

  Future<void> _setConsent(bool granted) async {
    final pid = _selectedPatientId;
    if (pid == null) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      await ref
          .read(patientRepositoryProvider)
          .recordConsent(patientId: pid, type: 'Photo', granted: granted);
      setState(() {
        _statusMessage = granted
            ? 'Photo consent recorded on server.'
            : 'Photo consent withdrawn on server.';
        if (!granted) {
          _photos = [];
          _beforeUrl = null;
          _afterUrl = null;
        }
      });
      if (granted) await _loadPhotos(pid);
    } catch (e) {
      setState(
        () => _statusMessage = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadPhotos(String patientId) async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(photoRepositoryProvider);
      final list = await repo.fetchPatientPhotos(patientId);
      final before = list.where((p) => p.category == 'Before').lastOrNull;
      final after = list.where((p) => p.category == 'After').lastOrNull;
      final bUrl = before != null ? await repo.getViewUrl(before.id) : null;
      final aUrl = after != null ? await repo.getViewUrl(after.id) : null;
      if (mounted) {
        setState(() {
          _photos = list;
          _beforeUrl = bUrl;
          _afterUrl = aUrl;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _statusMessage = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    final pid = _selectedPatientId;
    if (pid == null) return;

    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      XFile? picked;
      try {
        picked = await _picker.pickImage(source: source);
      } catch (_) {
        if (source == ImageSource.camera) {
          picked = await _picker.pickImage(source: ImageSource.gallery);
        } else {
          rethrow;
        }
      }
      if (picked == null && source == ImageSource.camera) {
        picked = await _picker.pickImage(source: ImageSource.gallery);
      }
      if (picked == null) return;

      final rawBytes = await picked.readAsBytes();
      // Resize and strip all EXIF/GPS location metadata before uploading.
      final cleanJpeg = PhotoProcessor.stripMetadataAndResize(rawBytes);

      await ref
          .read(photoRepositoryProvider)
          .uploadPhoto(
            patientId: pid,
            lesionPinId: _selectedLesionId,
            category: _category,
            contentType: 'image/jpeg',
            bytes: cleanJpeg,
          );
      setState(
        () => _statusMessage =
            '$_category photo uploaded (location metadata stripped).',
      );
      await _loadPhotos(pid);
    } catch (e) {
      setState(
        () => _statusMessage = e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncPatients = ref.watch(patientsListProvider);

    return asyncPatients.when(
      loading: () =>
          const LoadingView(message: 'Loading patients for photos...'),
      error: (err, _) => ErrorView(
        message: err.toString().replaceFirst('Exception: ', ''),
        onRetry: () => ref.invalidate(patientsListProvider),
      ),
      data: (patients) {
        if (patients.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: EmptyView(
              message: 'No patients found. Register a patient first.',
            ),
          );
        }
        _selectedPatientId ??= patients.first.id;
        final current = patients.firstWhere(
          (p) => p.id == _selectedPatientId,
          orElse: () => patients.first,
        );
        final lesions =
            ref.watch(patientLesionsProvider(current.id)).valueOrNull ??
            const [];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Before and after photos',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const Text(
                      'Consent-gated • EXIF/GPS stripped • Resized JPEG • 5-min presigned URLs',
                    ),
                  ],
                ),
                if (widget.initialPatientId != null)
                  Chip(
                    avatar: const Icon(Icons.person_outline, size: 18),
                    label: Text(
                      '${current.name} (${current.patientCode})',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  )
                else
                  SizedBox(
                    width: 240,
                    child: DropdownButtonFormField<String>(
                      value: current.id,
                      decoration: const InputDecoration(labelText: 'Patient'),
                      items: patients
                          .map(
                            (p) => DropdownMenuItem(
                              value: p.id,
                              child: Text(p.name),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        setState(() {
                          _selectedPatientId = v;
                          _selectedLesionId = null;
                          _photos = [];
                          _beforeUrl = null;
                          _afterUrl = null;
                          _statusMessage = null;
                        });
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '1. Photo consent',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: VeayosColors.brandTeal,
                          ),
                          onPressed: _busy ? null : () => _setConsent(true),
                          child: const Text('Patient has given consent'),
                        ),
                        OutlinedButton(
                          onPressed: _busy ? null : () => _setConsent(false),
                          child: const Text('Withdraw consent'),
                        ),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _loadPhotos(current.id),
                          child: const Text('Load saved photos'),
                        ),
                      ],
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _statusMessage!,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '2. Upload photo',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: 140,
                          child: DropdownButtonFormField<String>(
                            value: _category,
                            decoration: const InputDecoration(
                              labelText: 'Type',
                            ),
                            items: ['Before', 'After', 'General']
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _category = v ?? 'Before'),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: DropdownButtonFormField<String?>(
                            value: _selectedLesionId,
                            decoration: const InputDecoration(
                              labelText: 'Link to lesion',
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('General / whole site'),
                              ),
                              ...lesions.map(
                                (l) => DropdownMenuItem<String?>(
                                  value: l.id,
                                  child: Text(
                                    '${l.lesionCode} (${l.zoneCode})',
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedLesionId = v),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _pickAndUpload(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Camera'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _pickAndUpload(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('File / Gallery'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '3. Before / After comparison (${_photos.length} saved)',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_beforeUrl == null && _afterUrl == null)
                      const EmptyView(
                        message: 'No Before/After photos loaded yet.',
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: _PhotoBox(label: 'Before', url: _beforeUrl),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _PhotoBox(label: 'After', url: _afterUrl),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PhotoBox extends StatelessWidget {
  const _PhotoBox({required this.label, required this.url});
  final String label;
  final String? url;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Container(
          height: 200,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: url == null
              ? const Center(child: Text('No photo'))
              : Image.network(url!, fit: BoxFit.cover, width: double.infinity),
        ),
      ],
    );
  }
}
