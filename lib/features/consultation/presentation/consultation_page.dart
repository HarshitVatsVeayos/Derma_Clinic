// File: lib/features/consultation/presentation/consultation_page.dart
// Purpose: 5-step dermatology consultation wizard (Complaint, Body pins, Diagnosis,
// Medicines, Review) preserving unsaved drafts across steps, keeping Allergy warning
// visible, supporting multiple medicines, pin edit/delete, and persistent lesion IDs.
// Used by: app_router.dart (/consultation, Doctor only).
// Security note: Uses ConsultationRepository and BillingRepository (never AWS directly).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../patients/presentation/patients_page.dart';
import '../../records/data/billing_repository.dart';
import '../data/consultation_repository.dart';
import '../domain/consultation_models.dart';
import 'body_map_widget.dart';
import 'consultation_draft_provider.dart';

/// Loads a patient's historical lesions across visits to reuse persistent lesionCodes.
final patientLesionsProvider = FutureProvider.family<List<LesionPin>, String>((
  ref,
  pid,
) {
  return ref.watch(consultationRepositoryProvider).fetchPatientLesions(pid);
});

/// 5-step consultation page for Doctors.
class ConsultationPage extends ConsumerStatefulWidget {
  const ConsultationPage({super.key, this.initialPatientId, this.queueEntryId});

  final String? initialPatientId;
  final String? queueEntryId;

  @override
  ConsumerState<ConsultationPage> createState() => _ConsultationPageState();
}

class _ConsultationPageState extends ConsumerState<ConsultationPage> {
  static const _steps = [
    'Complaint',
    'Body pins',
    'Diagnosis',
    'Medicines',
    'Review',
  ];
  static const _presets = {
    'Acne': ('Adapalene 0.1% gel', 'Thin layer at night, 8 weeks'),
    'Eczema': ('Emollient cream', 'Twice daily, 2 weeks'),
    'Tinea corporis': ('Clotrimazole 1% cream', 'Twice daily, 4 weeks'),
    'Psoriasis': ('Calcipotriol ointment', 'Once daily, 6 weeks'),
  };

  String? _selectedPatientId;
  bool _busy = false;
  String? _error;

  // Pin editor state
  String _side = 'front';
  String _zoneCode = 'H2';
  double? _draftX;
  double? _draftY;
  int? _editingPinIndex;
  String? _followUpLesionCode;
  String _lesionType = 'Papule';
  String _severity = 'Mild';
  String _symptom = 'Itching';

  @override
  void initState() {
    super.initState();
    _selectedPatientId = widget.initialPatientId;
  }

  Future<Visit> _ensureDraftVisit(
    String patientId,
    ConsultationDraft draft,
  ) async {
    if (draft.visit != null) return draft.visit!;
    final v = await ref
        .read(consultationRepositoryProvider)
        .startVisit(patientId: patientId, queueEntryId: widget.queueEntryId);
    ref
        .read(consultationDraftProvider.notifier)
        .update(patientId, (d) => d.copyWith(visit: v));
    return v;
  }

