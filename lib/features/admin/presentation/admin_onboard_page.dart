// File: lib/features/admin/presentation/admin_onboard_page.dart
// Purpose: VEAYOS Admin -> Onboard doctor screen (Cognito AdminCreateUser with
// email + forced first-login password change, idempotent submit, immediate form
// reset + next D-code suggestion, single-clinic staff creation, and masked audit logs).
// Used by: app_router.dart (/admin/onboard).
// Security note: Admin-only screen; never displays or queries patient PHI.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/single_line_field_row.dart';
import '../../../core/widgets/state_views.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// Admin Onboard Doctor & Single-Clinic Staff provisioning console.
class AdminOnboardPage extends ConsumerStatefulWidget {
  const AdminOnboardPage({super.key});

  @override
  ConsumerState<AdminOnboardPage> createState() => _AdminOnboardPageState();
}

class _AdminOnboardPageState extends ConsumerState<AdminOnboardPage> {
  final _docNameCtrl = TextEditingController();
  final _clinicNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();
  final _codeCtrl = TextEditingController(text: 'D-0001');

  final _staffNameCtrl = TextEditingController();
  final _staffEmailCtrl = TextEditingController();
  final _staffPhoneCtrl = TextEditingController();
  String _staffRole = 'Reception';
  String? _selectedClinicId;

