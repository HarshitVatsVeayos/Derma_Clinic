// File: lib/features/admin/presentation/admin_access_page.dart
// Purpose: VEAYOS Admin -> Access screen: clinic suspension & reactivation with
// Cognito global sign-out, emergency Doctor email recovery, and masked AdminAuditLog.
// Used by: app_router.dart (/admin/access).
// Security note: Admin-only screen; never displays raw emails/phones in audit logs.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/single_line_field_row.dart';
import '../../../core/widgets/state_views.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// Admin Subscription, Suspend/Reactivate, Recovery & Audit Log page.
class AdminAccessPage extends ConsumerStatefulWidget {
  const AdminAccessPage({super.key});

  @override
  ConsumerState<AdminAccessPage> createState() => _AdminAccessPageState();
}

class _AdminAccessPageState extends ConsumerState<AdminAccessPage> {
  final _reasonCtrl = TextEditingController();
  final _newEmailCtrl = TextEditingController();
  final _reviewerCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  AdminWorkspacesBundle? _bundle;
  String? _selectedClinicId;
  String _billingStatus = 'Paid';
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _newEmailCtrl.dispose();
    _reviewerCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _bundle == null;
      _error = null;
    });
    try {
      final b = await ref.read(adminRepositoryProvider).listWorkspaces();
      if (mounted) {
        setState(() {
          _bundle = b;
          _selectedClinicId ??= b.workspaces.firstOrNull?.clinicId;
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

  Future<void> _toggleAccess(AdminWorkspace w) async {
    if (_reasonCtrl.text.trim().isEmpty || _busy) {
      _msg('Enter a reason or payment reference.');
      return;
    }
    final nextStatus = w.isSuspended ? 'active' : 'suspended';
    setState(() => _busy = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .setClinicAccess(
            clinicId: w.clinicId,
            accountStatus: nextStatus,
            billingStatus: _billingStatus,
            reason: _reasonCtrl.text.trim(),
          );
      _reasonCtrl.clear();
      await _load();
      _msg('Clinic ${w.clinicCode} set to $nextStatus.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recoverEmail(AdminWorkspace w) async {
    if (!_newEmailCtrl.text.contains('@') ||
        _reviewerCtrl.text.trim().isEmpty ||
        _notesCtrl.text.trim().isEmpty ||
        _busy) {
      _msg('Enter new email, reviewer name, and verification outcome.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .recoverDoctorEmail(
            clinicId: w.clinicId,
            newEmail: _newEmailCtrl.text.trim().toLowerCase(),
            reviewerName: _reviewerCtrl.text.trim(),
            verificationNotes: _notesCtrl.text.trim(),
          );
      _newEmailCtrl.clear();
      _notesCtrl.clear();
      await _load();
      _msg('Doctor email updated and active sessions revoked.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final b = _bundle;
    final selected = b?.workspaces
        .where((w) => w.clinicId == _selectedClinicId)
        .firstOrNull;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Subscription & Recovery',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        if (_loading)
          const LoadingView(message: 'Loading access & audit logs...')
        else if (_error != null)
          ErrorView(message: _error!, onRetry: _load)
        else if (b != null && selected != null) ...[
          DropdownButtonFormField<String>(
            value: selected.clinicId,
            decoration: const InputDecoration(
              labelText: 'Select clinic workspace',
            ),
            items: b.workspaces
                .map(
                  (w) => DropdownMenuItem(
                    value: w.clinicId,
                    child: Text(
                      '${w.clinicCode} • ${w.doctorName} (${w.clinicName})',
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => _selectedClinicId = v),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${selected.doctorName} • ${selected.clinicName} (${selected.doctorEmailMasked})',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Chip(
                        label: Text(
                          '${selected.accountStatus.toUpperCase()} • ${selected.billingStatus}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleLineFieldRow(
                    items: [
                      LineFieldItem(
                        flex: 1,
                        minWidth: 140,
                        child: DropdownButtonFormField<String>(
                          value: _billingStatus,
                          decoration: const InputDecoration(
                            labelText: 'Billing status',
                          ),
                          items: ['Paid', 'Overdue', 'Trial']
                              .map(
                                (s) =>
                                    DropdownMenuItem(value: s, child: Text(s)),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _billingStatus = v ?? 'Paid'),
                        ),
                      ),
                      LineFieldItem(
                        flex: 2,
                        minWidth: 220,
                        child: TextField(
                          controller: _reasonCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Reason or payment reference',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _busy ? null : () => _toggleAccess(selected),
                    child: Text(
                      selected.isSuspended
                          ? 'Reactivate account'
                          : 'Suspend & sign out all sessions',
                    ),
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
                    'Emergency Recovery — Change Doctor Login Email',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  SingleLineFieldRow(
                    items: [
                      LineFieldItem(
                        flex: 2,
                        minWidth: 180,
                        child: TextField(
                          controller: _newEmailCtrl,
                          decoration: const InputDecoration(
                            labelText: 'New login email',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 1,
                        minWidth: 160,
                        child: TextField(
                          controller: _reviewerCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Authorised reviewer',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Verification outcome (never enter Aadhaar, OTP, or password)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _recoverEmail(selected),
                    child: const Text('Change login email & revoke sessions'),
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
                    'Admin Audit Log (Masked Emails & Phones)',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  ...b.auditLogs.map(
                    (l) => ListTile(
                      dense: true,
                      title: Text(l.event),
                      subtitle: Text('${l.maskedDetails} • ${l.occurredAt}'),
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
