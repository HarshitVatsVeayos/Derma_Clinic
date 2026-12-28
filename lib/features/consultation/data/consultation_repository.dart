// File: lib/features/consultation/data/consultation_repository.dart
// Purpose: Repository for Visit, LesionPin (create/edit/delete + persistent lesionCode
// across visits), Prescription, Finalisation, Addenda, and getPrintablePrescription.
// Used by: consultation_page.dart and print_rx_page.dart.
// Security note: Server enforces Doctor-only clinical writes and Finalised locking.

import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../domain/consultation_models.dart';

/// Provides [ConsultationRepository] to Consultation & Print Rx screens.
final consultationRepositoryProvider = Provider<ConsultationRepository>((ref) {
  return ConsultationRepository(AppSyncClient());
});

/// Handles Visit, LesionPin, and Prescription GraphQL operations.
class ConsultationRepository {
  ConsultationRepository(this._client);
  final AppSyncClient _client;

  /// Starts a new Draft visit for [patientId].
  Future<Visit> startVisit({
    required String patientId,
    String? queueEntryId,
  }) async {
    const doc = r'''
      mutation StartVisit($patientId: String!, $queueEntryId: String) {
        startVisit(patientId: $patientId, queueEntryId: $queueEntryId)
      }
    ''';
    final data = await _client.mutate(
      'startVisit',
      doc,
      variables: {'patientId': patientId, 'queueEntryId': queueEntryId},
    );
    return Visit.fromJson(data as Map<String, dynamic>);
  }

  /// Saves updates to a Draft visit (never writes payments).
  Future<Visit> saveVisitDraft({
    required String visitId,
    String? chiefComplaint,
    String? complaintDuration,
    String? diagnosis,
    String? clinicalNotes,
    String? followUpDate,
    String? followUpReason,
    bool? noMedicines,
    bool? noFollowUp,
    double? bsaPercent,
  }) async {
    const doc = r'''
      mutation SaveVisitDraft(
        $visitId: String!,
        $chiefComplaint: String,
        $complaintDuration: String,
        $diagnosis: String,
        $clinicalNotes: String,
        $followUpDate: String,
        $followUpReason: String,
        $noMedicines: Boolean,
        $noFollowUp: Boolean,
        $bsaPercent: Float
      ) {
        saveVisitDraft(
          visitId: $visitId,
          chiefComplaint: $chiefComplaint,
          complaintDuration: $complaintDuration,
          diagnosis: $diagnosis,
          clinicalNotes: $clinicalNotes,
          followUpDate: $followUpDate,
          followUpReason: $followUpReason,
          noMedicines: $noMedicines,
          noFollowUp: $noFollowUp,
          bsaPercent: $bsaPercent
        )
      }
    ''';
    final data = await _client.mutate(
      'saveVisitDraft',
      doc,
      variables: {
        'visitId': visitId,
        'chiefComplaint': chiefComplaint,
        'complaintDuration': complaintDuration,
        'diagnosis': diagnosis,
        'clinicalNotes': clinicalNotes,
        'followUpDate': followUpDate,
        'followUpReason': followUpReason,
        'noMedicines': noMedicines,
        'noFollowUp': noFollowUp,
        'bsaPercent': bsaPercent,
      },
    );
    return Visit.fromJson(data as Map<String, dynamic>);
  }

  /// Finalises a visit, locking Visit, Prescription, and LesionPins on the server.
  Future<Visit> finaliseVisit({
    required String visitId,
    required String diagnosis,
    String? followUpDate,
    String? followUpReason,
    bool? noMedicines,
    bool? noFollowUp,
  }) async {
    const doc = r'''
      mutation FinaliseVisit(
        $visitId: String!,
        $diagnosis: String,
        $followUpDate: String,
        $followUpReason: String,
        $noMedicines: Boolean,
        $noFollowUp: Boolean
      ) {
        finaliseVisit(
          visitId: $visitId,
          diagnosis: $diagnosis,
          followUpDate: $followUpDate,
          followUpReason: $followUpReason,
          noMedicines: $noMedicines,
          noFollowUp: $noFollowUp
        )
      }
    ''';
    final data = await _client.mutate(
      'finaliseVisit',
      doc,
      variables: {
        'visitId': visitId,
        'diagnosis': diagnosis,
        'followUpDate': followUpDate,
        'followUpReason': followUpReason,
        'noMedicines': noMedicines,
        'noFollowUp': noFollowUp,
      },
    );
    return Visit.fromJson(data as Map<String, dynamic>);
  }

  /// Creates an atomic v2+ Draft amendment from a Finalised visit (Doctor-only).
  Future<Visit> amendVisit(String visitId) async {
    const doc = r'''
      mutation AmendVisit($visitId: String!) {
        amendVisit(visitId: $visitId)
      }
    ''';
    final data = await _client.mutate(
      'amendVisit',
      doc,
      variables: {'visitId': visitId},
    );
    return Visit.fromJson(data as Map<String, dynamic>);
  }

  /// Appends a dated addendum to an already-Finalised visit.
  Future<void> addAddendum({
    required String visitId,
    required String text,
  }) async {
    const doc = r'''
      mutation AddAddendum($visitId: String!, $text: String!) {
        addVisitAddendum(visitId: $visitId, text: $text)
      }
    ''';
    await _client.mutate(
      'addVisitAddendum',
      doc,
      variables: {'visitId': visitId, 'text': text},
    );
  }

