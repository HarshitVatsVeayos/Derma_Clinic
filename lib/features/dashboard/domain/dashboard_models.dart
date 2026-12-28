// File: lib/features/dashboard/domain/dashboard_models.dart
// Purpose: Domain models for the Doctor-only Analytics Dashboard (KPIs, IST time-series
// buckets, drill-down visits/receipts, queue snapshot, and 6 switchable templates).
// Used by: dashboard_metrics_engine.dart, dashboard_repository.dart, and dashboard layouts.
// Security note: Doctor-only data; never exposed to Reception, Assistant, Billing, or Admin.

/// All 6 Doctor-only dashboard layout templates (adapted from dental to derma).
enum DashboardTemplate {
  practiceOverview('practice_overview', 'Practice Overview'),
  frontDeskHandoff('front_desk_handoff', 'Front-Desk Handoff'),
  consultFocus('consult_focus', 'Consult Focus'),
  collectionsDesk('collections_desk', 'Collections Desk'),
  quarterlyReview('quarterly_review', 'Quarterly Review'),
  compactDayList('compact_day_list', 'Compact Day List');

  const DashboardTemplate(this.key, this.label);
  final String key;
  final String label;

  /// Parses a stored template key, defaulting to [DashboardTemplate.practiceOverview].
  static DashboardTemplate fromKey(String? key) {
    for (final t in DashboardTemplate.values) {
      if (t.key == key) return t;
    }
    return DashboardTemplate.practiceOverview;
  }
}

/// Reporting window options in Asia/Kolkata (IST).
enum DashboardWindow {
  weekly('weekly', 'Weekly'),
  monthly('monthly', 'Monthly'),
  quarterly('quarterly', 'Quarterly');

  const DashboardWindow(this.key, this.label);
  final String key;
  final String label;
}

class DashboardVisitEntry {
  const DashboardVisitEntry({
    required this.visitId,
    required this.patientId,
    required this.patientName,
    required this.patientCode,
    required this.visitDate,
    required this.diagnosis,
    required this.status,
  });

  final String visitId;
  final String patientId;
  final String patientName;
  final String patientCode;
  final String visitDate;
  final String diagnosis;
  final String status;

  factory DashboardVisitEntry.fromJson(Map<String, dynamic> json) {
    return DashboardVisitEntry(
      visitId: (json['visitId'] ?? '') as String,
      patientId: (json['patientId'] ?? '') as String,
      patientName: (json['patientName'] ?? 'Patient') as String,
      patientCode: (json['patientCode'] ?? '') as String,
      visitDate: (json['visitDate'] ?? '') as String,
      diagnosis: (json['diagnosis'] ?? '') as String,
      status: (json['status'] ?? 'Draft') as String,
    );
  }
}

class DashboardReceiptEntry {
  const DashboardReceiptEntry({
    required this.paymentId,
    required this.receiptCode,
    required this.patientName,
    required this.amountPaise,
    required this.mode,
    required this.paidAt,
    required this.isRefund,
    this.patientId = '',
    this.billId = '',
  });

  final String paymentId;
  final String receiptCode;
  final String patientName;
  final int amountPaise;
  final String mode;
  final String paidAt;
  final bool isRefund;
  final String patientId;
  final String billId;

  factory DashboardReceiptEntry.fromJson(Map<String, dynamic> json) {
    return DashboardReceiptEntry(
      paymentId: (json['paymentId'] ?? '') as String,
      receiptCode: (json['receiptCode'] ?? 'RC-0000') as String,
      patientName: (json['patientName'] ?? 'Patient') as String,
      amountPaise: (json['amountPaise'] as num?)?.toInt() ?? 0,
      mode: (json['mode'] ?? 'Cash') as String,
      paidAt: (json['paidAt'] ?? '') as String,
      isRefund: json['isRefund'] == true,
      patientId: (json['patientId'] ?? '') as String,
      billId: (json['billId'] ?? '') as String,
    );
  }
}

/// One time-series bucket (day, clipped month segment, or calendar month).
/// Future buckets have [visitCount] == null and [revenuePaise] == null (never 0).
class DashboardBucket {
  const DashboardBucket({
    required this.key,
    required this.label,
    required this.startDate,
    required this.endDate,
    required this.isFuture,
    required this.isPartial,
    required this.visitCount,
    required this.revenuePaise,
    this.visits = const [],
    this.receipts = const [],
  });

