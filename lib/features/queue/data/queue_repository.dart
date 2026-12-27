// File: lib/features/queue/data/queue_repository.dart
// Purpose: Repository for fetching and updating today's clinic visit queue
// through the server-enforced AppSync API.
// Used by: queue_page.dart via Riverpod provider.
// Security note: Clinic isolation is enforced on the server via Cognito JWT.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../domain/queue_entry.dart';

/// Provides [QueueRepository] to Queue UI providers.
final queueRepositoryProvider = Provider<QueueRepository>((ref) {
  return QueueRepository(AppSyncClient());
});

/// Handles all Queue GraphQL queries and mutations.
class QueueRepository {
  QueueRepository(this._client);
  final AppSyncClient _client;

  /// Fetches all queue entries for the signed-in user's clinic.
  Future<List<QueueEntry>> fetchQueue() async {
    const doc = r'''
      query FetchQueue {
        fetchQueue
      }
    ''';
    final data = await _client.query('fetchQueue', doc);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(QueueEntry.fromJson)
        .toList();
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
}
