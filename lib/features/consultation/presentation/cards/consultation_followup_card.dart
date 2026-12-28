// File: lib/features/consultation/presentation/cards/consultation_followup_card.dart
// Purpose: Card 5 of the single-page consultation — Follow-up date + optional reason,
// or explicit "No follow-up planned" toggle.
// Used by: consultation_page.dart.
// Security note: Locked when Visit.isFinalised.

import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/single_line_field_row.dart';
import '../consultation_draft_provider.dart';

/// Card 5: Follow-up date & reason or explicit "No follow-up planned" choice.
class ConsultationFollowUpCard extends StatelessWidget {
  const ConsultationFollowUpCard({
    super.key,
    required this.draft,
    required this.locked,
    required this.onNoFollowUpChanged,
    required this.onDateChanged,
    required this.onReasonChanged,
  });

  final ConsultationDraft draft;
  final bool locked;
  final ValueChanged<bool> onNoFollowUpChanged;
  final ValueChanged<String> onDateChanged;
  final ValueChanged<String> onReasonChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '5. Follow-up',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                if (draft.hasFollowUpTick)
                  const Icon(
                    Icons.check_circle,
                    color: VeayosColors.brandTeal,
                    size: 20,
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('No follow-up planned'),
              value: draft.noFollowUp,
              onChanged: locked ? null : onNoFollowUpChanged,
            ),
            if (!draft.noFollowUp)
              SingleLineFieldRow(
                items: [
                  LineFieldItem(
                    flex: 1,
                    minWidth: 160,
                    child: TextFormField(
                      key: ValueKey('fud-${draft.visit?.id ?? 'new'}'),
                      initialValue: draft.followUpDate,
                      enabled: !locked,
                      decoration: const InputDecoration(
                        labelText: 'Follow-up date (YYYY-MM-DD)',
                      ),
                      onChanged: onDateChanged,
                    ),
                  ),
                  LineFieldItem(
                    flex: 2,
                    minWidth: 220,
                    child: TextFormField(
                      key: ValueKey('fur-${draft.visit?.id ?? 'new'}'),
                      initialValue: draft.followUpReason,
                      enabled: !locked,
                      decoration: const InputDecoration(
                        labelText: 'Follow-up reason (optional)',
                      ),
                      onChanged: onReasonChanged,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
