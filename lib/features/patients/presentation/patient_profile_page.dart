// File: lib/features/patients/presentation/patient_profile_page.dart
// Purpose: Patient profile view showing Visit Timeline, Lesion Pins, Clinical Photos,
// and Financial Ledger (integer paise) scoped by the caller's Cognito role.
// Used by: app_router.dart (/patients/:id).
// Security note: Reception and Billing never see clinical visits, pins, or photos.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../consultation/data/consultation_repository.dart';
import '../../consultation/domain/consultation_models.dart';
import '../../photos/data/photo_repository.dart';
import '../../records/data/billing_repository.dart';
import '../../records/domain/billing_models.dart';
import 'patients_page.dart';

final _timelineProvider =
    FutureProvider.family<({List<Visit> visits, List<LesionPin> pins}), String>(
      (ref, pid) {
        return ref
            .watch(consultationRepositoryProvider)
            .fetchPatientTimeline(pid);
      },
    );

final _ledgerProvider = FutureProvider.family<PatientLedger, String>((
  ref,
  pid,
) {
  return ref.watch(billingRepositoryProvider).fetchPatientLedger(pid);
});

final _photosMetaProvider = FutureProvider.family<List<PhotoRecord>, String>((
  ref,
  pid,
) {
  return ref.watch(photoRepositoryProvider).fetchPatientPhotos(pid);
});

/// Patient profile screen with Timeline, Pins, Photos, and Ledger.
class PatientProfilePage extends ConsumerWidget {
  const PatientProfilePage({super.key, required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(authControllerProvider).user?.role;
    final patients = ref.watch(patientsListProvider).valueOrNull ?? const [];
    final patient = patients.where((p) => p.id == patientId).firstOrNull;
    final isClinical = role == StaffRole.doctor || role == StaffRole.assistant;
    final canSeeLedger =
        role == StaffRole.doctor ||
        role == StaffRole.reception ||
        role == StaffRole.billing;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          patient != null
              ? '${patient.name} (${patient.patientCode})'
              : 'Patient Profile',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (patient != null)
          Text(
            patient.age != null
                ? 'Age: ${patient.ageAtLastVisitLabel} • ${patient.sex ?? ''} • Skin ${patient.fitzpatrickSkinType ?? '-'} • Allergies: ${patient.allergies ?? 'None'}${patient.address.isNotEmpty ? ' • ${patient.address}' : ''}'
                : 'Mobile: ${patient.phone}',
          ),
        const SizedBox(height: 14),
        if (isClinical) ...[
          _ClinicalSection(patientId: patientId),
          const SizedBox(height: 14),
          _PhotosSection(patientId: patientId),
          const SizedBox(height: 14),
        ],
        if (canSeeLedger) _LedgerSection(patientId: patientId),
      ],
    );
  }
}

class _ClinicalSection extends ConsumerWidget {
  const _ClinicalSection({required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_timelineProvider(patientId));
    return async.when(
      loading: () =>
          const LoadingView(message: 'Loading clinical timeline and pins...'),
      error: (err, _) => ErrorView(
        message: err.toString().replaceFirst('Exception: ', ''),
        onRetry: () => ref.invalidate(_timelineProvider(patientId)),
      ),
      data: (data) => Column(
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Visit timeline (${data.visits.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (data.visits.isEmpty)
                    const Text('No visits recorded yet.')
                  else
                    ...data.visits.map(
                      (v) => ListTile(
                        dense: true,
                        leading: Icon(
                          v.isFinalised ? Icons.lock_outline : Icons.edit_note,
                          color: v.isFinalised
                              ? VeayosColors.brandTeal
                              : Colors.orange,
                        ),
                        title: Text(
                          '${v.visitDate}: ${v.diagnosis.isEmpty ? '(Draft)' : v.diagnosis}',
                        ),
                        subtitle: Text(
                          'Status: ${v.status} • Follow-up: ${v.followUpDate.isEmpty ? '-' : v.followUpDate}',
                        ),
                      ),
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
                  Text(
                    'Lesion pins (${data.pins.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (data.pins.isEmpty)
                    const Text('No lesion pins recorded yet.')
                  else
                    ...data.pins.map(
                      (p) => ListTile(
                        dense: true,
                        title: Text(
                          '${p.lesionCode} • ${p.zoneCode} (${p.side})',
                        ),
                        subtitle: Text(
                          '${p.lesionType} • ${p.severity} • ${p.symptom}',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotosSection extends ConsumerWidget {
  const _PhotosSection({required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_photosMetaProvider(patientId));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Clinical photos',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            async.when(
              loading: () =>
                  const Text('Checking consent and loading photos...'),
              error: (err, _) =>
                  Text(err.toString().replaceFirst('Exception: ', '')),
              data: (photos) => photos.isEmpty
                  ? const Text('No saved photos yet.')
                  : Column(
                      children: photos
                          .map(
                            (ph) => ListTile(
                              dense: true,
                              leading: const Icon(Icons.photo_outlined),
                              title: Text(
                                '${ph.category} photo • ${ph.capturedDate}',
                              ),
                              subtitle: Text(
                                ph.lesionPinId != null
                                    ? 'Linked to lesion'
                                    : 'General',
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LedgerSection extends ConsumerWidget {
  const _LedgerSection({required this.patientId});
  final String patientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_ledgerProvider(patientId));
    return async.when(
      loading: () => const LoadingView(message: 'Loading patient ledger...'),
      error: (err, _) => ErrorView(
        message: err.toString().replaceFirst('Exception: ', ''),
        onRetry: () => ref.invalidate(_ledgerProvider(patientId)),
      ),
      data: (ledger) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Financial ledger',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Billed: ${formatPaise(ledger.totalBilledPaise)} • '
                'Net paid: ${formatPaise(ledger.netPaidPaise)} • '
                'Balance due: ${formatPaise(ledger.balancePaise)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const Divider(height: 20),
              if (ledger.bills.isEmpty && ledger.payments.isEmpty)
                const Text('No financial entries yet.')
              else ...[
                ...ledger.bills.map(
                  (b) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.receipt_outlined),
                    title: Text('${b.billType}: ${b.itemDescription}'),
                    subtitle: Text(
                      'Status: ${b.status} • Balance: ${formatPaise(b.balancePaise)}',
                    ),
                    trailing: Text(
                      formatPaise(b.amountPaise),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                ...ledger.payments.map(
                  (p) => ListTile(
                    dense: true,
                    leading: Icon(
                      p.isRefund ? Icons.undo : Icons.payments_outlined,
                      color: p.isRefund
                          ? VeayosColors.kpiCoral
                          : VeayosColors.brandTeal,
                    ),
                    title: Text('${p.receiptCode} (${p.mode})'),
                    subtitle: Text(p.paidAt.split('T').first),
                    trailing: Text(
                      formatPaise(p.amountPaise),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: p.isRefund
                            ? VeayosColors.kpiCoral
                            : VeayosColors.brandTeal,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
