// File: lib/features/doctor_settings/presentation/permits_settings_page.dart
// Purpose: Doctor MY SETTINGS -> Permits screen supporting add, edit, soft delete
// (status = 'removed'), automatic expiry status badges, and change history.
// Used by: app_router.dart (/my-settings/permits).
// Security note: Doctor-only screen; soft-deletes preserve audit trail on server.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../data/doctor_settings_repository.dart';
import '../domain/doctor_settings_models.dart';

/// Regulatory permits manager with expiry badges and soft delete.
class PermitsSettingsPage extends ConsumerStatefulWidget {
  const PermitsSettingsPage({super.key});

  @override
  ConsumerState<PermitsSettingsPage> createState() =>
      _PermitsSettingsPageState();
}

class _PermitsSettingsPageState extends ConsumerState<PermitsSettingsPage> {
  DoctorPermitsBundle? _bundle;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _bundle == null;
      _error = null;
    });
    try {
      final b = await ref.read(doctorSettingsRepositoryProvider).fetchPermits();
      if (mounted) {
        setState(() {
          _bundle = b;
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

  Future<void> _openEditor([DoctorPermit? existing]) async {
    final typeCtrl = TextEditingController(text: existing?.permitType ?? '');
    final numCtrl = TextEditingController(text: existing?.permitNumber ?? '');
    final authCtrl = TextEditingController(
      text: existing?.issuingAuthority ?? '',
    );
    final issuedCtrl = TextEditingController(
      text: existing?.issuedDate ?? '2026-01-01',
    );
    final expiryCtrl = TextEditingController(
      text: existing?.expiryDate ?? '2027-12-31',
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Permit' : 'Edit Permit'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: typeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Permit type (e.g. State Medical Reg / CEA)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: numCtrl,
                  decoration: const InputDecoration(labelText: 'Permit number'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: authCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Issuing authority',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: issuedCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Issued date (YYYY-MM-DD)',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: expiryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Expiry date (YYYY-MM-DD)',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    try {
      await ref
          .read(doctorSettingsRepositoryProvider)
          .upsertPermit(
            permitId: existing?.id,
            permitType: typeCtrl.text.trim(),
            permitNumber: numCtrl.text.trim(),
            issuingAuthority: authCtrl.text.trim(),
            issuedDate: issuedCtrl.text.trim(),
            expiryDate: expiryCtrl.text.trim(),
          );
      await _load();
      _msg('Permit saved.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _softRemove(DoctorPermit p) async {
    try {
      await ref.read(doctorSettingsRepositoryProvider).removePermit(p.id);
      await _load();
      _msg('Permit marked removed.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final bundle = _bundle;
    final activePermits =
        bundle?.permits.where((p) => !p.isRemoved).toList() ?? const [];
    final removedPermits =
        bundle?.permits.where((p) => p.isRemoved).toList() ?? const [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Regulatory Permits',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'Track registrations, expiries & soft-removed records',
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('Add permit'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading)
          const LoadingView(message: 'Loading permits...')
        else if (_error != null)
          ErrorView(message: _error!, onRetry: _load)
        else if (bundle != null) ...[
          if (activePermits.isEmpty)
            const EmptyView(message: 'No active permits recorded yet.')
          else
            ...activePermits.map((p) {
              final exp = p.expiryStatus();
              final (label, color) = switch (exp) {
                PermitExpiryStatus.valid => ('Valid', VeayosColors.kpiGreen),
                PermitExpiryStatus.expiringSoon => (
                  'Expiring in 30 days',
                  Colors.orange,
                ),
                PermitExpiryStatus.expired => (
                  'Expired',
                  VeayosColors.kpiCoral,
                ),
              };
              return Card(
                child: ListTile(
                  title: Text('${p.permitType} • ${p.permitNumber}'),
                  subtitle: Text(
                    '${p.issuingAuthority} • Issued ${p.issuedDate} • Expires ${p.expiryDate}',
                  ),
                  trailing: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Chip(
                        label: Text(label),
                        side: BorderSide(color: color),
                      ),
                      IconButton(
                        tooltip: 'Edit',
                        onPressed: () => _openEditor(p),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'Soft remove',
                        onPressed: () => _softRemove(p),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              );
            }),
          if (removedPermits.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Removed Permits (Soft-Deleted)',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    ...removedPermits.map(
                      (p) => ListTile(
                        dense: true,
                        title: Text('${p.permitType} • ${p.permitNumber}'),
                        subtitle: Text(
                          'Status: ${p.status} • Expired ${p.expiryDate}',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Permit Change History',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (bundle.changeLogs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text('No permit changes logged yet.'),
                    )
                  else
                    ...bundle.changeLogs.map(
                      (l) => ListTile(
                        dense: true,
                        title: Text(l.summary),
                        subtitle: Text(l.occurredAt),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
