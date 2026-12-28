// File: lib/features/consultation/presentation/cards/consultation_diagnosis_card.dart
// Purpose: Card 1 of the single-page consultation — Diagnosis, Chief Complaint,
// Clinical Notes, BSA %, and interactive Front/Back/Face Skin Atlas with LesionPins.
// Used by: consultation_page.dart.
// Security note: Locked when Visit.isFinalised; edits require Doctor role on server.

import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/single_line_field_row.dart';
import '../../../patients/domain/patient.dart';
import '../../domain/consultation_models.dart';
import '../../domain/lesion_pin_controller.dart';
import '../body_map_widget.dart';
import '../consultation_draft_provider.dart';

/// Card 1: Diagnosis, chief complaint, and body/face lesion pin atlas.
class ConsultationDiagnosisCard extends StatelessWidget {
  const ConsultationDiagnosisCard({
    super.key,
    required this.patient,
    required this.draft,
    required this.locked,
    required this.busy,
    required this.historicalPins,
    required this.side,
    required this.zoneCode,
    required this.draftX,
    required this.draftY,
    required this.editingPinIndex,
    required this.followUpLesionCode,
    required this.lesionType,
    required this.severity,
    required this.symptom,
    required this.onComplaintChanged,
    required this.onDurationChanged,
    required this.onDiagnosisChanged,
    required this.onNotesChanged,
    required this.onApplyPreset,
    required this.onSideChanged,
    required this.onTapSkin,
    required this.onTapPin,
    required this.onFollowUpCodeChanged,
    required this.onLesionTypeChanged,
    required this.onSeverityChanged,
    required this.onSymptomChanged,
    required this.onSavePin,
    required this.onDeletePin,
    this.pinController,
  });

  final Patient patient;
  final ConsultationDraft draft;
  final LesionPinController? pinController;
  final bool locked;
  final bool busy;
  final List<LesionPin> historicalPins;
  final String side;
  final String zoneCode;
  final double? draftX;
  final double? draftY;
  final int? editingPinIndex;
  final String? followUpLesionCode;
  final String lesionType;
  final String severity;
  final String symptom;

  final ValueChanged<String> onComplaintChanged;
  final ValueChanged<String> onDurationChanged;
  final ValueChanged<String> onDiagnosisChanged;
  final ValueChanged<String> onNotesChanged;
  final void Function(String diag, String med, String preview) onApplyPreset;
  final ValueChanged<String> onSideChanged;
  final void Function(double x, double y, String zone) onTapSkin;
  final ValueChanged<int> onTapPin;
  final ValueChanged<String?> onFollowUpCodeChanged;
  final ValueChanged<String> onLesionTypeChanged;
  final ValueChanged<String> onSeverityChanged;
  final ValueChanged<String> onSymptomChanged;
  final VoidCallback onSavePin;
  final ValueChanged<LesionPin> onDeletePin;