  final String key;
  final String label;
  final String startDate;
  final String endDate;
  final bool isFuture;
  final bool isPartial;
  final int? visitCount;
  final int? revenuePaise;
  final List<DashboardVisitEntry> visits;
  final List<DashboardReceiptEntry> receipts;

  factory DashboardBucket.fromJson(Map<String, dynamic> json) {
    return DashboardBucket(
      key: (json['key'] ?? '') as String,
      label: (json['label'] ?? '') as String,
      startDate: (json['startDate'] ?? '') as String,
      endDate: (json['endDate'] ?? '') as String,
      isFuture: json['isFuture'] == true,
      isPartial: json['isPartial'] == true,
      visitCount: (json['visitCount'] as num?)?.toInt(),
      revenuePaise: (json['revenuePaise'] as num?)?.toInt(),
      visits: (json['visits'] as List<dynamic>? ?? const [])
          .map(
            (e) => DashboardVisitEntry.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
      receipts: (json['receipts'] as List<dynamic>? ?? const [])
          .map(
            (e) => DashboardReceiptEntry.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
    );
  }
}

class DashboardQueueItem {
  const DashboardQueueItem({
    required this.queueEntryId,
    required this.patientId,
    required this.patientName,
    required this.patientCode,
    required this.age,
    required this.tokenNumber,
    required this.visitTime,
    required this.status,
  });

  final String queueEntryId;
  final String patientId;
  final String patientName;
  final String patientCode;
  final int age;
  final int tokenNumber;
  final String visitTime;
  final String status;

  factory DashboardQueueItem.fromJson(Map<String, dynamic> json) {
    return DashboardQueueItem(
      queueEntryId: (json['queueEntryId'] ?? '') as String,
      patientId: (json['patientId'] ?? '') as String,
      patientName: (json['patientName'] ?? 'Patient') as String,
      patientCode: (json['patientCode'] ?? '') as String,
      age: (json['age'] as num?)?.toInt() ?? 0,
      tokenNumber: (json['tokenNumber'] as num?)?.toInt() ?? 0,
      visitTime: (json['visitTime'] ?? '') as String,
      status: (json['status'] ?? 'Waiting') as String,
    );
  }
}

class DashboardMetricsData {
  const DashboardMetricsData({
    required this.todayIst,
    required this.window,
    required this.template,
    required this.queueOwnershipMode,
    required this.clinicName,
    required this.todayPatientsCount,
    required this.totalPatientsCount,
    required this.totalRevenuePaise,
    required this.todayQueue,
    required this.series,
    required this.latestReceipts,
  });

  final String todayIst;
  final DashboardWindow window;
  final DashboardTemplate template;
  final String queueOwnershipMode;
  final String clinicName;
  final int todayPatientsCount;
  final int totalPatientsCount;
  final int totalRevenuePaise;
  final List<DashboardQueueItem> todayQueue;
  final List<DashboardBucket> series;
  final List<DashboardReceiptEntry> latestReceipts;

  factory DashboardMetricsData.fromJson(Map<String, dynamic> json) {
    final winStr = (json['window'] ?? 'weekly') as String;
    final window = DashboardWindow.values.firstWhere(
      (w) => w.key == winStr,
      orElse: () => DashboardWindow.weekly,
    );
    return DashboardMetricsData(
      todayIst: (json['todayIst'] ?? '') as String,
      window: window,
      template: DashboardTemplate.fromKey(json['dashboardTemplate'] as String?),
      queueOwnershipMode:
          (json['queueOwnershipMode'] ?? 'ReceptionLed') as String,
      clinicName: (json['clinicName'] ?? 'VEAYOS Clinic') as String,
      todayPatientsCount: (json['todayPatientsCount'] as num?)?.toInt() ?? 0,
      totalPatientsCount: (json['totalPatientsCount'] as num?)?.toInt() ?? 0,
      totalRevenuePaise: (json['totalRevenuePaise'] as num?)?.toInt() ?? 0,
      todayQueue: (json['todayQueue'] as List<dynamic>? ?? const [])
          .map(
            (e) => DashboardQueueItem.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
      series: (json['series'] as List<dynamic>? ?? const [])
          .map(
            (e) =>
                DashboardBucket.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      latestReceipts: (json['latestReceipts'] as List<dynamic>? ?? const [])
          .map(
            (e) => DashboardReceiptEntry.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
    );
  }
}