  /// Fetches a Visit by [visitId] (Doctor-only on server; includes patientId).
  Future<Visit?> fetchVisit(String visitId) async {
    const doc = r'''
      query FetchVisit($visitId: String!) {
        fetchVisit(visitId: $visitId)
      }
    ''';
    final data = await _client.query(
      'fetchVisit',
      doc,
      variables: {'visitId': visitId},
    );
    if (data is! Map<String, dynamic>) return null;
    final rawVisit = data['visit'];
    if (rawVisit is Map<String, dynamic>) return Visit.fromJson(rawVisit);
    return Visit.fromJson(data);
  }

  /// Creates or updates a LesionPin with normalized 0..1 coordinates and persistent [lesionCode].
  Future<LesionPin> upsertLesionPin({
    required String visitId,
    String? pinId,
    String? lesionCode,
    required String zoneCode,
    required String side,
    required double x,
    required double y,
    required String lesionType,
    required String severity,
    required String symptom,
    required double extentPercent,
  }) async {
    const doc = r'''
      mutation UpsertPin(
        $visitId: String!,
        $pinId: String,
        $lesionCode: String,
        $zoneCode: String!,
        $side: String!,
        $x: Float!,
        $y: Float!,
        $lesionType: String!,
        $severity: String!,
        $symptom: String!,
        $extentPercent: Float
      ) {
        upsertLesionPin(
          visitId: $visitId,
          pinId: $pinId,
          lesionCode: $lesionCode,
          zoneCode: $zoneCode,
          side: $side,
          x: $x,
          y: $y,
          lesionType: $lesionType,
          severity: $severity,
          symptom: $symptom,
          extentPercent: $extentPercent
        )
      }
    ''';
    final data = await _client.mutate(
      'upsertLesionPin',
      doc,
      variables: {
        'visitId': visitId,
        'pinId': pinId,
        'lesionCode': lesionCode,
        'zoneCode': zoneCode,
        'side': side,
        'x': x,
        'y': y,
        'lesionType': lesionType,
        'severity': severity,
        'symptom': symptom,
        'extentPercent': extentPercent,
      },
    );
    return LesionPin.fromJson(data as Map<String, dynamic>);
  }

  /// Deletes a LesionPin from a Draft visit.
  Future<void> removeLesionPin(String pinId) async {
    const doc = r'''
      mutation RemovePin($pinId: String!) {
        removeLesionPin(pinId: $pinId)
      }
    ''';
    await _client.mutate('removeLesionPin', doc, variables: {'pinId': pinId});
  }

  /// Lists all LesionPins for [visitId].
  Future<List<LesionPin>> fetchLesionPins(String visitId) async {
    const doc = r'''
      query FetchPins($visitId: String!) {
        fetchLesionPins(visitId: $visitId)
      }
    ''';
    final data = await _client.query(
      'fetchLesionPins',
      doc,
      variables: {'visitId': visitId},
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(LesionPin.fromJson)
        .toList();
  }

  /// Lists all historical LesionPins for [patientId] across visits to preserve lesionCode IDs.
  Future<List<LesionPin>> fetchPatientLesions(String patientId) async {
    const doc = r'''
      query FetchPatientLesions($patientId: String!) {
        fetchPatientLesions(patientId: $patientId)
      }
    ''';
    final data = await _client.query(
      'fetchPatientLesions',
      doc,
      variables: {'patientId': patientId},
    );
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(LesionPin.fromJson)
        .toList();
  }

  /// Lists a patient's visits and lesion pins across visits (Doctor & Assistant only).
  Future<({List<Visit> visits, List<LesionPin> pins})> fetchPatientTimeline(
    String patientId,
  ) async {
    const doc = r'''
      query FetchTimeline($patientId: String!) {
        fetchPatientTimeline(patientId: $patientId)
      }
    ''';
    final data =
        await _client.query(
              'fetchPatientTimeline',
              doc,
              variables: {'patientId': patientId},
            )
            as Map<String, dynamic>;
    final rawVisits = (data['visits'] as List?) ?? const [];
    final rawPins = (data['pins'] as List?) ?? const [];
    return (
      visits: rawVisits
          .whereType<Map<String, dynamic>>()
          .map(Visit.fromJson)
          .toList(),
      pins: rawPins
          .whereType<Map<String, dynamic>>()
          .map(LesionPin.fromJson)
          .toList(),
    );
  }

  /// Saves medicines for a Draft visit.
  Future<void> upsertPrescription({
    required String visitId,
    required List<RxMedicine> items,
    String? followUpDate,
  }) async {
    const doc = r'''
      mutation UpsertRx($visitId: String!, $items: AWSJSON!, $followUpDate: String) {
        upsertPrescription(visitId: $visitId, items: $items, followUpDate: $followUpDate)
      }
    ''';
    await _client.mutate(
      'upsertPrescription',
      doc,
      variables: {
        'visitId': visitId,
        'items': jsonEncode(items.map((e) => e.toJson()).toList()),
        'followUpDate': followUpDate,
      },
    );
  }

  /// Fetches the printable prescription for a Finalised visit (Doctor & Reception).
  Future<PrintablePrescription> getPrintablePrescription(String visitId) async {
    const doc = r'''
      query PrintRx($visitId: String!) {
        getPrintablePrescription(visitId: $visitId)
      }
    ''';
    final data = await _client.query(
      'getPrintablePrescription',
      doc,
      variables: {'visitId': visitId},
    );
    return PrintablePrescription.fromJson(data as Map<String, dynamic>);
  }
}
