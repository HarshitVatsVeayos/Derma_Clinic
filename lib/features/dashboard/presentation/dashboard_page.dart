// File: lib/features/dashboard/presentation/dashboard_page.dart
// Purpose: Doctor-only Analytics Dashboard screen with reporting window selector
// (Weekly / Monthly / Quarterly), 6-template layout picker, and interactive drill-down.
// Used by: app_router.dart (/dashboard).
// Security note: Doctor-only route; server rejects non-Doctor requests.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/state_views.dart';
import '../data/dashboard_repository.dart';
import '../domain/dashboard_models.dart';
import 'dashboard_layouts.dart';
import 'dashboard_widgets.dart';

/// Doctor-only analytics dashboard with 6 switchable layouts.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  DashboardWindow _window = DashboardWindow.weekly;
  DashboardMetricsData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final res = await ref
          .read(dashboardRepositoryProvider)
          .fetchMetrics(_window);
      if (mounted) {
        setState(() {
          _data = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Future<void> _pickTemplate(DashboardTemplate current) async {
    final chosen = await showDialog<DashboardTemplate>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Choose Dashboard Layout'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: DashboardTemplate.values.map((t) {
              return ListTile(
                leading: Icon(
                  t == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: Text(t.label),
                subtitle: Text(t.key),
                onTap: () => Navigator.of(ctx).pop(t),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (chosen == null || chosen == current) return;
    try {
      await ref.read(dashboardRepositoryProvider).setTemplate(chosen);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Doctor Dashboard',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  data == null
                      ? 'IST Analytics & Clinic Overview'
                      : '${data.template.label} • ${data.clinicName}',
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<DashboardWindow>(
                  segments: DashboardWindow.values
                      .map(
                        (w) => ButtonSegment<DashboardWindow>(
                          value: w,
                          label: Text(w.label),
                        ),
                      )
                      .toList(),
                  selected: {_window},
                  onSelectionChanged: (sel) {
                    setState(() => _window = sel.first);
                    _load();
                  },
                ),
                if (data != null)
                  OutlinedButton.icon(
                    onPressed: () => _pickTemplate(data.template),
                    icon: const Icon(Icons.dashboard_customize_outlined),
                    label: const Text('Layout'),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading)
          const LoadingView(message: 'Loading clinic metrics...')
        else if (_error != null)
          ErrorView(message: _error!, onRetry: _load)
        else if (data != null)
          DashboardTemplateView(
            data: data,
            onTapBucket: (b) => showBucketDrillDown(context, b),
          ),
      ],
    );
  }
}
