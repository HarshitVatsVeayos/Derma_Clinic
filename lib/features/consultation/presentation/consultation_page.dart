// File: lib/features/consultation/presentation/consultation_page.dart
// Purpose: Single scrolling dermatology consultation page with 6 ordered cards
// (Diagnosis & Pins, Clinical Photos, Treatment Plan & Billing, Medicines, Follow-up,
// Summary & Finalise), sticky section-jump chips, debounced autosave bar, and v2+ amendments.
// Used by: app_router.dart (/consultation, Doctor only).
// Security note: Autosave never writes payments; finalise & amendments are Doctor-only.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/state_views.dart';
import '../../patients/domain/patient.dart';
import '../../patients/presentation/patients_page.dart';
import '../../queue/presentation/queue_page.dart';
import '../../records/presentation/records_page.dart';
import '../data/consultation_repository.dart';
import '../domain/consultation_models.dart';
import '../domain/lesion_pin_controller.dart';
import 'cards/consultation_billing_card.dart';
import 'cards/consultation_diagnosis_card.dart';
import 'cards/consultation_followup_card.dart';
import 'cards/consultation_medicines_card.dart';
import 'cards/consultation_photos_card.dart';
import 'cards/consultation_summary_card.dart';
import 'consultation_draft_provider.dart';

/// Loads a patient's historical lesions across visits to reuse persistent lesionCodes.
final patientLesionsProvider = FutureProvider.family<List<LesionPin>, String>((
  ref,
  pid,
) {
  return ref.watch(consultationRepositoryProvider).fetchPatientLesions(pid);
});

/// Single scrolling consultation page for Doctors.
class ConsultationPage extends ConsumerStatefulWidget {
  const ConsultationPage({super.key, this.initialPatientId, this.queueEntryId});

  final String? initialPatientId;
  final String? queueEntryId;

  @override
  ConsumerState<ConsultationPage> createState() => _ConsultationPageState();
}

