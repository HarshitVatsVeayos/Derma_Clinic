// File: lib/features/queue/domain/queue_entry.dart
// Purpose: Domain model for today's visit queue entries.
// Used by: queue_repository.dart and queue_page.dart.
// Security note: Contains only non-sensitive visit token/status and IDs.

/// Represents a single patient entry in today's clinic visit queue.
class QueueEntry {
  const QueueEntry({
    required this.id,
    required this.clinicId,
    required this.patientId,
    required this.tokenNumber,
    required this.visitDate,
    required this.visitTime,
    required this.status,
    required this.ownershipMode,
  });

  final String id;
  final String clinicId;
  final String patientId;
  final int tokenNumber;
  final String visitDate;
  final String visitTime;
  final String status;
  final String ownershipMode;

  /// Creates a [QueueEntry] from a JSON map returned by AppSync.
  factory QueueEntry.fromJson(Map<String, dynamic> json) {
    return QueueEntry(
      id: (json['id'] ?? '').toString(),
      clinicId: (json['clinicId'] ?? '').toString(),
      patientId: (json['patientId'] ?? '').toString(),
      tokenNumber: (json['tokenNumber'] as num?)?.toInt() ?? 0,
      visitDate: (json['visitDate'] ?? '').toString(),
      visitTime: (json['visitTime'] ?? '').toString(),
      status: (json['status'] ?? 'Waiting').toString(),
      ownershipMode: (json['ownershipMode'] ?? 'ReceptionLed').toString(),
    );
  }
}
