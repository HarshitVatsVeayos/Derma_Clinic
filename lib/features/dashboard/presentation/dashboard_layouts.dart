// File: lib/features/dashboard/presentation/dashboard_layouts.dart
// Purpose: Implements all 6 Doctor-only switchable dashboard layouts
// (practice_overview, front_desk_handoff, consult_focus, collections_desk,
// quarterly_review, compact_day_list) adapted from design/dental/ for dermatology.
// Used by: dashboard_page.dart.
// Security note: Doctor-only analytics layouts; never rendered for other roles.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../records/domain/billing_models.dart';
import '../domain/dashboard_models.dart';
import 'dashboard_widgets.dart';

/// Selects and renders the active [DashboardTemplate] layout.
class DashboardTemplateView extends StatelessWidget {
  const DashboardTemplateView({
    super.key,
    required this.data,
    required this.onTapBucket,
  });

  final DashboardMetricsData data;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    return switch (data.template) {
      DashboardTemplate.practiceOverview => _PracticeOverviewLayout(
        data: data,
        onTapBucket: onTapBucket,
      ),
      DashboardTemplate.frontDeskHandoff => _FrontDeskHandoffLayout(
        data: data,
        onTapBucket: onTapBucket,
      ),
      DashboardTemplate.consultFocus => _ConsultFocusLayout(
        data: data,
        onTapBucket: onTapBucket,
      ),
      DashboardTemplate.collectionsDesk => _CollectionsDeskLayout(
        data: data,
        onTapBucket: onTapBucket,
      ),
      DashboardTemplate.quarterlyReview => _QuarterlyReviewLayout(
        data: data,
        onTapBucket: onTapBucket,
      ),
      DashboardTemplate.compactDayList => _CompactDayListLayout(
        data: data,
        onTapBucket: onTapBucket,
      ),
    };
  }
}