class _ConsultationPageState extends ConsumerState<ConsultationPage> {
  final _sectionKeys = List.generate(6, (_) => GlobalKey());
  final _pinController = LesionPinController();
  Timer? _autosaveTimer;
  String? _selectedPatientId;
  String? _appliedDefaultForPatientId;
  bool _busy = false;
  String? _error;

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

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    _pinController.dispose();
    super.dispose();
  }

  void _scrollToSection(int index) {
    final ctx = _sectionKeys[index].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
      );
    }
  }

  void _scheduleAutosave(String patientId) {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(
      const Duration(milliseconds: 900),
      () => _runAutosave(patientId),
    );
  }

  /// Debounced autosave: saves Visit draft & Prescription ONLY (never payments).
  Future<void> _runAutosave(String patientId) async {
    final draft = ref
        .read(consultationDraftProvider.notifier)
        .forPatient(patientId);
    if (draft.visit?.isFinalised == true) return;

    ref
        .read(consultationDraftProvider.notifier)
        .update(
          patientId,
          (d) => d.copyWith(autosaveStatus: AutosaveStatus.saving),
        );
    try {
      final v = await _ensureDraftVisit(patientId, draft);
      final updated = await ref
          .read(consultationRepositoryProvider)
          .saveVisitDraft(
            visitId: v.id,
            chiefComplaint: draft.complaint,
            complaintDuration: draft.duration,
            diagnosis: draft.diagnosis,
            clinicalNotes: draft.clinicalNotes,
            followUpDate: draft.noFollowUp ? '' : draft.followUpDate,
            followUpReason: draft.noFollowUp ? '' : draft.followUpReason,
            noMedicines: draft.noMedicines,
            noFollowUp: draft.noFollowUp,
          );
      final validMeds = draft.noMedicines
          ? const <RxMedicine>[]
          : draft.medicines.where((m) => m.medicine.trim().isNotEmpty).toList();
      await ref
          .read(consultationRepositoryProvider)
          .upsertPrescription(
            visitId: updated.id,
            items: validMeds,
            followUpDate: draft.noFollowUp ? '' : draft.followUpDate,
          );
      final nowIst = DateTime.now().toUtc().add(
        const Duration(hours: 5, minutes: 30),
      );
      final hhmm =
          '${nowIst.hour.toString().padLeft(2, '0')}:${nowIst.minute.toString().padLeft(2, '0')}';
      ref
          .read(consultationDraftProvider.notifier)
          .update(
            patientId,
            (d) => d.copyWith(
              visit: updated,
              autosaveStatus: AutosaveStatus.saved,
              lastSavedHHMM: hhmm,
            ),
          );
    } catch (_) {
      if (mounted) {
        ref
            .read(consultationDraftProvider.notifier)
            .update(
              patientId,
              (d) => d.copyWith(autosaveStatus: AutosaveStatus.error),
            );
      }
    }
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
      _showMsg('Tap on the skin atlas to place a pin first.');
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
        final next = [...d.pins];
        if (_editingPinIndex != null) {
          next[_editingPinIndex!] = saved;
        } else {
          next.add(saved);
        }
        return d.copyWith(pins: next);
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

  Future<void> _deletePin(String patientId, LesionPin pin) async {
    setState(() => _busy = true);
    try {
      await ref.read(consultationRepositoryProvider).removeLesionPin(pin.id);
      ref
          .read(consultationDraftProvider.notifier)
          .update(
            patientId,
            (d) =>
                d.copyWith(pins: d.pins.where((p) => p.id != pin.id).toList()),
          );
      setState(() => _editingPinIndex = null);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finalise(String patientId, ConsultationDraft draft) async {
    if (!draft.hasDiagnosisTick) {
      _scrollToSection(0);
      _showMsg('Diagnosis is required before finalising.');
      return;
    }
    if (!draft.hasMedicinesTick) {
      _scrollToSection(3);
      _showMsg('Add a medicine or select "No medicines this visit".');
      return;
    }
    if (!draft.hasFollowUpTick) {
      _scrollToSection(4);
      _showMsg('Choose a follow-up date or select "No follow-up planned".');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final v = await _ensureDraftVisit(patientId, draft);
      await _runAutosave(patientId);
      final finalised = await ref
          .read(consultationRepositoryProvider)
          .finaliseVisit(
            visitId: v.id,
            diagnosis: draft.diagnosis.trim(),
            followUpDate: draft.noFollowUp ? '' : draft.followUpDate.trim(),
            followUpReason: draft.noFollowUp ? '' : draft.followUpReason.trim(),
            noMedicines: draft.noMedicines,
            noFollowUp: draft.noFollowUp,
          );
      ref
          .read(consultationDraftProvider.notifier)
          .update(patientId, (d) => d.copyWith(visit: finalised));
      _showMsg('Visit v${finalised.version} finalised and locked.');
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createAmendment(String patientId, Visit finalisedVisit) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final v2 = await ref
          .read(consultationRepositoryProvider)
          .amendVisit(finalisedVisit.id);
      final copiedPins = await ref
          .read(consultationRepositoryProvider)
          .fetchLesionPins(v2.id);
      ref
          .read(consultationDraftProvider.notifier)
          .update(patientId, (d) => d.copyWith(visit: v2, pins: copiedPins));
      _showMsg('Created Draft v${v2.version} amendment.');
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final asyncPatients = ref.watch(patientsListProvider);
    return asyncPatients.when(
      loading: () => const LoadingView(message: 'Loading patients...'),
      error: (err, _) => ErrorView(
        message: err.toString().replaceFirst('Exception: ', ''),
        onRetry: () => ref.invalidate(patientsListProvider),
      ),
      data: (patients) {
        if (patients.isEmpty) {
          return const EmptyView(
            message: 'Register a patient before starting consultation.',
          );
        }
        if (_selectedPatientId == null) {
          return _buildPatientPickerGate(context, patients);
        }
        final pid = _selectedPatientId!;
        final patient = patients.firstWhere(
          (p) => p.id == pid,
          orElse: () => patients.first,
        );
        final draft =
            ref.watch(consultationDraftProvider)[patient.id] ??
            const ConsultationDraft();
        final historicalPins =
            ref.watch(patientLesionsProvider(patient.id)).valueOrNull ??
            const <LesionPin>[];
        final photos =
            ref.watch(visitPhotosProvider(patient.id)).valueOrNull ?? const [];
        final hasVisitPhotos =
            draft.visit != null &&
            photos.any((p) => p.visitId == draft.visit!.id);
        final ledger = ref
            .watch(consultationLedgerProvider(patient.id))
            .valueOrNull;
        final hasVisitBill =
            draft.visit != null &&
            (ledger?.bills ?? const []).any(
              (b) => b.visitId == draft.visit!.id,
            );
        final clinicCfg = ref.watch(clinicSettingsProvider).valueOrNull;
        if (clinicCfg != null) {
          _pinController.adultDefaultMode = AtlasMode.fromKey(
            clinicCfg.adultDefaultAtlasMode,
          );
          _pinController.childDefaultMode = AtlasMode.fromKey(
            clinicCfg.childDefaultAtlasMode,
          );
        }
        if (_appliedDefaultForPatientId != patient.id) {
          _appliedDefaultForPatientId = patient.id;
          _pinController.applyDefaultForAge(patient.age);
          _side = _pinController.activeMode.key;
        }
        _pinController.setPins(draft.pins);
        final locked = draft.visit?.isFinalised == true;

        return AnimatedPageEntry(
          child: Column(
            children: [
              _buildStickyHeader(
                context,
                patients,
                patient,
                draft,
                hasVisitPhotos: hasVisitPhotos,
                hasVisitBill: hasVisitBill,
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: VeayosColors.kpiCoral,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      key: _sectionKeys[0],
                      child: ConsultationDiagnosisCard(
                        patient: patient,
                        draft: draft,
                        pinController: _pinController,
                        locked: locked,
                        busy: _busy,
                        historicalPins: historicalPins,
                        side: _side,
                        zoneCode: _zoneCode,
                        draftX: _draftX,
                        draftY: _draftY,
                        editingPinIndex: _editingPinIndex,
                        followUpLesionCode: _followUpLesionCode,
                        lesionType: _lesionType,
                        severity: _severity,
                        symptom: _symptom,
                        onComplaintChanged: (v) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(complaint: v),
                              );
                          _scheduleAutosave(patient.id);
                        },
                        onDurationChanged: (v) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(duration: v),
                              );
                          _scheduleAutosave(patient.id);
                        },
                        onDiagnosisChanged: (v) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(diagnosis: v),
                              );
                          _scheduleAutosave(patient.id);
                        },
                        onNotesChanged: (v) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(clinicalNotes: v),
                              );
                          _scheduleAutosave(patient.id);
                        },
                        onApplyPreset: (diag, med, preview) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(
                                  diagnosis: diag,
                                  noMedicines: false,
                                  medicines: [
                                    RxMedicine(
                                      medicine: med,
                                      doseAndDuration: preview,
                                    ),
                                  ],
                                ),
                              );
                          _scheduleAutosave(patient.id);
                        },
                        onSideChanged: (s) {
                          _pinController.setMode(AtlasMode.fromKey(s));
                          setState(() {
                            _side = s;
                            _draftX = null;
                            _draftY = null;
                          });
                        },
                        onTapSkin: (x, y, z) => setState(() {
                          _draftX = x;
                          _draftY = y;
                          _zoneCode = z;
                          _editingPinIndex = null;
                        }),
                        onTapPin: (idx) {
                          final p = draft.pins[idx];
                          setState(() {
                            _editingPinIndex = idx;
                            _lesionType = p.lesionType;
                            _severity = p.severity;
                            _symptom = p.symptom;
                          });
                        },
                        onFollowUpCodeChanged: (c) =>
                            setState(() => _followUpLesionCode = c),
                        onLesionTypeChanged: (v) =>
                            setState(() => _lesionType = v),
                        onSeverityChanged: (v) => setState(() => _severity = v),
                        onSymptomChanged: (v) => setState(() => _symptom = v),
                        onSavePin: () => _saveOrUpdatePin(patient.id, draft),
                        onDeletePin: (pin) => _deletePin(patient.id, pin),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      key: _sectionKeys[1],
                      child: ConsultationPhotosCard(
                        patientId: patient.id,
                        visitId: draft.visit?.id,
                        pins: draft.pins,
                        locked: locked,
                        onEnsureVisit: () async {
                          final v = await _ensureDraftVisit(patient.id, draft);
                          return v.id;
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      key: _sectionKeys[2],
                      child: ConsultationBillingCard(
                        patientId: patient.id,
                        visitId: draft.visit?.id,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      key: _sectionKeys[3],
                      child: ConsultationMedicinesCard(
                        draft: draft,
                        locked: locked,
                        onNoMedicinesChanged: (val) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(noMedicines: val),
                              );
                          _scheduleAutosave(patient.id);
                        },
                        onUpdateMedicine: (idx, u) {
                          ref.read(consultationDraftProvider.notifier).update(
                            patient.id,
                            (d) {
                              final next = [...d.medicines];
                              next[idx] = u;
                              return d.copyWith(medicines: next);
                            },
                          );
                          _scheduleAutosave(patient.id);
                        },
                        onAddMedicine: () {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(
                                  medicines: [
                                    ...d.medicines,
                                    const RxMedicine(medicine: ''),
                                  ],
                                ),
                              );
                        },
                        onRemoveMedicine: (idx) {
                          ref.read(consultationDraftProvider.notifier).update(
                            patient.id,
                            (d) {
                              final next = [...d.medicines]..removeAt(idx);
                              return d.copyWith(medicines: next);
                            },
                          );
                          _scheduleAutosave(patient.id);
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      key: _sectionKeys[4],
                      child: ConsultationFollowUpCard(
                        draft: draft,
                        locked: locked,
                        onNoFollowUpChanged: (val) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(noFollowUp: val),
                              );
                          _scheduleAutosave(patient.id);
                        },
                        onDateChanged: (v) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(followUpDate: v),
                              );
                          _scheduleAutosave(patient.id);
                        },
                        onReasonChanged: (v) {
                          ref
                              .read(consultationDraftProvider.notifier)
                              .update(
                                patient.id,
                                (d) => d.copyWith(followUpReason: v),
                              );
                          _scheduleAutosave(patient.id);
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      key: _sectionKeys[5],
                      child: ConsultationSummaryCard(
                        patient: patient,
                        draft: draft,
                        busy: _busy,
                        onFinalise: () => _finalise(patient.id, draft),
                        onCreateAmendment: () =>
                            _createAmendment(patient.id, draft.visit!),
                      ),
                    ),
                  ],
                ),
              ),
              _buildStickyFooter(context, patient.id, draft, locked),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStickyHeader(
    BuildContext context,
    List<Patient> patients,
    Patient patient,
    ConsultationDraft draft, {
    required bool hasVisitPhotos,
    required bool hasVisitBill,
  }) {
    final v = draft.visit;
    final badgeText = v == null ? 'Draft v1' : '${v.status} v${v.version}';
    final allergyText = (patient.allergies ?? 'None').trim();
    final hasRealAllergy =
        allergyText.isNotEmpty && allergyText.toLowerCase() != 'none';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chips = [
      ('1. Diagnosis', draft.hasDiagnosisTick),
      ('2. Photos', hasVisitPhotos),
      ('3. Plan & Bill', hasVisitBill),
      ('4. Medicines', draft.hasMedicinesTick),
      ('5. Follow-up', draft.hasFollowUpTick),
      ('6. Summary', draft.isFinalisedTick),
    ];

    return SizedBox(
      width: double.infinity,
      child: Material(
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    avatar: const Icon(Icons.person_outline, size: 18),
                    label: Text(
                      '${patient.name} (${patient.patientCode})',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _selectedPatientId = null),
                    child: const Text('Switch'),
                  ),
                  Chip(
                    label: Text(badgeText),
                    backgroundColor: v?.isFinalised == true
                        ? VeayosColors.brandTeal.withValues(alpha: 0.16)
                        : null,
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: hasRealAllergy
                          ? VeayosColors.kpiCoral.withValues(alpha: 0.12)
                          : (isDark
                                ? VeayosColors.darkSurfaceMuted
                                : VeayosColors.lightSurfaceMuted),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: hasRealAllergy
                            ? VeayosColors.kpiCoral.withValues(alpha: 0.4)
                            : (isDark
                                  ? VeayosColors.darkBorder
                                  : VeayosColors.lightBorder),
                      ),
                    ),
                    child: Text(
                      'Allergies: ${allergyText.isEmpty ? 'None' : allergyText}',
                      style: TextStyle(
                        color: hasRealAllergy
                            ? VeayosColors.kpiCoral
                            : (isDark
                                  ? VeayosColors.darkTextMuted
                                  : VeayosColors.lightTextMuted),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (int i = 0; i < chips.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      ActionChip(
                        avatar: chips[i].$2
                            ? Icon(
                                Icons.check_circle,
                                size: 16,
                                color: VeayosColors.accentText(context),
                              )
                            : null,
                        label: Text(chips[i].$1),
                        onPressed: () => _scrollToSection(i),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStickyFooter(
    BuildContext context,
    String patientId,
    ConsultationDraft draft,
    bool locked,
  ) {
    final statusLabel = switch (draft.autosaveStatus) {
      AutosaveStatus.saving => 'Saving...',
      AutosaveStatus.saved => 'Saved ${draft.lastSavedHHMM ?? ''}',
      AutosaveStatus.error => 'Autosave failed',
      AutosaveStatus.idle => 'Draft ready',
    };

    return Material(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Text(statusLabel, style: Theme.of(context).textTheme.bodySmall),
            if (draft.autosaveStatus == AutosaveStatus.error) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _runAutosave(patientId),
                child: const Text('Retry'),
              ),
            ],
            const Spacer(),
            if (!locked)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: VeayosColors.brandTeal,
                ),
                onPressed: _busy ? null : () => _finalise(patientId, draft),
                icon: const Icon(Icons.verified_outlined),
                label: const Text('Review and finalise'),
              ),
          ],
        ),
      ),
    );
  }

  /// Shown when Consultation is opened directly from the sidebar without a selected patient.
  Widget _buildPatientPickerGate(BuildContext context, List<Patient> patients) {
    final queueItems =
        ref.watch(queueControllerProvider).valueOrNull ?? const [];
    final activeQueue = queueItems
        .where((q) => q.status == 'InConsultation' || q.status == 'Waiting')
        .toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Start or Resume Consultation',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  "Select a patient from Today's Active Queue to start or resume a consultation.",
                ),
                const SizedBox(height: 16),
                if (activeQueue.isEmpty)
                  const EmptyView(
                    message:
                        "No active patients in Today's Queue (Waiting or In consultation).",
                  )
                else ...[
                  const Text(
                    "Today's Active Queue",
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  ...activeQueue.map((q) {
                    final pt = patients
                        .where((p) => p.id == q.patientId)
                        .firstOrNull;
                    return ListTile(
                      dense: true,
                      leading: CircleAvatar(child: Text('${q.tokenNumber}')),
                      title: Text(
                        pt != null
                            ? '${pt.name} (${pt.patientCode})'
                            : 'Patient ${q.patientId}',
                      ),
                      subtitle: Text('${q.visitTime} • ${q.status}'),
                      trailing: ElevatedButton(
                        onPressed: () =>
                            setState(() => _selectedPatientId = q.patientId),
                        child: const Text('Open'),
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => context.go('/queue'),
                  icon: const Icon(Icons.view_list_rounded),
                  label: const Text('Go to Queue'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
