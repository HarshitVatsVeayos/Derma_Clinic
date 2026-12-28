// File: lib/features/records/presentation/print_rx_page.dart
// Purpose: Printable prescription view for Doctor and Reception on Finalised visits
// via the dedicated `getPrintablePrescription` server query.
// Used by: app_router.dart (/print-rx).
// Security note: Reception can only view Finalised visits; Billing has no access.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../consultation/data/consultation_repository.dart';
import '../../consultation/domain/consultation_models.dart';
import '../data/pdf_generator.dart';

/// Fetches a printable prescription by [visitId] from the server.
final printableRxProvider =
    FutureProvider.family<PrintablePrescription, String>((ref, visitId) {
      return ref
          .watch(consultationRepositoryProvider)
          .getPrintablePrescription(visitId);
    });

/// Printable prescription screen.
class PrintRxPage extends ConsumerStatefulWidget {
  const PrintRxPage({super.key, this.initialVisitId});
  final String? initialVisitId;

  @override
  ConsumerState<PrintRxPage> createState() => _PrintRxPageState();
}

class _PrintRxPageState extends ConsumerState<PrintRxPage> {
  final _visitIdCtrl = TextEditingController();
  String? _activeVisitId;

  @override
  void initState() {
    super.initState();
    _activeVisitId = widget.initialVisitId;
    if (_activeVisitId != null) _visitIdCtrl.text = _activeVisitId!;
  }

  @override
  void dispose() {
    _visitIdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Print prescription',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const Text(
          'Finalised visits only • Every view is recorded in AuditLog',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _visitIdCtrl,
                decoration: const InputDecoration(
                  labelText: 'Finalised Visit ID',
                ),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton(
              onPressed: () {
                final id = _visitIdCtrl.text.trim();
                if (id.isNotEmpty) setState(() => _activeVisitId = id);
              },
              child: const Text('Load Rx'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_activeVisitId == null || _activeVisitId!.isEmpty)
          const EmptyView(
            message:
                'Enter a finalised Visit ID to view and print its prescription.',
          )
        else
          ref
              .watch(printableRxProvider(_activeVisitId!))
              .when(
                loading: () => const LoadingView(
                  message: 'Loading finalised prescription...',
                ),
                error: (err, _) => ErrorView(
                  message: err.toString().replaceFirst('Exception: ', ''),
                  onRetry: () =>
                      ref.invalidate(printableRxProvider(_activeVisitId!)),
                ),
                data: (rx) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rx.clinicName,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${rx.doctorName} (${rx.doctorQualification}) • Reg: ${rx.doctorRegistrationNo}',
                        ),
                        Text(rx.clinicAddress),
                        const Divider(height: 24),
                        Text(
                          'Patient: ${rx.patientName}, ${rx.patientAge} ${rx.patientSex} • Allergies: ${rx.patientAllergies}',
                        ),
                        Text('Date: ${rx.visitDate}'),
                        const SizedBox(height: 10),
                        Text(
                          'Diagnosis: ${rx.diagnosis}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Medicines:',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (rx.medicines.isEmpty)
                          const Text('None prescribed.')
                        else
                          ...rx.medicines.map(
                            (m) =>
                                Text('• ${m.medicine} — ${m.doseAndDuration}'),
                          ),
                        const SizedBox(height: 10),
                        Text(
                          'Follow-up: ${rx.followUpDate.isEmpty ? 'Not planned' : rx.followUpDate}',
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: VeayosColors.brandTeal,
                          ),
                          onPressed: () async {
                            final bytes =
                                await PdfGenerator.buildPrescriptionPdf(rx);
                            await PdfGenerator.printOrSave(
                              bytes,
                              'veayos-prescription.pdf',
                            );
                          },
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('Print / Save Prescription PDF'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ],
    );
  }
}