Widget _kpiRow(
  BuildContext context,
  DashboardMetricsData data, {
  DashboardTemplate? highlight,
  bool leftAccent = false,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final teal = isDark ? VeayosColors.brandTeal : VeayosColors.brandTealDeep;
  final cards = [
    DashboardKpiCard(
      label: "Today's patients",
      value: '${data.todayPatientsCount}',
      subtitle: 'Distinct IST (${data.todayIst})',
      accentColor: VeayosColors.headerBlue,
      highlighted: highlight == DashboardTemplate.consultFocus,
      leftBorderAccent: leftAccent,
    ),
    DashboardKpiCard(
      label: 'Total patients',
      value: '${data.totalPatientsCount}',
      subtitle: data.clinicName,
      accentColor: teal,
      leftBorderAccent: leftAccent,
    ),
    DashboardKpiCard(
      label: 'Total revenue',
      value: formatPaise(data.totalRevenuePaise),
      subtitle: 'Net (${data.window.label})',
      accentColor: VeayosColors.kpiGreen,
      highlighted: highlight == DashboardTemplate.collectionsDesk,
      leftBorderAccent: leftAccent,
    ),
  ];

  return LayoutBuilder(
    builder: (context, c) {
      if (c.maxWidth < 700) {
        return Column(
          children: cards
              .map((w) => SizedBox(width: double.infinity, child: w))
              .toList(),
        );
      }
      return Row(children: cards.map((w) => Expanded(child: w)).toList());
    },
  );
}

class _PracticeOverviewLayout extends StatelessWidget {
  const _PracticeOverviewLayout({
    required this.data,
    required this.onTapBucket,
  });
  final DashboardMetricsData data;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    final active = data.todayQueue
        .where((q) => q.status == 'InConsultation')
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow(context, data),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Patient visits (${data.window.label})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                VisitsTrendChart(
                  buckets: data.series,
                  onTapBucket: onTapBucket,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Today's queue (${data.todayQueue.length})",
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                if (data.todayQueue.isEmpty)
                  const Text('No patients in queue today.')
                else
                  ...data.todayQueue
                      .take(6)
                      .map(
                        (q) => ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            child: Text('${q.tokenNumber}'),
                          ),
                          title: Text('${q.patientName} (${q.patientCode})'),
                          subtitle: Text('${q.visitTime} • ${q.status}'),
                          trailing: TextButton(
                            onPressed: () => context.go(
                              '/consultation?patientId=${q.patientId}&queueId=${q.queueEntryId}',
                            ),
                            child: const Text('Open'),
                          ),
                        ),
                      ),
                if (active != null) ...[
                  const Divider(),
                  Text(
                    'Current visit: ${active.patientName} (${active.patientCode})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FrontDeskHandoffLayout extends StatelessWidget {
  const _FrontDeskHandoffLayout({
    required this.data,
    required this.onTapBucket,
  });
  final DashboardMetricsData data;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    Widget col(String title, List<DashboardQueueItem> items) {
      return Expanded(
        child: Card(
          child: InkWell(
            onTap: () => context.go('/queue'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$title (${items.length})',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  if (items.isEmpty)
                    const Text('None', style: TextStyle(fontSize: 12)),
                  ...items
                      .take(2)
                      .map(
                        (q) => Text(
                          '• ${q.patientName}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  if (items.length > 2)
                    Text(
                      '+${items.length - 2} more',
                      style: const TextStyle(fontSize: 12),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final waiting = data.todayQueue
        .where((q) => q.status == 'Waiting')
        .toList();
    final active = data.todayQueue
        .where((q) => q.status == 'InConsultation')
        .toList();
    final done = data.todayQueue.where((q) => q.status == 'Done').toList();
    final ownerLabel = data.queueOwnershipMode == 'DoctorLed'
        ? 'Doctor-led'
        : 'Reception-led';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow(context, data),
        const SizedBox(height: 12),
        Row(
          children: [
            col('Waiting', waiting),
            col('In consultation', active),
            col('Done', done),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: VisitsTrendChart(
              buckets: data.series,
              onTapBucket: onTapBucket,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Queue ownership: $ownerLabel • ${data.clinicName}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _ConsultFocusLayout extends StatelessWidget {
  const _ConsultFocusLayout({required this.data, required this.onTapBucket});
  final DashboardMetricsData data;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    final active = data.todayQueue
        .where((q) => q.status == 'InConsultation')
        .firstOrNull;
    final nextWaiting = data.todayQueue
        .where((q) => q.status == 'Waiting')
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow(context, data, highlight: DashboardTemplate.consultFocus),
        const SizedBox(height: 12),
        Card(
          color: VeayosColors.sidebarNavy,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'IN CONSULTATION',
                  style: TextStyle(
                    color: VeayosColors.brandTeal,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                if (active == null)
                  const Text(
                    'No patient currently in consultation.',
                    style: TextStyle(color: Colors.white),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${active.patientName} (${active.patientCode}) • Age ${active.age}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      ElevatedButton(
                        onPressed: () => context.go(
                          '/consultation?patientId=${active.patientId}&queueId=${active.queueEntryId}',
                        ),
                        child: const Text('Open consultation'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: VisitsTrendChart(
              buckets: data.series,
              onTapBucket: onTapBucket,
            ),
          ),
        ),
        if (nextWaiting != null) ...[
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              title: Text(
                'Next waiting patient: ${nextWaiting.patientName} (${nextWaiting.patientCode})',
              ),
              subtitle: Text(
                'Token #${nextWaiting.tokenNumber} • ${nextWaiting.visitTime}',
              ),
              trailing: TextButton(
                onPressed: () => context.go('/queue'),
                child: const Text('Queue'),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CollectionsDeskLayout extends StatelessWidget {
  const _CollectionsDeskLayout({required this.data, required this.onTapBucket});
  final DashboardMetricsData data;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow(context, data, highlight: DashboardTemplate.collectionsDesk),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Net collections (${data.window.label})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                CollectionsBarChart(
                  buckets: data.series,
                  onTapBucket: onTapBucket,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Latest receipts',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                if (data.latestReceipts.isEmpty)
                  const Text('No receipts recorded yet.')
                else
                  ...data.latestReceipts.map(
                    (r) => ListTile(
                      dense: true,
                      title: Text('${r.receiptCode} • ${r.patientName}'),
                      subtitle: Text(
                        '${r.mode} • ${r.isRefund ? 'Refund' : 'Paid'}',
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
            ),
          ),
        ),
      ],
    );
  }
}

class _QuarterlyReviewLayout extends StatelessWidget {
  const _QuarterlyReviewLayout({required this.data, required this.onTapBucket});
  final DashboardMetricsData data;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow(context, data),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Collections by period (* = partial current period)',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                CollectionsBarChart(
                  buckets: data.series,
                  onTapBucket: onTapBucket,
                ),
                const Divider(height: 24),
                const Text(
                  'Visits trend',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                VisitsTrendChart(
                  buckets: data.series,
                  onTapBucket: onTapBucket,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactDayListLayout extends StatelessWidget {
  const _CompactDayListLayout({required this.data, required this.onTapBucket});
  final DashboardMetricsData data;
  final ValueChanged<DashboardBucket> onTapBucket;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow(context, data, leftAccent: true),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Today's queue",
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (data.todayQueue.isEmpty)
                  const Text('No patients queued today.')
                else
                  ...data.todayQueue.map(
                    (q) => ListTile(
                      dense: true,
                      leading: Text('#${q.tokenNumber}'),
                      title: Text('${q.patientName} (${q.patientCode})'),
                      subtitle: Text(q.visitTime),
                      trailing: Chip(label: Text(q.status)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
