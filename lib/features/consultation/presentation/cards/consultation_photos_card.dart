// File: lib/features/consultation/presentation/cards/consultation_photos_card.dart
// Purpose: Card 2 of the single-page consultation — inline Clinical Photos workflow
// (Photo consent, Before/After/General upload via Camera or File with EXIF stripping,
// lesion linking, and live thumbnail grid) without leaving Consultation.
// Used by: consultation_page.dart.
// Security note: Consent is enforced on the server; view URLs expire in 5 minutes.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../patients/data/patient_repository.dart';
import '../../../photos/data/photo_processor.dart';
import '../../../photos/data/photo_repository.dart';
import '../../domain/consultation_models.dart';

final visitPhotosProvider = FutureProvider.family<List<PhotoRecord>, String>((
  ref,
  patientId,
) {
  return ref.watch(photoRepositoryProvider).fetchPatientPhotos(patientId);
});

/// Card 2: Inline clinical photo consent, multi-photo upload, and thumbnail grid.
class ConsultationPhotosCard extends ConsumerStatefulWidget {
  const ConsultationPhotosCard({
    super.key,
    required this.patientId,
    this.visitId,
    this.pins = const [],
    this.locked = false,
    this.onEnsureVisit,
  });

  final String patientId;
  final String? visitId;
  final List<LesionPin> pins;
  final bool locked;
  final Future<String?> Function()? onEnsureVisit;

  @override
  ConsumerState<ConsultationPhotosCard> createState() =>
      _ConsultationPhotosCardState();
}

class _ConsultationPhotosCardState
    extends ConsumerState<ConsultationPhotosCard> {
  final _picker = ImagePicker();
  final Map<String, String> _urlCache = {};
  String _category = 'Before';
  String? _lesionPinId;
  bool _busy = false;
  String? _statusMsg;

  Future<void> _grantConsent() async {
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    try {
      await ref
          .read(patientRepositoryProvider)
          .recordConsent(
            patientId: widget.patientId,
            type: 'Photo',
            granted: true,
          );
      if (mounted) {
        setState(() => _statusMsg = 'Photo consent recorded.');
      }
      ref.invalidate(visitPhotosProvider(widget.patientId));
    } catch (e) {
      if (mounted) {
        setState(
          () => _statusMsg = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    setState(() {
      _busy = true;
      _statusMsg = null;
    });
    try {
      XFile? picked;
      try {
        picked = await _picker.pickImage(source: source);
      } catch (_) {
        // Desktop/Web browsers may throw on ImageSource.camera; fall back to file picker.
        if (source == ImageSource.camera) {
          picked = await _picker.pickImage(source: ImageSource.gallery);
        } else {
          rethrow;
        }
      }
      if (picked == null && source == ImageSource.camera) {
        picked = await _picker.pickImage(source: ImageSource.gallery);
      }
      if (picked == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }

      // Ensure a draft Visit exists so the uploaded photo is tied to this visit.
      var vid = widget.visitId;
      if (vid == null && widget.onEnsureVisit != null) {
        vid = await widget.onEnsureVisit!();
      }

      final rawBytes = await picked.readAsBytes();
      final cleanJpeg = PhotoProcessor.stripMetadataAndResize(rawBytes);
      await ref
          .read(photoRepositoryProvider)
          .uploadPhoto(
            patientId: widget.patientId,
            visitId: vid,
            lesionPinId: _lesionPinId,
            category: _category,
            contentType: 'image/jpeg',
            bytes: cleanJpeg,
          );
      ref.invalidate(visitPhotosProvider(widget.patientId));
      if (mounted) {
        setState(
          () => _statusMsg =
              '$_category photo uploaded (EXIF/GPS stripped). Add more or continue.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _statusMsg = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _resolveUrl(String photoId) async {
    if (_urlCache.containsKey(photoId)) return _urlCache[photoId]!;
    final url = await ref.read(photoRepositoryProvider).getViewUrl(photoId);
    _urlCache[photoId] = url;
    return url;
  }

  @override
  Widget build(BuildContext context) {
    final asyncPhotos = ref.watch(visitPhotosProvider(widget.patientId));
    final allPhotos = asyncPhotos.valueOrNull ?? const <PhotoRecord>[];
    final visitPhotos = widget.visitId == null
        ? allPhotos
        : allPhotos.where((p) => p.visitId == widget.visitId).toList();
    final filteredPhotos = visitPhotos
        .where((p) => p.category == _category)
        .toList();
    final beforeCount = visitPhotos.where((p) => p.category == 'Before').length;
    final afterCount = visitPhotos.where((p) => p.category == 'After').length;
    final generalCount = visitPhotos
        .where((p) => p.category == 'General')
        .length;
    final hasPhotos = visitPhotos.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '2. Clinical Photos',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                if (hasPhotos)
                  const Icon(
                    Icons.check_circle,
                    color: VeayosColors.brandTeal,
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 135,
                  child: DropdownButtonFormField<String>(
                    value: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: ['Before', 'After', 'General']
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: widget.locked
                        ? null
                        : (v) => setState(() => _category = v ?? 'Before'),
                  ),
                ),
                SizedBox(
                  width: 215,
                  child: DropdownButtonFormField<String?>(
                    value: widget.pins.any((p) => p.id == _lesionPinId)
                        ? _lesionPinId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Link to lesion',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('General / whole site'),
                      ),
                      ...widget.pins.map(
                        (p) => DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text('${p.lesionCode} (${p.zoneCode})'),
                        ),
                      ),
                    ],
                    onChanged: widget.locked
                        ? null
                        : (v) => setState(() => _lesionPinId = v),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: (_busy || widget.locked)
                      ? null
                      : () => _pickAndUpload(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Camera'),
                ),
                OutlinedButton.icon(
                  onPressed: (_busy || widget.locked)
                      ? null
                      : () => _pickAndUpload(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('File / Gallery'),
                ),
                TextButton(
                  onPressed: _busy ? null : _grantConsent,
                  child: const Text('Grant Photo Consent'),
                ),
                TextButton.icon(
                  onPressed: () =>
                      context.go('/photos?patientId=${widget.patientId}'),
                  icon: const Icon(Icons.compare_outlined),
                  label: const Text('Full Compare'),
                ),
              ],
            ),
            if (_statusMsg != null) ...[
              const SizedBox(height: 8),
              Text(
                _statusMsg!,
                style: TextStyle(
                  color:
                      _statusMsg!.contains('Consent') ||
                          _statusMsg!.contains('Error')
                      ? VeayosColors.kpiCoral
                      : VeayosColors.accentText(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (filteredPhotos.isEmpty)
              Text(
                'No $_category photos attached to this visit yet (Before: $beforeCount • After: $afterCount • General: $generalCount).',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else ...[
              Text(
                'Showing $_category photos (${filteredPhotos.length}) • Before: $beforeCount • After: $afterCount • General: $generalCount',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: filteredPhotos.map((p) {
                  return SizedBox(
                    width: 132,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 132,
                            height: 100,
                            child: FutureBuilder<String>(
                              future: _resolveUrl(p.id),
                              builder: (ctx, snap) {
                                if (!snap.hasData) {
                                  return const Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  );
                                }
                                return Image.network(
                                  snap.data!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Center(
                                    child: Icon(Icons.broken_image_outlined),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${p.category} • ${p.capturedDate}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
