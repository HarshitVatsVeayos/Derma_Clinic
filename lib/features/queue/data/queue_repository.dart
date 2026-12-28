// File: lib/features/queue/data/queue_repository.dart
// Purpose: Repository for paginated today's IST queue, adding to queue, status
// transitions, and booking/checking in appointments via AppSync.
// Used by: queue_page.dart and patient_edit_sheet.dart.
// Security note: Clinic isolation and duplicate prevention are enforced on the server.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../../patients/domain/patient.dart';
import '../domain/queue_entry.dart';

/// Provides [QueueRepository] to Queue and Patient UI providers.
final queueRepositoryProvider = Provider<QueueRepository>((ref) {
  return QueueRepository(AppSyncClient());
});

/// Handles all Queue and Appointment GraphQL queries and mutations.
class QueueRepository {
  QueueRepository(this._client);
  final AppSyncClient _client;

  /// Fetches a paginated page of today's IST queue entries.
  Future<PagedResult<QueueEntry>> fetchQueue({
    int limit = 25,
    String? nextToken,
  }) async {
    const doc = r'''
      query FetchQueue($limit: Int, $nextToken: String) {
        fetchQueue(limit: $limit, nextToken: $nextToken)
      }
    ''';
    final data =
        await _client.query(
              'fetchQueue',
              doc,
              variables: {'limit': limit, 'nextToken': nextToken},
            )
            as Map<String, dynamic>;
    final rawItems = (data['items'] as List?) ?? const [];
    return PagedResult(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(QueueEntry.fromJson)
          .toList(),
      nextToken: data['nextToken'] as String?,
    );
  }

  /// Adds [patientId] to today's IST queue. Rejects duplicates on server.
  Future<QueueEntry> addToQueue({
    required String patientId,
    required String visitTime,
    String ownershipMode = 'ReceptionLed',
  }) async {
    const doc = r'''
      mutation AddToQueue($patientId: String!, $visitTime: String!, $ownershipMode: String) {
        addToQueue(patientId: $patientId, visitTime: $visitTime, ownershipMode: $ownershipMode)
      }
    ''';
    final data = await _client.mutate(
      'addToQueue',
      doc,
      variables: {
        'patientId': patientId,
        'visitTime': visitTime,
        'ownershipMode': ownershipMode,
      },
    );
    return QueueEntry.fromJson(data as Map<String, dynamic>);
  }

  /// Updates a queue entry status ('Waiting', 'InConsultation', or 'Done').
  Future<QueueEntry> updateStatus({
    required String queueEntryId,
    required String status,
  }) async {
    const doc = r'''
      mutation UpdateQueueStatus($queueEntryId: String!, $status: String!) {
        updateQueueStatus(queueEntryId: $queueEntryId, status: $status)
      }
    ''';
    final data = await _client.mutate(
      'updateQueueStatus',
      doc,
      variables: {'queueEntryId': queueEntryId, 'status': status},
    );
    return QueueEntry.fromJson(data as Map<String, dynamic>);
  }

  /// Books an appointment for [patientId] on [appointmentDate] (YYYY-MM-DD >= today IST).
  Future<Appointment> bookAppointment({
    required String patientId,
    required String appointmentDate,
    required String appointmentTime,
  }) async {
    const doc = r'''
      mutation BookAppt($patientId: String!, $appointmentDate: String!, $appointmentTime: String!) {
        bookAppointment(
          patientId: $patientId,
          appointmentDate: $appointmentDate,
          appointmentTime: $appointmentTime
        )
      }
    ''';
    final data = await _client.mutate(
      'bookAppointment',
      doc,
      variables: {
        'patientId': patientId,
        'appointmentDate': appointmentDate,
        'appointmentTime': appointmentTime,
      },
    );
    return Appointment.fromJson(data as Map<String, dynamic>);
  }

  /// Fetches all booked appointments for the clinic.
  Future<List<Appointment>> fetchAppointments() async {
    const doc = 'query FetchAppts { fetchAppointments }';
    final data = await _client.query('fetchAppointments', doc);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Appointment.fromJson)
        .toList();
  }

  /// Checks in [appointmentId] and adds the patient to today's IST queue.
  Future<void> checkInAppointment(String appointmentId) async {
    const doc = r'''
      mutation CheckIn($appointmentId: String!) {
        checkInAppointment(appointmentId: $appointmentId)
      }
    ''';
    await _client.mutate(
      'checkInAppointment',
      doc,
      variables: {'appointmentId': appointmentId},
    );
  }

  /// Updates the clinic queue ownership mode ('ReceptionLed' or 'DoctorLed'). Doctor-only.
  Future<String> setQueueOwnershipMode(String mode) async {
    const doc = r'''
      mutation SetQueueOwnershipMode($mode: String!) {
        setQueueOwnershipMode(mode: $mode)
      }
    ''';
    final data = await _client.mutate(
      'setQueueOwnershipMode',
      doc,
      variables: {'mode': mode},
    );
    if (data is Map<String, dynamic>) {
      return (data['queueOwnershipMode'] ?? mode).toString();
    }
    return mode;
  }
}
