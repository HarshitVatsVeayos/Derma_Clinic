// File: lib/features/consultation/presentation/consultation_draft_provider.dart
// Purpose: Holds unsaved consultation drafts per patientId in Riverpod so doctors
// never lose Complaint, Body pins, Diagnosis, or Medicines when moving between steps
// or switching tabs before finalising.
// Used by: consultation_page.dart.
// Security note: In-memory only; cleared when a visit is finalised or cleared.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/consultation_models.dart';

/// In-memory draft state for a single patient's ongoing consultation.
class ConsultationDraft {
  const ConsultationDraft({
    this.step = 0,
    this.visit,
    this.pins = const [],
    this.complaint = '',
    this.duration = '',
    this.diagnosis = '',
    this.clinicalNotes = '',
    this.medicines = const [RxMedicine(medicine: '', doseAndDuration: '')],
    this.followUpDate = '',
    this.feeRupees = '500',
    this.paidRupees = '0',
  });

  final int step;
  final Visit? visit;
  final List<LesionPin> pins;
  final String complaint;
  final String duration;
  final String diagnosis;
  final String clinicalNotes;
  final List<RxMedicine> medicines;
  final String followUpDate;
  final String feeRupees;
  final String paidRupees;

  ConsultationDraft copyWith({
    int? step,
    Visit? visit,
    List<LesionPin>? pins,
    String? complaint,
    String? duration,
    String? diagnosis,
    String? clinicalNotes,
    List<RxMedicine>? medicines,
    String? followUpDate,
    String? feeRupees,
    String? paidRupees,
  }) {
    return ConsultationDraft(
      step: step ?? this.step,
      visit: visit ?? this.visit,
      pins: pins ?? this.pins,
      complaint: complaint ?? this.complaint,
      duration: duration ?? this.duration,
      diagnosis: diagnosis ?? this.diagnosis,
      clinicalNotes: clinicalNotes ?? this.clinicalNotes,
      medicines: medicines ?? this.medicines,
      followUpDate: followUpDate ?? this.followUpDate,
      feeRupees: feeRupees ?? this.feeRupees,
      paidRupees: paidRupees ?? this.paidRupees,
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

/// Riverpod provider preserving unsaved consultation drafts across steps & navigation.
final consultationDraftProvider =
    StateNotifierProvider<
      ConsultationDraftNotifier,
      Map<String, ConsultationDraft>
    >((ref) => ConsultationDraftNotifier());
