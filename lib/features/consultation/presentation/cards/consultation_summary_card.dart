// File: lib/features/consultation/presentation/cards/consultation_summary_card.dart
// Purpose: Card 6 of the single-page consultation — Visit Summary, frozen clinic/doctor
// snapshot preview, Finalise action, v2+ Amendment trigger, and Print Rx button.
// Used by: consultation_page.dart.
// Security note: Only Doctor can finalise or create v2+ amendments.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../patients/domain/patient.dart';
import '../consultation_draft_provider.dart';

/// Card 6: Live visit summary, finalisation, v2+ amendment, and Print Rx actions.
class ConsultationSummaryCard extends StatelessWidget {
  const ConsultationSummaryCard({
    super.key,
    required this.patient,
    required this.draft,
    required this.busy,
    required this.onFinalise,
    required this.onCreateAmendment,
  });

  final Patient patient;
  final ConsultationDraft draft;
  final bool busy;
  final VoidCallback onFinalise;
  final VoidCallback onCreateAmendment;

  @override
  Widget build(BuildContext context) {
    final v = draft.visit;
    final isFinalised = v?.isFinalised == true;
    final medCount = draft.medicines
        .where((m) => m.medicine.trim().isNotEmpty)
        .length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '6. Visit Summary & Finalise',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                if (isFinalised)
                  const Icon(
                    Icons.check_circle,
                    color: VeayosColors.brandTeal,
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Patient: ${patient.name} (${patient.patientCode}) • Age: ${patient.ageAtLastVisitLabel}',
            ),
            Text(
              'Diagnosis: ${draft.diagnosis.trim().isEmpty ? 'Missing (required)' : draft.diagnosis.trim()}',
            ),
            Text('Lesion pins: ${draft.pins.length}'),
            Text(
              draft.noMedicines
                  ? 'Medicines: No medicines this visit'
                  : 'Medicines: $medCount item(s)',
            ),
            Text(
              draft.noFollowUp
                  ? 'Follow-up: No follow-up planned'
                  : 'Follow-up: ${draft.followUpDate.trim().isEmpty ? 'Not set' : draft.followUpDate}',
            ),
            if (isFinalised && v != null) ...[
              const SizedBox(height: 8),
              Text(
                'Frozen snapshot: ${v.clinicNameSnapshot} • ${v.doctorDisplayNameSnapshot} (${v.registrationNumberSnapshot}) • v${v.version}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (!isFinalised)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: VeayosColors.brandTeal,
                    ),
                    onPressed: busy ? null : onFinalise,
                    icon: const Icon(Icons.verified_outlined),
                    label: const Text('Review and finalise'),
                  ),
                if (isFinalised && v != null) ...[
                  ElevatedButton.icon(
                    onPressed: () => context.go('/print-rx?visitId=${v.id}'),
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('Print Rx'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : onCreateAmendment,
                    icon: const Icon(Icons.edit_note_outlined),
                    label: Text('Create v${v.version + 1} amendment'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