  AdminWorkspacesBundle? _bundle;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _lastOnboardedSummary;
  String _idempotencyKey = DateTime.now().microsecondsSinceEpoch.toString();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _docNameCtrl,
      _clinicNameCtrl,
      _emailCtrl,
      _whatsappCtrl,
      _codeCtrl,
      _staffNameCtrl,
      _staffEmailCtrl,
      _staffPhoneCtrl,
    ]) {
      c.dispose();
    }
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
          _codeCtrl.text = b.suggestedNextCode;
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

  Future<void> _onboardDoctor() async {
    if (_busy) return;
    final code = _codeCtrl.text.trim().toUpperCase();
    final docName = _docNameCtrl.text.trim();
    final clinicName = _clinicNameCtrl.text.trim();
    final email = _emailCtrl.text.trim().toLowerCase();
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (docName.isEmpty || clinicName.isEmpty || !emailRegex.hasMatch(email)) {
      _msg('Enter doctor name, clinic name, and a valid login email.');
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await ref
          .read(adminRepositoryProvider)
          .onboardDoctor(
            clinicCode: code,
            doctorName: docName,
            clinicName: clinicName,
            email: email,
            whatsappNumber: _whatsappCtrl.text.trim(),
            idempotencyKey: _idempotencyKey,
          );
      // Clear form, rotate idempotencyKey, keep Admin signed in, and suggest next D-code.
      _docNameCtrl.clear();
      _clinicNameCtrl.clear();
      _emailCtrl.clear();
      _whatsappCtrl.clear();
      _idempotencyKey = DateTime.now().microsecondsSinceEpoch.toString();
      _lastOnboardedSummary =
          'Onboarded ${res['clinicCode']} • ${res['clinicName']} (${res['emailMasked'] ?? ''})';
      await _load();
      _msg('Doctor onboarded. Ready for next doctor.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createStaff() async {
    final cid = _selectedClinicId;
    if (cid == null || _busy) return;
    final staffEmail = _staffEmailCtrl.text.trim().toLowerCase();
    final staffPhone = _staffPhoneCtrl.text.trim();
    if (_staffNameCtrl.text.trim().isEmpty ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(staffEmail)) {
      _msg('Enter staff name and a valid single email address.');
      return;
    }
    if (staffPhone.isNotEmpty && !RegExp(r'^\d{10}$').hasMatch(staffPhone)) {
      _msg('Mobile must be a 10-digit number (or leave blank).');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .createClinicStaff(
            clinicId: cid,
            role: _staffRole,
            name: _staffNameCtrl.text.trim(),
            email: _staffEmailCtrl.text.trim().toLowerCase(),
            phone: _staffPhoneCtrl.text.trim(),
          );
      _staffNameCtrl.clear();
      _staffEmailCtrl.clear();
      _staffPhoneCtrl.clear();
      await _load();
      _msg('Single-clinic $_staffRole account created.');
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_loading)
          const LoadingView(message: 'Loading provisioned workspaces...')
        else if (_error != null)
          ErrorView(message: _error!, onRetry: _load)
        else if (b != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Onboard a doctor',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const Text(
                              'Creates Cognito account (email + forced first-login password), clinic, starter presets & audit entry.',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Chip(label: Text('New workspace')),
                    ],
                  ),
                  if (_lastOnboardedSummary != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: VeayosColors.kpiGreen.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: VeayosColors.kpiGreen),
                      ),
                      child: Text(
                        _lastOnboardedSummary!,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SingleLineFieldRow(
                    items: [
                      LineFieldItem(
                        flex: 2,
                        minWidth: 180,
                        child: TextField(
                          controller: _docNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Doctor display name',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 2,
                        minWidth: 180,
                        child: TextField(
                          controller: _clinicNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Clinic name',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleLineFieldRow(
                    items: [
                      LineFieldItem(
                        flex: 2,
                        minWidth: 200,
                        child: TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Doctor login email',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 2,
                        minWidth: 160,
                        child: TextField(
                          controller: _whatsappCtrl,
                          decoration: const InputDecoration(
                            labelText: 'WhatsApp (optional)',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 1,
                        minWidth: 130,
                        child: TextField(
                          controller: _codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Clinic ID (D-XXXX)',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 0,
                        minWidth: 118,
                        child: OutlinedButton(
                          onPressed: () => _codeCtrl.text = b.suggestedNextCode,
                          child: const Text('Suggest'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _busy ? null : _onboardDoctor,
                    icon: const Icon(Icons.verified_user_outlined),
                    label: const Text('Create account'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final staffCard = Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Add single-clinic staff',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: _selectedClinicId,
                        decoration: const InputDecoration(labelText: 'Clinic'),
                        items: b.workspaces
                            .map(
                              (w) => DropdownMenuItem(
                                value: w.clinicId,
                                child: Text(
                                  '${w.clinicCode} • ${w.clinicName}',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _selectedClinicId = v),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: _staffRole,
                        decoration: const InputDecoration(labelText: 'Role'),
                        items: ['Reception', 'Assistant', 'Billing']
                            .map(
                              (r) => DropdownMenuItem(value: r, child: Text(r)),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _staffRole = v ?? 'Reception'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _staffNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Staff name',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _staffEmailCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Staff email',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _staffPhoneCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Mobile (optional)',
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: _busy ? null : _createStaff,
                        icon: const Icon(Icons.group_add_outlined),
                        label: const Text('Create staff account'),
                      ),
                    ],
                  ),
                ),
              );

              final workspacesCard = Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Provisioned Workspaces (${b.workspaces.length})',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      ...b.workspaces.map(
                        (w) => ListTile(
                          dense: true,
                          title: Text('${w.clinicCode} • ${w.doctorName}'),
                          subtitle: Text(
                            '${w.clinicName} • ${w.doctorEmailMasked} • ${w.accountStatus}',
                          ),
                          trailing: TextButton(
                            onPressed: _busy
                                ? null
                                : () async {
                                    await ref
                                        .read(adminRepositoryProvider)
                                        .retryWelcome(w.clinicId);
                                    await _load();
                                  },
                            child: Text('Retry (${w.welcomeAttempts})'),
                          ),
                        ),
                      ),
                      const Divider(),
                      const Text(
                        'Recent Admin Audit Logs (Masked)',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      ...b.auditLogs
                          .take(6)
                          .map(
                            (l) => ListTile(
                              dense: true,
                              title: Text(l.event),
                              subtitle: Text(
                                '${l.maskedDetails} • ${l.occurredAt}',
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              );

              if (c.maxWidth >= 820) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: staffCard),
                    const SizedBox(width: 12),
                    Expanded(child: workspacesCard),
                  ],
                );
              }
              return Column(children: [staffCard, workspacesCard]);
            },
          ),
        ],
      ],
    );
  }
}