  static const _presets = {
    'Acne': ('Adapalene 0.1% gel', '1 Application • 1x/day • Night • 56 days'),
    'Eczema': (
      'Emollient cream',
      '1 Application • 2x/day • Morning & Night • 14 days',
    ),
    'Tinea corporis': (
      'Clotrimazole 1% cream',
      '1 Application • 2x/day • Morning & Night • 28 days',
    ),
    'Psoriasis': (
      'Calcipotriol ointment',
      '1 Application • 1x/day • Night • 42 days',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final priorCodes = historicalPins.map((e) => e.lesionCode).toSet().toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '1. Diagnosis & Body Pins',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                if (draft.hasDiagnosisTick)
                  const Icon(
                    Icons.check_circle,
                    color: VeayosColors.brandTeal,
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SingleLineFieldRow(
              items: [
                LineFieldItem(
                  flex: 2,
                  minWidth: 220,
                  child: TextFormField(
                    key: ValueKey('diag-${draft.visit?.id ?? 'new'}'),
                    initialValue: draft.diagnosis,
                    enabled: !locked,
                    decoration: const InputDecoration(
                      labelText: 'Diagnosis * (required to finalise)',
                    ),
                    onChanged: onDiagnosisChanged,
                  ),
                ),
                LineFieldItem(
                  flex: 2,
                  minWidth: 200,
                  child: TextFormField(
                    key: ValueKey('comp-${draft.visit?.id ?? 'new'}'),
                    initialValue: draft.complaint,
                    enabled: !locked,
                    decoration: const InputDecoration(
                      labelText: 'Chief complaint',
                    ),
                    onChanged: onComplaintChanged,
                  ),
                ),
                LineFieldItem(
                  flex: 1,
                  minWidth: 140,
                  child: TextFormField(
                    key: ValueKey('dur-${draft.visit?.id ?? 'new'}'),
                    initialValue: draft.duration,
                    enabled: !locked,
                    decoration: const InputDecoration(labelText: 'Duration'),
                    onChanged: onDurationChanged,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _presets.entries.map((e) {
                return ActionChip(
                  label: Text('Preset: ${e.key}'),
                  onPressed: locked
                      ? null
                      : () => onApplyPreset(e.key, e.value.$1, e.value.$2),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            TextFormField(
              key: ValueKey('notes-${draft.visit?.id ?? 'new'}'),
              initialValue: draft.clinicalNotes,
              enabled: !locked,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText:
                    'Clinical notes (Doctor only — never visible to Reception)',
              ),
              onChanged: onNotesChanged,
            ),
            const Divider(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: AtlasMode.values.map((m) {
                return ChoiceChip(
                  label: Text(m.label),
                  selected: side == m.key,
                  onSelected: (_) => onSideChanged(m.key),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth >= 700;
                final atlas = BodyMapWidget(
                  side: side,
                  skinType: patient.fitzpatrickSkinType ?? 'III',
                  pins: draft.pins,
                  selectedPinIndex: editingPinIndex,
                  draftX: draftX,
                  draftY: draftY,
                  controller: pinController,
                  onTapSkin: locked ? (_, __, ___) {} : onTapSkin,
                  onSelectPin: locked ? (_) {} : onTapPin,
                );
                final editor = _buildPinEditor(priorCodes);
                return wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 280, child: atlas),
                          const SizedBox(width: 16),
                          Expanded(child: editor),
                        ],
                      )
                    : Column(
                        children: [atlas, const SizedBox(height: 12), editor],
                      );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinEditor(List<String> priorCodes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!locked) ...[
          Text(
            editingPinIndex != null
                ? 'Editing pin ${draft.pins[editingPinIndex!].lesionCode}'
                : (draftX != null
                      ? 'New pin at zone $zoneCode'
                      : 'Tap skin to drop a pin'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (priorCodes.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              value: followUpLesionCode,
              decoration: const InputDecoration(
                labelText: 'Reuse prior lesion ID',
              ),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Create new lesion ID'),
                ),
                ...priorCodes.map(
                  (c) =>
                      DropdownMenuItem(value: c, child: Text('Follow-up: $c')),
                ),
              ],
              onChanged: onFollowUpCodeChanged,
            ),
            const SizedBox(height: 8),
          ],
          SingleLineFieldRow(
            items: [
              LineFieldItem(
                minWidth: 130,
                child: DropdownButtonFormField<String>(
                  value: lesionType,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: ['Macule', 'Papule', 'Plaque', 'Pustule', 'Nodule']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => onLesionTypeChanged(v ?? 'Papule'),
                ),
              ),
              LineFieldItem(
                minWidth: 135,
                child: DropdownButtonFormField<String>(
                  value: severity,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Severity'),
                  items: ['Mild', 'Moderate', 'Severe']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => onSeverityChanged(v ?? 'Mild'),
                ),
              ),
              LineFieldItem(
                minWidth: 135,
                child: DropdownButtonFormField<String>(
                  value: symptom,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Symptom'),
                  items: ['Itching', 'Pain', 'Scaling', 'Bleeding']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => onSymptomChanged(v ?? 'Itching'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: busy ? null : onSavePin,
            icon: const Icon(Icons.push_pin_outlined),
            label: Text(editingPinIndex != null ? 'Update pin' : 'Save pin'),
          ),
          const Divider(height: 20),
        ],
        if (draft.pins.isEmpty)
          const Text('No lesion pins recorded for this visit.')
        else
          ...draft.pins.map(
            (pin) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${pin.lesionCode} • ${pin.zoneCode} (${pin.side})'),
              subtitle: Text(
                '${pin.lesionType} • ${pin.severity} • ${pin.symptom}',
              ),
              trailing: locked
                  ? null
                  : IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: VeayosColors.kpiCoral,
                      ),
                      onPressed: () => onDeletePin(pin),
                    ),
            ),
          ),
      ],
    );
  }
}
