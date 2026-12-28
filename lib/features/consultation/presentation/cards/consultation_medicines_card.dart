// File: lib/features/consultation/presentation/cards/consultation_medicines_card.dart
// Purpose: Card 4 of the single-page consultation — Structured Medicines using
// SingleLineFieldRow (doseAmount, doseUnit, timesPerDay, timing, durationDays),
// plain-language preview, and explicit "No medicines this visit" choice.
// Used by: consultation_page.dart.
// Security note: Locked when Visit.isFinalised.

import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/single_line_field_row.dart';
import '../../domain/consultation_models.dart';
import '../consultation_draft_provider.dart';

/// Card 4: Structured medicines list and explicit "No medicines this visit" toggle.
class ConsultationMedicinesCard extends StatelessWidget {
  const ConsultationMedicinesCard({
    super.key,
    required this.draft,
    required this.locked,
    required this.onNoMedicinesChanged,
    required this.onUpdateMedicine,
    required this.onAddMedicine,
    required this.onRemoveMedicine,
  });

  final ConsultationDraft draft;
  final bool locked;
  final ValueChanged<bool> onNoMedicinesChanged;
  final void Function(int index, RxMedicine updated) onUpdateMedicine;
  final VoidCallback onAddMedicine;
  final ValueChanged<int> onRemoveMedicine;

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
                  '4. Medicines',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                if (draft.hasMedicinesTick)
                  const Icon(
                    Icons.check_circle,
                    color: VeayosColors.brandTeal,
                    size: 20,
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('No medicines this visit'),
              value: draft.noMedicines,
              onChanged: locked ? null : onNoMedicinesChanged,
            ),
            if (!draft.noMedicines) ...[
              for (int i = 0; i < draft.medicines.length; i++) ...[
                _MedicineRowEditor(
                  key: ValueKey('med-${draft.visit?.id ?? 'new'}-$i'),
                  item: draft.medicines[i],
                  locked: locked,
                  canRemove: draft.medicines.length > 1,
                  onChanged: (u) => onUpdateMedicine(i, u),
                  onRemove: () => onRemoveMedicine(i),
                ),
                const SizedBox(height: 10),
              ],
              if (!locked)
                OutlinedButton.icon(
                  onPressed: onAddMedicine,
                  icon: const Icon(Icons.add),
                  label: const Text('Add another medicine'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MedicineRowEditor extends StatelessWidget {
  const _MedicineRowEditor({
    super.key,
    required this.item,
    required this.locked,
    required this.canRemove,
    required this.onChanged,
    required this.onRemove,
  });

  final RxMedicine item;
  final bool locked;
  final bool canRemove;
  final ValueChanged<RxMedicine> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleLineFieldRow(
            items: [
              LineFieldItem(
                flex: 3,
                minWidth: 200,
                child: TextFormField(
                  initialValue: item.medicine,
                  enabled: !locked,
                  decoration: const InputDecoration(labelText: 'Medicine name'),
                  onChanged: (v) => onChanged(
                    item.copyWith(medicine: v, doseAndDuration: ''),
                  ),
                ),
              ),
              LineFieldItem(
                flex: 1,
                minWidth: 85,
                child: TextFormField(
                  initialValue: item.doseAmount,
                  enabled: !locked,
                  decoration: const InputDecoration(labelText: 'Dose'),
                  onChanged: (v) => onChanged(
                    item.copyWith(doseAmount: v, doseAndDuration: ''),
                  ),
                ),
              ),
              LineFieldItem(
                flex: 1,
                minWidth: 165,
                child: DropdownButtonFormField<String>(
                  value:
                      const [
                        'Application',
                        'Tablet',
                        'Capsule',
                        'Drops',
                        'ml',
                      ].contains(item.doseUnit)
                      ? item.doseUnit
                      : null,
                  isExpanded: true,
                  hint: const Text('Unit'),
                  decoration: const InputDecoration(labelText: 'Unit'),
                  items: ['Application', 'Tablet', 'Capsule', 'Drops', 'ml']
                      .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                      .toList(),
                  onChanged: locked
                      ? null
                      : (v) => onChanged(
                          item.copyWith(
                            doseUnit: v ?? 'Application',
                            doseAndDuration: '',
                          ),
                        ),
                ),
              ),
              LineFieldItem(
                flex: 1,
                minWidth: 85,
                child: TextFormField(
                  initialValue: item.timesPerDay,
                  enabled: !locked,
                  decoration: const InputDecoration(labelText: 'Times/day'),
                  onChanged: (v) => onChanged(
                    item.copyWith(timesPerDay: v, doseAndDuration: ''),
                  ),
                ),
              ),
              LineFieldItem(
                flex: 2,
                minWidth: 140,
                child: TextFormField(
                  initialValue: item.timing,
                  enabled: !locked,
                  decoration: const InputDecoration(labelText: 'Timing'),
                  onChanged: (v) =>
                      onChanged(item.copyWith(timing: v, doseAndDuration: '')),
                ),
              ),
              LineFieldItem(
                flex: 1,
                minWidth: 95,
                child: TextFormField(
                  initialValue: item.durationDays,
                  enabled: !locked,
                  decoration: const InputDecoration(labelText: 'Days'),
                  onChanged: (v) => onChanged(
                    item.copyWith(durationDays: v, doseAndDuration: ''),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  item.plainLanguagePreview.isEmpty
                      ? 'Enter dose, times/day, timing, and days'
                      : 'Preview: ${item.plainLanguagePreview}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (!locked && canRemove)
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: VeayosColors.kpiCoral,
                  ),
                  onPressed: onRemove,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
