// File: lib/features/dashboard/presentation/dashboard_widgets.dart
// Purpose: Reusable KPI cards, interactive fl_chart visualizations (visits, collections,
// quarterly dual chart), drill-down modal, and 6-template picker dialog.
// Used by: dashboard_layouts.dart and dashboard_page.dart.
// Security note: Doctor-only analytics widgets; no secrets or raw tokens rendered.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../records/domain/billing_models.dart';
import '../domain/dashboard_models.dart';

/// Displays a single clinic KPI with optional highlight border.
class DashboardKpiCard extends StatelessWidget {
  const DashboardKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.accentColor,
    this.highlighted = false,
    this.leftBorderAccent = false,
  });

  final String label;
  final String value;
  final String subtitle;
  final Color accentColor;
  final bool highlighted;
  final bool leftBorderAccent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = highlighted
        ? accentColor
        : (isDark ? VeayosColors.darkBorder : VeayosColors.lightBorder);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: highlighted ? 1.8 : 1),
      ),
      child: Container(
        decoration: leftBorderAccent
            ? BoxDecoration(
                border: Border(left: BorderSide(color: accentColor, width: 4)),
                borderRadius: BorderRadius.circular(11),
              )
            : null,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: accentColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Interactive visits chart using fl_chart; tapping a point/bar opens drill-down.
class VisitsTrendChart extends StatelessWidget {
  const VisitsTrendChart({
    super.key,
    required this.buckets,
    required this.onTapBucket,
  });

  final List<DashboardBucket> buckets;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    final maxVal = buckets.fold<int>(
      4,
      (m, b) => (b.visitCount ?? 0) > m ? b.visitCount! : m,
    );
    final spots = <FlSpot>[];
    for (var i = 0; i < buckets.length; i++) {
      final v = buckets[i].visitCount;
      if (v != null) {
        spots.add(FlSpot(i.toDouble(), v.toDouble()));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 190,
          child: spots.isEmpty
              ? const Center(child: Text('No completed buckets yet.'))
              : LineChart(
                  LineChartData(
                    minX: 0,
                    maxX: (buckets.length - 1).toDouble().clamp(1, 31),
                    minY: 0,
                    maxY: (maxVal + 2).toDouble(),
                    gridData: const FlGridData(
                      show: true,
                      drawVerticalLine: false,
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (v, _) => Text(
                            v.toInt().toString(),
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: 1,
                          getTitlesWidget: (v, _) {
                            final idx = v.toInt();
                            if (idx < 0 || idx >= buckets.length) {
                              return const SizedBox.shrink();
                            }
                            final b = buckets[idx];
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                b.isPartial ? '${b.label}*' : b.label,
                                style: const TextStyle(fontSize: 10),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      touchCallback: (event, resp) {
                        if (event is FlTapUpEvent &&
                            resp?.lineBarSpots != null &&
                            resp!.lineBarSpots!.isNotEmpty) {
                          final idx = resp.lineBarSpots!.first.x.toInt();
                          if (idx >= 0 && idx < buckets.length) {
                            onTapBucket(buckets[idx]);
                          }
                        }
                      },
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: true,
                        color: VeayosColors.brandTeal,
                        barWidth: 3,
                        dotData: const FlDotData(show: true),
                        belowBarData: BarAreaData(
                          show: true,
                          color: VeayosColors.brandTeal.withValues(alpha: 0.14),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: buckets
              .where((b) => !b.isFuture)
              .map(
                (b) => ActionChip(
                  label: Text('${b.label}: ${b.visitCount ?? 0}'),
                  onPressed: () => onTapBucket(b),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

/// Interactive net collections bar chart (in ₹) using fl_chart.
class CollectionsBarChart extends StatelessWidget {
  const CollectionsBarChart({
    super.key,
    required this.buckets,
    required this.onTapBucket,
  });

  final List<DashboardBucket> buckets;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    final maxInr = buckets.fold<double>(
      100,
      (m, b) => ((b.revenuePaise ?? 0) / 100.0) > m
          ? (b.revenuePaise ?? 0) / 100.0
          : m,
    );

    return SizedBox(
      height: 190,
      child: BarChart(
        BarChartData(
          maxY: maxInr * 1.2,
          borderData: FlBorderData(show: false),
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (v, _) =>
                    Text('₹${v.toInt()}', style: const TextStyle(fontSize: 10)),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (v, _) {
                  final idx = v.toInt();
                  if (idx < 0 || idx >= buckets.length) {
                    return const SizedBox.shrink();
                  }
                  final b = buckets[idx];
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      b.isPartial ? '${b.label}*' : b.label,
                      style: const TextStyle(fontSize: 10),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchCallback: (event, resp) {
              if (event is FlTapUpEvent && resp?.spot != null) {
                final idx = resp!.spot!.touchedBarGroupIndex;
                if (idx >= 0 &&
                    idx < buckets.length &&
                    !buckets[idx].isFuture) {
                  onTapBucket(buckets[idx]);
                }
              }
            },
          ),
          barGroups: List.generate(buckets.length, (i) {
            final b = buckets[i];
            final val = b.isFuture ? 0.0 : ((b.revenuePaise ?? 0) / 100.0);
            return BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: val < 0 ? 0 : val,
                  width: 18,
                  borderRadius: BorderRadius.circular(4),
                  color: b.isFuture
                      ? Colors.transparent
                      : (b.isPartial
                            ? VeayosColors.headerBlue
                            : VeayosColors.brandTeal),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

/// Opens a drill-down dialog showing the exact visits and receipts in a tapped bucket.
void showBucketDrillDown(BuildContext context, DashboardBucket bucket) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        '${bucket.label}${bucket.isPartial ? ' (Partial)' : ''} • ${bucket.startDate} to ${bucket.endDate}',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Visits (${bucket.visitCount ?? 0}) • Net Collections ${formatPaise(bucket.revenuePaise ?? 0)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (bucket.visits.isEmpty && bucket.receipts.isEmpty)
                const Text('No recorded visits or receipts in this bucket.'),
              if (bucket.visits.isNotEmpty) ...[
                const Text(
                  'Visits',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                ...bucket.visits.map(
                  (v) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${v.patientName} (${v.patientCode})'),
                    subtitle: Text(
                      '${v.visitDate} • ${v.diagnosis.isEmpty ? 'Draft' : v.diagnosis} (${v.status})',
                    ),
                    trailing: TextButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        context.go('/consultation?patientId=${v.patientId}');
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ],
              if (bucket.receipts.isNotEmpty) ...[
                const Divider(),
                const Text(
                  'Receipts & Refunds',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                ...bucket.receipts.map(
                  (r) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${r.receiptCode} • ${r.patientName}'),
                    subtitle: Text(
                      '${r.mode} • ${r.isRefund ? 'Refund' : 'Payment'}',
                    ),
                    trailing: Text(
                      formatPaise(r.amountPaise),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: r.isRefund ? VeayosColors.kpiCoral : null,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
