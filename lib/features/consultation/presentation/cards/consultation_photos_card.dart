// File: lib/features/consultation/presentation/cards/consultation_photos_card.dart
// Purpose: Card 2 of the single-page consultation — Clinical Photos overview,
// showing attached photo count for the visit and navigating to /photos for capture,
// EXIF stripping, presigned S3 upload, and before/after comparison.
// Used by: consultation_page.dart.
// Security note: Photos require Photo consent and 5-minute presigned S3 URLs.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../photos/data/photo_repository.dart';

final visitPhotosProvider = FutureProvider.family<List<PhotoRecord>, String>((
  ref,
  patientId,
) {
  return ref.watch(photoRepositoryProvider).fetchPatientPhotos(patientId);
});

/// Card 2: Clinical photos attached to this patient/visit.
class ConsultationPhotosCard extends ConsumerWidget {
  const ConsultationPhotosCard({
    super.key,
    required this.patientId,
    this.visitId,
  });

  final String patientId;
  final String? visitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos =
        ref.watch(visitPhotosProvider(patientId)).valueOrNull ?? const [];
    final visitPhotos = visitId == null
        ? const <PhotoRecord>[]
        : photos.where((p) => p.visitId == visitId).toList();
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
            Text(
              hasPhotos
                  ? '${visitPhotos.length} clinical photo(s) attached to this visit (${photos.length} total for patient).'
                  : 'No clinical photos attached to this visit yet. Consent is verified on upload.',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => context.go('/photos'),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Capture / Upload / Compare Photos'),
                ),
                TextButton.icon(
                  onPressed: () =>
                      ref.invalidate(visitPhotosProvider(patientId)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
