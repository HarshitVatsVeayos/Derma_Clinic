// File: lib/features/photos/presentation/photos_page.dart
// Purpose: Clinical Before/After photos screen with Photo Consent gate,
// loading, empty, error, and offline states (Doctor & Assistant only).
// Used by: app_router.dart (/photos).
// Security note: Consent is recorded & verified on the server before any upload/view.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../patients/data/patient_repository.dart';
import '../../patients/presentation/patients_page.dart';

/// Clinical photos & consent screen.
class PhotosPage extends ConsumerStatefulWidget {
  const PhotosPage({super.key});

  @override
  ConsumerState<PhotosPage> createState() => _PhotosPageState();
}

class _PhotosPageState extends ConsumerState<PhotosPage> {
  String? _selectedPatientId;
  bool _busy = false;
  String? _statusMessage;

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
            ? 'Photo consent recorded on server. Ready for JPEG/PNG (< 5 MB) upload.'
            : 'Photo consent withdrawn on server.';
      });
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
          const LoadingView(message: 'Loading patients for photo consent...'),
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
                      'Private S3 storage • 5-minute presigned URLs • JPEG/PNG < 5 MB',
                    ),
                  ],
                ),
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
                    onChanged: (v) => setState(() {
                      _selectedPatientId = v;
                      _statusMessage = null;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Photo consent',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Server requires active Photo consent before issuing any S3 upload or view URL.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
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
                      ],
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _statusMessage!,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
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
