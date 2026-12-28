// File: lib/features/consultation/presentation/consultation_draft_provider.dart
// Purpose: Holds unsaved single-page consultation drafts per patientId in Riverpod,
// tracks section completion ticks (real data or explicit "none" choice), and manages
// autosave status without ever writing payments.
// Used by: consultation_page.dart and consultation section cards.
// Security note: In-memory only; autosave never invokes billing/payment mutations.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/consultation_models.dart';

/// Autosave indicator state shown in the sticky consultation footer.
enum AutosaveStatus { idle, saving, saved, error }

/// In-memory draft state for a single patient's ongoing consultation.
class ConsultationDraft {
  const ConsultationDraft({
    this.visit,
    this.pins = const [],
    this.complaint = '',
    this.duration = '',
    this.diagnosis = '',
    this.clinicalNotes = '',
    this.medicines = const [RxMedicine(medicine: '')],
    this.noMedicines = false,
    this.followUpDate = '',
    this.followUpReason = '',
    this.noFollowUp = false,
    this.feeRupees = '500',
    this.autosaveStatus = AutosaveStatus.idle,
    this.lastSavedHHMM,
  });

  final Visit? visit;
  final List<LesionPin> pins;
  final String complaint;
  final String duration;
  final String diagnosis;
  final String clinicalNotes;
  final List<RxMedicine> medicines;
  final bool noMedicines;
  final String followUpDate;
  final String followUpReason;
  final bool noFollowUp;
  final String feeRupees;
  final AutosaveStatus autosaveStatus;
  final String? lastSavedHHMM;

  /// Section 1 tick: requires a non-empty diagnosis (enforced on server too).
  bool get hasDiagnosisTick => diagnosis.trim().isNotEmpty;

  /// Section 4 tick: requires >= 1 named medicine OR explicit noMedicines choice.
  bool get hasMedicinesTick =>
      noMedicines || medicines.any((m) => m.medicine.trim().isNotEmpty);

  /// Section 5 tick: requires followUpDate OR explicit noFollowUp choice.
  bool get hasFollowUpTick => noFollowUp || followUpDate.trim().isNotEmpty;

  /// Section 6 tick: true once the active visit version is Finalised.
  bool get isFinalisedTick => visit?.isFinalised == true;

  /// Validates all required sections before calling finaliseVisit.
  String? validateForFinalise() {
    if (!hasDiagnosisTick) return 'Diagnosis is required before finalising.';
    if (!hasMedicinesTick) {
      return 'Add at least one medicine or select "No medicines this visit".';
    }
    if (!hasFollowUpTick) {
      return 'Select a follow-up date or choose "No follow-up planned".';
    }
    return null;
  }

  ConsultationDraft copyWith({
    Visit? visit,
    List<LesionPin>? pins,
    String? complaint,
    String? duration,
    String? diagnosis,
    String? clinicalNotes,
    List<RxMedicine>? medicines,
    bool? noMedicines,
    String? followUpDate,
    String? followUpReason,
    bool? noFollowUp,
    String? feeRupees,
    AutosaveStatus? autosaveStatus,
    String? lastSavedHHMM,
  }) {
    return ConsultationDraft(
      visit: visit ?? this.visit,
      pins: pins ?? this.pins,
      complaint: complaint ?? this.complaint,
      duration: duration ?? this.duration,
      diagnosis: diagnosis ?? this.diagnosis,
      clinicalNotes: clinicalNotes ?? this.clinicalNotes,
      medicines: medicines ?? this.medicines,
      noMedicines: noMedicines ?? this.noMedicines,
      followUpDate: followUpDate ?? this.followUpDate,
      followUpReason: followUpReason ?? this.followUpReason,
      noFollowUp: noFollowUp ?? this.noFollowUp,
      feeRupees: feeRupees ?? this.feeRupees,
      autosaveStatus: autosaveStatus ?? this.autosaveStatus,
      lastSavedHHMM: lastSavedHHMM ?? this.lastSavedHHMM,
    );
  }
}

/// Manages per-patient [ConsultationDraft] instances.
class ConsultationDraftNotifier
    extends StateNotifier<Map<String, ConsultationDraft>> {
  ConsultationDraftNotifier() : super(const {});

  ConsultationDraft forPatient(String patientId) =>
      state[patientId] ?? const ConsultationDraft();

  void update(
    String patientId,
    ConsultationDraft Function(ConsultationDraft) fn,
  ) {
    final current = forPatient(patientId);
    state = {...state, patientId: fn(current)};
  }

  void clear(String patientId) {
    final next = {...state};
    next.remove(patientId);
    state = next;
  }
}

/// Riverpod provider preserving unsaved consultation drafts across navigation.
final consultationDraftProvider =
    StateNotifierProvider<
      ConsultationDraftNotifier,
      Map<String, ConsultationDraft>
    >((ref) => ConsultationDraftNotifier());
