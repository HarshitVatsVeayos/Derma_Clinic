// File: lib/features/consultation/presentation/cards/consultation_followup_card.dart
// Purpose: Card 5 of the single-page consultation — Follow-up date (date picker)
// + optional reason, or explicit "No follow-up planned" toggle.
// Used by: consultation_page.dart.
// Security note: Locked when Visit.isFinalised.

import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/single_line_field_row.dart';
import '../consultation_draft_provider.dart';

/// Card 5: Follow-up date picker & reason or explicit "No follow-up planned" choice.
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

  Future<void> _pickDate(BuildContext context) async {
    final nowIst = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    final firstDate = DateTime(nowIst.year, nowIst.month, nowIst.day);
    final initial = DateTime.tryParse(draft.followUpDate) ?? firstDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(firstDate) ? firstDate : initial,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    final m = picked.month.toString().padLeft(2, '0');
    final d = picked.day.toString().padLeft(2, '0');
    onDateChanged('${picked.year}-$m-$d');
  }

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
                  Icon(
                    Icons.check_circle,
                    color: VeayosColors.accentText(context),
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
                    minWidth: 180,
                    child: TextFormField(
                      key: ValueKey(
                        'fud-${draft.visit?.id ?? 'new'}-${draft.followUpDate}',
                      ),
                      initialValue: draft.followUpDate,
                      readOnly: true,
                      enabled: !locked,
                      decoration: const InputDecoration(
                        labelText: 'Follow-up date',
                        hintText: 'Tap to pick date',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                      ),
                      onTap: locked ? null : () => _pickDate(context),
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
