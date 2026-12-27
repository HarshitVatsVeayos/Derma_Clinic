// File: lib/features/consultation/presentation/consultation_page.dart
// Purpose: 5-step dermatology consultation wizard (Complaint, Body/Face pins,
// Diagnosis, Medicines, Review & Finalise) with loading/empty/error/offline states.
// Used by: app_router.dart (/consultation, Doctor only).
// Security note: Never calls AWS directly; uses ConsultationRepository & BillingRepository.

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
    'Review & print',
  ];
  static const _presets = {
    'Acne': ('Adapalene 0.1% gel', 'Thin layer at night, 8 weeks'),
    'Eczema': ('Emollient cream', 'Twice daily, 2 weeks'),
    'Tinea corporis': ('Clotrimazole 1% cream', 'Twice daily, 4 weeks'),
    'Psoriasis': ('Calcipotriol ointment', 'Once daily, 6 weeks'),
  };

  int _step = 0;
  String? _selectedPatientId;
  Visit? _visit;
  List<LesionPin> _pins = [];
  bool _busy = false;
  String? _error;

  // Pin form state
  String _side = 'front';
  String _zoneCode = 'H2';
  double? _draftX;
  double? _draftY;
  String _lesionType = 'Papule';
  String _severity = 'Mild';
  final String _symptom = 'Itching';

  // Visit & Rx fields
  final _ccCtrl = TextEditingController();
  final _durCtrl = TextEditingController();
  final _dxCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _medCtrl = TextEditingController();
  final _doseCtrl = TextEditingController();
  final _fuCtrl = TextEditingController();
  final _feeCtrl = TextEditingController(text: '500');
  final _paidCtrl = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    _selectedPatientId = widget.initialPatientId;
  }

  @override
  void dispose() {
    _ccCtrl.dispose();
    _durCtrl.dispose();
    _dxCtrl.dispose();
    _notesCtrl.dispose();
    _medCtrl.dispose();
    _doseCtrl.dispose();
    _fuCtrl.dispose();
    _feeCtrl.dispose();
    _paidCtrl.dispose();
    super.dispose();
  }

  Future<Visit> _ensureDraftVisit() async {
    if (_visit != null) return _visit!;
    final pid = _selectedPatientId;
    if (pid == null) throw Exception('Select a patient first.');
    final v = await ref
        .read(consultationRepositoryProvider)
        .startVisit(patientId: pid, queueEntryId: widget.queueEntryId);
    _visit = v;
    return v;
  }

  Future<void> _addPin() async {
    if (_draftX == null || _draftY == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tap on the body/face diagram to place a pin first.'),
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final v = await _ensureDraftVisit();
      final pin = await ref
          .read(consultationRepositoryProvider)
          .upsertLesionPin(
            visitId: v.id,
            zoneCode: _zoneCode,
            side: _side,
            x: _draftX!,
            y: _draftY!,
            lesionType: _lesionType,
            severity: _severity,
            symptom: _symptom,
            extentPercent: 20,
          );
      setState(() {
        _pins = [..._pins, pin];
        _draftX = null;
        _draftY = null;
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finaliseAndPrint() async {
    if (_dxCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Enter a diagnosis before finalising.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(consultationRepositoryProvider);
      final v = await _ensureDraftVisit();
      await repo.saveVisitDraft(
        visitId: v.id,
        chiefComplaint: _ccCtrl.text.trim(),
        complaintDuration: _durCtrl.text.trim(),
        diagnosis: _dxCtrl.text.trim(),
        clinicalNotes: _notesCtrl.text.trim(),
        followUpDate: _fuCtrl.text.trim(),
      );
      if (_medCtrl.text.trim().isNotEmpty) {
        await repo.upsertPrescription(
          visitId: v.id,
          items: [
            RxMedicine(
              medicine: _medCtrl.text.trim(),
              doseAndDuration: _doseCtrl.text.trim(),
            ),
          ],
          followUpDate: _fuCtrl.text.trim(),
        );
      }
      final finalised = await repo.finaliseVisit(
        visitId: v.id,
        diagnosis: _dxCtrl.text.trim(),
      );
      _visit = finalised;

      final feePaise = (int.tryParse(_feeCtrl.text.trim()) ?? 0) * 100;
      final paidPaise = (int.tryParse(_paidCtrl.text.trim()) ?? 0) * 100;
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
                      '${current.name} • Skin ${current.fitzpatrickSkinType ?? '-'} • Allergies: ${current.allergies ?? 'None'}',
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
                    onChanged: _visit == null
                        ? (v) => setState(() => _selectedPatientId = v)
                        : null,
                  ),
                ),
              ],
            ),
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
                  selected: _step == i,
                  onSelected: (_) => setState(() => _step = i),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _buildStepBody(),
            const SizedBox(height: 14),
            Row(
              children: [
                if (_step > 0)
                  OutlinedButton(
                    onPressed: () => setState(() => _step--),
                    child: const Text('Back'),
                  ),
                const Spacer(),
                if (_step < 4)
                  ElevatedButton(
                    onPressed: () => setState(() => _step++),
                    child: const Text('Next'),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildStepBody() {
    switch (_step) {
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
                      ['Itching', 'Rash', 'Acne', 'Hair fall', 'Pigmentation']
                          .map(
                            (c) => ActionChip(
                              label: Text(c),
                              onPressed: () => setState(() => _ccCtrl.text = c),
                            ),
                          )
                          .toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _ccCtrl,
                  decoration: const InputDecoration(labelText: 'Complaint'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _durCtrl,
                  decoration: const InputDecoration(labelText: 'Since when'),
                ),
              ],
            ),
          ),
        );
      case 1:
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
                          onSelected: (_) => setState(() => _side = s),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                BodyMapWidget(
                  side: _side,
                  pins: _pins,
                  draftX: _draftX,
                  draftY: _draftY,
                  onTapNormalized: (x, y, zone) => setState(() {
                    _draftX = x;
                    _draftY = y;
                    _zoneCode = zone;
                  }),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    SizedBox(
                      width: 140,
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
                      width: 130,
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
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: VeayosColors.brandTeal,
                      ),
                      onPressed: _busy ? null : _addPin,
                      child: Text(_busy ? 'Saving...' : 'Add pin ($_zoneCode)'),
                    ),
                  ],
                ),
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
                          onPressed: () => setState(() {
                            _dxCtrl.text = e.key;
                            _medCtrl.text = e.value.$1;
                            _doseCtrl.text = e.value.$2;
                          }),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _dxCtrl,
                  decoration: const InputDecoration(labelText: 'Diagnosis'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Clinical notes',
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
              children: [
                TextField(
                  controller: _medCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Medicine and strength',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _doseCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dose and duration',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _fuCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Follow-up date (YYYY-MM-DD)',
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
                Text('Complaint: ${_ccCtrl.text} (${_durCtrl.text})'),
                Text('Diagnosis: ${_dxCtrl.text}'),
                Text('Pins recorded: ${_pins.length}'),
                Text('Medicine: ${_medCtrl.text} • ${_doseCtrl.text}'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _feeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Fee (₹)'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _paidCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Paid now (₹)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: _busy ? null : _finaliseAndPrint,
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
