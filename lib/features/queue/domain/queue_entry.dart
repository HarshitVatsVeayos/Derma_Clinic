// File: lib/features/queue/domain/queue_entry.dart
// Purpose: Domain models for today's IST QueueEntry, Appointment, IST date helper,
// and pure queue rules (duplicate prevention and single InConsultation transition).
// Used by: queue_repository.dart, queue_page.dart, and unit tests.
// Security note: Contains only non-sensitive visit token/status and IDs.

/// Returns the YYYY-MM-DD date in Indian Standard Time (IST, UTC+05:30).
String todayIstDate([DateTime? nowUtc]) {
  final base = (nowUtc ?? DateTime.now().toUtc()).add(
    const Duration(hours: 5, minutes: 30),
  );
  final m = base.month.toString().padLeft(2, '0');
  final d = base.day.toString().padLeft(2, '0');
  return '${base.year}-$m-$d';
}

/// Pure queue business rules shared with unit tests.
class QueueRules {
  QueueRules._();

  /// Returns true if [patientId] already has an active (non-Done) entry on [istDate].
  static bool hasDuplicateActiveEntry(
    List<QueueEntry> entries,
    String patientId,
    String istDate,
  ) {
    return entries.any(
      (q) =>
          q.patientId == patientId &&
          q.visitDate == istDate &&
          q.status != 'Done',
    );
  }

  /// Returns a new list with [entryId] updated to [nextStatus].
  /// When [nextStatus] is 'InConsultation', any other active 'InConsultation' entry
  /// for the same day returns to 'Waiting'.
  static List<QueueEntry> applyStatusTransition(
    List<QueueEntry> entries,
    String entryId,
    String nextStatus,
  ) {
    return entries.map((q) {
      if (q.id == entryId) {
        return q.copyWith(status: nextStatus);
      }
      if (nextStatus == 'InConsultation' && q.status == 'InConsultation') {
        return q.copyWith(status: 'Waiting');
      }
      return q;
    }).toList();
  }
}

/// Represents a single patient entry in today's clinic visit queue.
class QueueEntry {
  const QueueEntry({
    required this.id,
    required this.clinicId,
    required this.patientId,
    this.patientName = '',
    this.patientCode = '',
    required this.tokenNumber,
    required this.visitDate,
    required this.visitTime,
    required this.status,
    required this.ownershipMode,
  });

  final String id;
  final String clinicId;
  final String patientId;
  final String patientName;
  final String patientCode;
  final int tokenNumber;
  final String visitDate;
  final String visitTime;
  final String status;
  final String ownershipMode;

  /// Human-readable status label ('In consultation' instead of 'InConsultation').
  String get statusLabel =>
      status == 'InConsultation' ? 'In consultation' : status;

  QueueEntry copyWith({String? status}) {
    return QueueEntry(
      id: id,
      clinicId: clinicId,
      patientId: patientId,
      patientName: patientName,
      patientCode: patientCode,
      tokenNumber: tokenNumber,
      visitDate: visitDate,
      visitTime: visitTime,
      status: status ?? this.status,
      ownershipMode: ownershipMode,
    );
  }

  /// Creates a [QueueEntry] from a JSON map returned by AppSync.
  factory QueueEntry.fromJson(Map<String, dynamic> json) {
    return QueueEntry(
      id: (json['id'] ?? '').toString(),
      clinicId: (json['clinicId'] ?? '').toString(),
      patientId: (json['patientId'] ?? '').toString(),
      patientName: (json['patientName'] ?? '').toString(),
      patientCode: (json['patientCode'] ?? '').toString(),
      tokenNumber: (json['tokenNumber'] as num?)?.toInt() ?? 0,
      visitDate: (json['visitDate'] ?? '').toString(),
      visitTime: (json['visitTime'] ?? '').toString(),
      status: (json['status'] ?? 'Waiting').toString(),
      ownershipMode: (json['ownershipMode'] ?? 'ReceptionLed').toString(),
    );
  }
}

/// Represents a booked patient appointment awaiting check-in.
class Appointment {
  const Appointment({
    required this.id,
    required this.patientId,
    this.patientName = '',
    this.patientCode = '',
    required this.appointmentDate,
    required this.appointmentTime,
    required this.status,
  });

  final String id;
  final String patientId;
  final String patientName;
  final String patientCode;
  final String appointmentDate;
  final String appointmentTime;
  final String status;

  /// Human-readable patient label (`Name (P-0001)`), avoiding raw UUIDs.
  String get displayName {
    final name = patientName.trim().isNotEmpty ? patientName.trim() : 'Patient';
    return patientCode.trim().isNotEmpty ? '$name ($patientCode)' : name;
  }

  factory Appointment.fromJson(Map<String, dynamic> json) {
    return Appointment(
      id: (json['id'] ?? '').toString(),
      patientId: (json['patientId'] ?? '').toString(),
      patientName: (json['patientName'] ?? '').toString(),
      patientCode: (json['patientCode'] ?? '').toString(),
      appointmentDate: (json['appointmentDate'] ?? '').toString(),
      appointmentTime: (json['appointmentTime'] ?? '').toString(),
      status: (json['status'] ?? 'Booked').toString(),
    );
  }
}