  Future<void> _saveOrUpdatePin(
    String patientId,
    ConsultationDraft draft,
  ) async {
    final editing = _editingPinIndex != null
        ? draft.pins[_editingPinIndex!]
        : null;
    final x = editing?.x ?? _draftX;
    final y = editing?.y ?? _draftY;
    if (x == null || y == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tap on the skin atlas to place a pin first.'),
        ),
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final v = await _ensureDraftVisit(patientId, draft);
      final saved = await ref
          .read(consultationRepositoryProvider)
          .upsertLesionPin(
            visitId: v.id,
            pinId: editing?.id,
            lesionCode: editing?.lesionCode ?? _followUpLesionCode,
            zoneCode: editing?.zoneCode ?? _zoneCode,
            side: editing?.side ?? _side,
            x: x,
            y: y,
            lesionType: _lesionType,
            severity: _severity,
            symptom: _symptom,
            extentPercent: 20,
          );
      ref.read(consultationDraftProvider.notifier).update(patientId, (d) {
        final nextPins = [...d.pins];
        if (_editingPinIndex != null) {
          nextPins[_editingPinIndex!] = saved;
        } else {
          nextPins.add(saved);
        }
        return d.copyWith(pins: nextPins);
      });
      setState(() {
        _draftX = null;
        _draftY = null;
        _editingPinIndex = null;
        _followUpLesionCode = null;
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteSelectedPin(
    String patientId,
    ConsultationDraft draft,
  ) async {
    if (_editingPinIndex == null) return;
    final pin = draft.pins[_editingPinIndex!];
    setState(() => _busy = true);
    try {
      await ref.read(consultationRepositoryProvider).removeLesionPin(pin.id);
      ref.read(consultationDraftProvider.notifier).update(patientId, (d) {
        final nextPins = [...d.pins]..removeAt(_editingPinIndex!);
        return d.copyWith(pins: nextPins);
      });
      setState(() => _editingPinIndex = null);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finaliseAndPrint(
    String patientId,
    ConsultationDraft draft,
  ) async {
    if (draft.diagnosis.trim().isEmpty) {
      setState(() => _error = 'Enter a diagnosis in Step 3 before finalising.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(consultationRepositoryProvider);
      final v = await _ensureDraftVisit(patientId, draft);
      await repo.saveVisitDraft(
        visitId: v.id,
        chiefComplaint: draft.complaint.trim(),
        complaintDuration: draft.duration.trim(),
        diagnosis: draft.diagnosis.trim(),
        clinicalNotes: draft.clinicalNotes.trim(),
        followUpDate: draft.followUpDate.trim(),
      );
      final nonEmptyMeds = draft.medicines
          .where((m) => m.medicine.trim().isNotEmpty)
          .toList();
      if (nonEmptyMeds.isNotEmpty) {
        await repo.upsertPrescription(
          visitId: v.id,
          items: nonEmptyMeds,
          followUpDate: draft.followUpDate.trim(),
        );
      }
      final finalised = await repo.finaliseVisit(
        visitId: v.id,
        diagnosis: draft.diagnosis.trim(),
      );

      final feePaise = (int.tryParse(draft.feeRupees.trim()) ?? 0) * 100;
      final paidPaise = (int.tryParse(draft.paidRupees.trim()) ?? 0) * 100;
      if (feePaise > 0) {
        await ref
            .read(billingRepositoryProvider)
            .issueBill(
              patientId: finalised.patientId,
              visitId: finalised.id,
              billType: 'Consultation',
              itemDescription: 'Dermatology consultation',
              amountPaise: feePaise,
              paidNowPaise: paidPaise > 0 ? paidPaise : null,
            );
      }
      ref.read(consultationDraftProvider.notifier).clear(patientId);
      if (mounted) context.go('/print-rx?visitId=${finalised.id}');
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncPatients = ref.watch(patientsListProvider);
    ref.watch(consultationDraftProvider);

    return asyncPatients.when(
      loading: () =>
          const LoadingView(message: 'Loading consultation workspace...'),
      error: (err, _) => ErrorView(
        message: err.toString().replaceFirst('Exception: ', ''),
        onRetry: () => ref.invalidate(patientsListProvider),
      ),
      data: (patients) {
        if (patients.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: EmptyView(
              message: 'Register a patient first to start a consultation.',
            ),
          );
        }
        _selectedPatientId ??= patients.first.id;
        final current = patients.firstWhere(
          (p) => p.id == _selectedPatientId,
          orElse: () => patients.first,
        );
        final draft = ref
            .read(consultationDraftProvider.notifier)
            .forPatient(current.id);
        final hasAllergy =
            (current.allergies ?? 'None').trim().isNotEmpty &&
            current.allergies != 'None';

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
                      'Consultation',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${current.name} • Skin ${current.fitzpatrickSkinType ?? 'III'}',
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
                    onChanged: draft.visit == null
                        ? (v) => setState(() => _selectedPatientId = v)
                        : null,
                  ),
                ),
              ],
            ),
            if (hasAllergy) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: VeayosColors.kpiCoral.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: VeayosColors.kpiCoral),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: VeayosColors.kpiCoral,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Allergy warning: ${current.allergies}',
                        style: const TextStyle(
                          color: VeayosColors.kpiCoral,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_error != null) ...[
              ErrorView(
                message: _error!,
                onRetry: () => setState(() => _error = null),
              ),
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 8,
              children: List.generate(
                _steps.length,
                (i) => ChoiceChip(
                  label: Text('${i + 1}. ${_steps[i]}'),
                  selected: draft.step == i,
                  onSelected: (_) => ref
                      .read(consultationDraftProvider.notifier)
                      .update(current.id, (d) => d.copyWith(step: i)),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _buildStepBody(
              current.id,
              current.fitzpatrickSkinType ?? 'III',
              draft,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (draft.step > 0)
                  OutlinedButton(
                    onPressed: () => ref
                        .read(consultationDraftProvider.notifier)
                        .update(
                          current.id,
                          (d) => d.copyWith(step: d.step - 1),
                        ),
                    child: const Text('Back'),
                  ),
                const Spacer(),
                if (draft.step < 4)
                  ElevatedButton(
                    onPressed: () => ref
                        .read(consultationDraftProvider.notifier)
                        .update(
                          current.id,
                          (d) => d.copyWith(step: d.step + 1),
                        ),
                    child: const Text('Next'),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildStepBody(
    String patientId,
    String skinType,
    ConsultationDraft draft,
  ) {
    final notifier = ref.read(consultationDraftProvider.notifier);
    switch (draft.step) {
      case 0:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children:
                      [
                            'Itching',
                            'Rash',
                            'Acne',
                            'Hair fall',
                            'Pigmentation',
                            'Nail change',
                          ]
                          .map(
                            (c) => ActionChip(
                              label: Text(c),
                              onPressed: () => notifier.update(
                                patientId,
                                (d) => d.copyWith(complaint: c),
                              ),
                            ),
                          )
                          .toList(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: ValueKey('cc_$patientId'),
                  initialValue: draft.complaint,
                  decoration: const InputDecoration(labelText: 'Complaint'),
                  onChanged: (v) => notifier.update(
                    patientId,
                    (d) => d.copyWith(complaint: v),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: ValueKey('dur_$patientId'),
                  initialValue: draft.duration,
                  decoration: const InputDecoration(labelText: 'Since when'),
                  onChanged: (v) => notifier.update(
                    patientId,
                    (d) => d.copyWith(duration: v),
                  ),
                ),
              ],
            ),
          ),
        );
      case 1:
        final history =
            ref.watch(patientLesionsProvider(patientId)).valueOrNull ??
            const <LesionPin>[];
        final knownCodes = history
            .map((l) => l.lesionCode)
            .where((c) => c.isNotEmpty)
            .toSet()
            .toList();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Wrap(
                  spacing: 8,
                  children: ['front', 'back', 'face']
                      .map(
                        (s) => ChoiceChip(
                          label: Text(s.toUpperCase()),
                          selected: _side == s,
                          onSelected: (_) => setState(() {
                            _side = s;
                            _editingPinIndex = null;
                          }),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                BodyMapWidget(
                  side: _side,
                  skinType: skinType,
                  pins: draft.pins,
                  selectedPinIndex: _editingPinIndex,
                  draftX: _draftX,
                  draftY: _draftY,
                  onTapSkin: (x, y, zone) => setState(() {
                    _draftX = x;
                    _draftY = y;
                    _zoneCode = zone;
                    _editingPinIndex = null;
                  }),
                  onSelectPin: (idx) {
                    final pin = draft.pins[idx];
                    setState(() {
                      _editingPinIndex = idx;
                      _draftX = null;
                      _draftY = null;
                      _lesionType = pin.lesionType;
                      _severity = pin.severity;
                      _symptom = pin.symptom;
                    });
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (knownCodes.isNotEmpty && _editingPinIndex == null)
                      SizedBox(
                        width: 170,
                        child: DropdownButtonFormField<String?>(
                          value: _followUpLesionCode,
                          decoration: const InputDecoration(
                            labelText: 'Follow-up lesion ID',
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('New lesion ID'),
                            ),
                            ...knownCodes.map(
                              (c) => DropdownMenuItem<String?>(
                                value: c,
                                child: Text(c),
                              ),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => _followUpLesionCode = v),
                        ),
                      ),
                    SizedBox(
                      width: 130,
                      child: DropdownButtonFormField<String>(
                        value: _lesionType,
                        decoration: const InputDecoration(labelText: 'Lesion'),
                        items:
                            [
                                  'Papule',
                                  'Macule',
                                  'Patch',
                                  'Plaque',
                                  'Pustule',
                                  'Nodule',
                                  'Vesicle',
                                  'Wheal',
                                ]
                                .map(
                                  (t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(t),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) =>
                            setState(() => _lesionType = v ?? 'Papule'),
                      ),
                    ),
                    SizedBox(
                      width: 120,
                      child: DropdownButtonFormField<String>(
                        value: _severity,
                        decoration: const InputDecoration(
                          labelText: 'Severity',
                        ),
                        items: ['Mild', 'Moderate', 'Severe']
                            .map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _severity = v ?? 'Mild'),
                      ),
                    ),
                    SizedBox(
                      width: 120,
                      child: DropdownButtonFormField<String>(
                        value: _symptom,
                        decoration: const InputDecoration(labelText: 'Symptom'),
                        items: ['Itching', 'Pain', 'Burning', 'Scaling', 'None']
                            .map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _symptom = v ?? 'Itching'),
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: VeayosColors.brandTeal,
                      ),
                      onPressed: _busy
                          ? null
                          : () => _saveOrUpdatePin(patientId, draft),
                      child: Text(
                        _editingPinIndex != null
                            ? 'Update pin'
                            : 'Add pin ($_zoneCode)',
                      ),
                    ),
                    if (_editingPinIndex != null)
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _deleteSelectedPin(patientId, draft),
                        child: const Text('Delete pin'),
                      ),
                  ],
                ),
                if (draft.pins.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ...draft.pins.asMap().entries.map(
                    (e) => ListTile(
                      dense: true,
                      title: Text(
                        '#${e.key + 1} (${e.value.lesionCode}) • ${e.value.zoneCode} • ${e.value.lesionType}',
                      ),
                      subtitle: Text('${e.value.severity}, ${e.value.symptom}'),
                      onTap: () => setState(() => _editingPinIndex = e.key),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      case 2:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: _presets.entries
                      .map(
                        (e) => ActionChip(
                          label: Text(e.key),
                          onPressed: () => notifier.update(
                            patientId,
                            (d) => d.copyWith(
                              diagnosis: e.key,
                              medicines: [
                                RxMedicine(
                                  medicine: e.value.$1,
                                  doseAndDuration: e.value.$2,
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: ValueKey('dx_${patientId}_${draft.diagnosis}'),
                  initialValue: draft.diagnosis,
                  decoration: const InputDecoration(labelText: 'Diagnosis'),
                  onChanged: (v) => notifier.update(
                    patientId,
                    (d) => d.copyWith(diagnosis: v),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: ValueKey('notes_$patientId'),
                  initialValue: draft.clinicalNotes,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Clinical notes',
                  ),
                  onChanged: (v) => notifier.update(
                    patientId,
                    (d) => d.copyWith(clinicalNotes: v),
                  ),
                ),
              ],
            ),
          ),
        );
      case 3:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...draft.medicines.asMap().entries.map((entry) {
                  final i = entry.key;
                  final m = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('med_${patientId}_$i'),
                            initialValue: m.medicine,
                            decoration: InputDecoration(
                              labelText: 'Medicine ${i + 1}',
                            ),
                            onChanged: (v) => notifier.update(patientId, (d) {
                              final list = [...d.medicines];
                              list[i] = list[i].copyWith(medicine: v);
                              return d.copyWith(medicines: list);
                            }),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('dose_${patientId}_$i'),
                            initialValue: m.doseAndDuration,
                            decoration: const InputDecoration(
                              labelText: 'Dose and duration',
                            ),
                            onChanged: (v) => notifier.update(patientId, (d) {
                              final list = [...d.medicines];
                              list[i] = list[i].copyWith(doseAndDuration: v);
                              return d.copyWith(medicines: list);
                            }),
                          ),
                        ),
                        if (draft.medicines.length > 1)
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => notifier.update(patientId, (d) {
                              final list = [...d.medicines]..removeAt(i);
                              return d.copyWith(medicines: list);
                            }),
                          ),
                      ],
                    ),
                  );
                }),
                OutlinedButton.icon(
                  onPressed: () => notifier.update(
                    patientId,
                    (d) => d.copyWith(
                      medicines: [
                        ...d.medicines,
                        const RxMedicine(medicine: '', doseAndDuration: ''),
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('Add medicine'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: ValueKey('fu_$patientId'),
                  initialValue: draft.followUpDate,
                  decoration: const InputDecoration(
                    labelText: 'Follow-up date (YYYY-MM-DD)',
                  ),
                  onChanged: (v) => notifier.update(
                    patientId,
                    (d) => d.copyWith(followUpDate: v),
                  ),
                ),
              ],
            ),
          ),
        );
      default:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Complaint: ${draft.complaint} (${draft.duration})'),
                Text('Diagnosis: ${draft.diagnosis}'),
                Text('Pins recorded: ${draft.pins.length}'),
                ...draft.medicines
                    .where((m) => m.medicine.trim().isNotEmpty)
                    .map((m) => Text('• ${m.medicine} — ${m.doseAndDuration}')),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: draft.feeRupees,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Fee (₹)'),
                        onChanged: (v) => notifier.update(
                          patientId,
                          (d) => d.copyWith(feeRupees: v),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        initialValue: draft.paidRupees,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Paid now (₹)',
                        ),
                        onChanged: (v) => notifier.update(
                          patientId,
                          (d) => d.copyWith(paidRupees: v),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () => _finaliseAndPrint(patientId, draft),
                  child: Text(
                    _busy ? 'Finalising...' : 'Finalise and open print view',
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }
}
