// File: lib/features/dashboard/domain/dashboard_metrics_engine.dart
// Purpose: Pure, deterministic metrics engine for Doctor Analytics Dashboard:
// IST date bucketing (weekly, monthly, quarterly), integer paise net revenue
// (payments - refunds), distinct today's patients, and null-vs-zero future rules.
// Used by: dashboard tests and client-side drill-down/preview helpers.
// Security note: Pure calculation logic; server computes authoritative clinic metrics.

import 'dashboard_models.dart';

/// Pure metrics engine matching server `dashboard.ts` rules.
class DashboardMetricsEngine {
  const DashboardMetricsEngine._();

  /// Converts a UTC [DateTime] to YYYY-MM-DD in Asia/Kolkata (UTC+5:30).
  static String toIstDateString(DateTime utcOrLocal) {
    final ist = utcOrLocal.toUtc().add(const Duration(hours: 5, minutes: 30));
    final y = ist.year.toString().padLeft(4, '0');
    final m = ist.month.toString().padLeft(2, '0');
    final d = ist.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Computes net revenue in integer paise (`sum(payments) - sum(refunds)`).
  static int computeNetRevenuePaise(Iterable<DashboardReceiptEntry> entries) {
    var total = 0;
    for (final e in entries) {
      total += e.isRefund ? -e.amountPaise.abs() : e.amountPaise;
    }
    return total;
  }

  /// Counts distinct `patientId` entries for today's IST queue.
  static int countDistinctPatients(Iterable<DashboardQueueItem> queueEntries) {
    return queueEntries.map((e) => e.patientId).toSet().length;
  }

  /// Builds time-series buckets for [window] around [referenceIstDate] relative to [todayIstDate].
  /// Future buckets have `visitCount == null` and `revenuePaise == null`.
  static List<DashboardBucket> buildBuckets({
    required DashboardWindow window,
    required String referenceIstDate,
    required String todayIstDate,
    List<DashboardVisitEntry> visits = const [],
    List<DashboardReceiptEntry> receipts = const [],
  }) {
    final defs = _bucketDefs(window, referenceIstDate, todayIstDate);
    return defs.map((d) {
      if (d.isFuture) {
        return DashboardBucket(
          key: d.key,
          label: d.label,
          startDate: d.startDate,
          endDate: d.endDate,
          isFuture: true,
          isPartial: false,
          visitCount: null,
          revenuePaise: null,
        );
      }

      final bucketVisits = visits
          .where(
            (v) =>
                v.visitDate.compareTo(d.startDate) >= 0 &&
                v.visitDate.compareTo(d.endDate) <= 0,
          )
          .toList();

      final bucketReceipts = receipts.where((r) {
        final day = r.paidAt.length >= 10
            ? toIstDateString(DateTime.parse(r.paidAt))
            : r.paidAt;
        return day.compareTo(d.startDate) >= 0 && day.compareTo(d.endDate) <= 0;
      }).toList();

      return DashboardBucket(
        key: d.key,
        label: d.label,
        startDate: d.startDate,
        endDate: d.endDate,
        isFuture: false,
        isPartial: d.isPartial,
        visitCount: bucketVisits.length,
        revenuePaise: computeNetRevenuePaise(bucketReceipts),
        visits: bucketVisits,
        receipts: bucketReceipts,
      );
    }).toList();
  }

  static List<_BucketDef> _bucketDefs(
    DashboardWindow window,
    String refYmd,
    String todayYmd,
  ) {
    final parts = refYmd.split('-').map(int.parse).toList();
    final y = parts[0];
    final m = parts[1];
    final d = parts[2];

    if (window == DashboardWindow.weekly) {
      final dt = DateTime.utc(y, m, d);
      final dow = dt.weekday - 1; // 0 = Mon .. 6 = Sun
      final mon = dt.subtract(Duration(days: dow));
      const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return List.generate(7, (i) {
        final day = mon.add(Duration(days: i));
        final ymd = _fmt(day);
        return _BucketDef(
          key: ymd,
          label: names[i],
          startDate: ymd,
          endDate: ymd,
          isFuture: ymd.compareTo(todayYmd) > 0,
          isPartial: ymd == todayYmd,
        );
      });
    }

    if (window == DashboardWindow.monthly) {
      final last = DateTime.utc(y, m + 1, 0).day;
      final ranges = [
        [1, 6],
        [7, 13],
        [14, 20],
        [21, 27],
        [28, last],
      ];
      final mm = m.toString().padLeft(2, '0');
      return ranges.map((r) {
        final s = r[0].toString().padLeft(2, '0');
        final e = r[1].toString().padLeft(2, '0');
        final start = '$y-$mm-$s';
        final end = '$y-$mm-$e';
        return _BucketDef(
          key: '${r[0]}-${r[1]}',
          label: '${r[0]}–${r[1]}',
          startDate: start,
          endDate: end,
          isFuture: start.compareTo(todayYmd) > 0,
          isPartial:
              start.compareTo(todayYmd) <= 0 && todayYmd.compareTo(end) <= 0,
        );
      }).toList();
    }

    // Quarterly: 3 calendar months containing refYmd
    final qStartMonth = ((m - 1) ~/ 3) * 3 + 1;
    const monthNames = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return List.generate(3, (offset) {
      final mo = qStartMonth + offset;
      final last = DateTime.utc(y, mo + 1, 0).day;
      final mm = mo.toString().padLeft(2, '0');
      final start = '$y-$mm-01';
      final end = '$y-$mm-${last.toString().padLeft(2, '0')}';
      return _BucketDef(
        key: '$y-$mm',
        label: monthNames[mo - 1],
        startDate: start,
        endDate: end,
        isFuture: start.compareTo(todayYmd) > 0,
        isPartial:
            start.compareTo(todayYmd) <= 0 && todayYmd.compareTo(end) <= 0,
      );
    });
  }

  static String _fmt(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

class _BucketDef {
  const _BucketDef({
    required this.key,
    required this.label,
    required this.startDate,
    required this.endDate,
    required this.isFuture,
    required this.isPartial,
  });

  final String key;
  final String label;
  final String startDate;
  final String endDate;
  final bool isFuture;
  final bool isPartial;
}
