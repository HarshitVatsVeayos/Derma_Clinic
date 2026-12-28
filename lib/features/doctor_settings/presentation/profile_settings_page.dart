// File: lib/features/doctor_settings/presentation/profile_settings_page.dart
// Purpose: Doctor MY SETTINGS -> Profile & Clinic screen with single-line fields,
// before/after diff Review Changes dialog (modified fields only), and change log.
// Used by: app_router.dart (/my-settings/profile).
// Security note: Doctor-only screen; server validates and writes DoctorChangeLog.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/single_line_field_row.dart';
import '../../../core/widgets/state_views.dart';
import '../../records/presentation/records_page.dart';
import '../data/doctor_settings_repository.dart';
import '../domain/doctor_settings_models.dart';

/// Doctor self-service Profile & Clinic editor with diff review and audit log.
class ProfileSettingsPage extends ConsumerStatefulWidget {
  const ProfileSettingsPage({super.key});

  @override
  ConsumerState<ProfileSettingsPage> createState() =>
      _ProfileSettingsPageState();
}

class _ProfileSettingsPageState extends ConsumerState<ProfileSettingsPage> {
  final _doctorName = TextEditingController();
  final _qualification = TextEditingController();
  final _regNo = TextEditingController();
  final _clinicName = TextEditingController();
  final _address = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController();
  final _pincode = TextEditingController();
  final _contactPhone = TextEditingController();
  final _whatsapp = TextEditingController();

  DoctorProfileSettings? _loaded;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _doctorName,
      _qualification,
      _regNo,
      _clinicName,
      _address,
      _city,
      _state,
      _pincode,
      _contactPhone,
      _whatsapp,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _loaded == null;
      _error = null;
    });
    try {
      final s = await ref
          .read(doctorSettingsRepositoryProvider)
          .fetchProfileSettings();
      _applyLoaded(s);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  void _applyLoaded(DoctorProfileSettings s) {
    _doctorName.text = s.doctorName;
    _qualification.text = s.qualification;
    _regNo.text = s.registrationNo;
    _clinicName.text = s.clinicName;
    _address.text = s.address;
    _city.text = s.city;
    _state.text = s.state;
    _pincode.text = s.pincode;
    _contactPhone.text = s.contactPhone;
    _whatsapp.text = s.whatsappNumber;
    if (mounted) {
      setState(() {
        _loaded = s;
        _loading = false;
      });
    }
  }

  DoctorProfileSettings _draftFromControllers() {
    return DoctorProfileSettings(
      doctorName: _doctorName.text.trim(),
      email: _loaded?.email ?? '',
      qualification: _qualification.text.trim(),
      registrationNo: _regNo.text.trim(),
      clinicName: _clinicName.text.trim(),
      address: _address.text.trim(),
      city: _city.text.trim(),
      state: _state.text.trim(),
      pincode: _pincode.text.trim(),
      contactPhone: _contactPhone.text.trim(),
      whatsappNumber: _whatsapp.text.trim(),
    );
  }

  Future<void> _reviewAndSave() async {
    final loaded = _loaded;
    if (loaded == null) return;
    final next = _draftFromControllers();
    if (next.pincode.isNotEmpty && !RegExp(r'^\d{6}$').hasMatch(next.pincode)) {
      _msg('Pincode must be 6 digits.');
      return;
    }
    final diff = loaded.diffWith(next);
    if (diff.isEmpty) {
      _msg('No changes to review.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Review Changes'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: diff.entries.map((e) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.key,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Before: ${e.value.before.isEmpty ? '(empty)' : e.value.before}',
                      ),
                      Text(
                        'After:  ${e.value.after.isEmpty ? '(empty)' : e.value.after}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                );
              }).toList(),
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
            child: const Text('Confirm & Save'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(doctorSettingsRepositoryProvider)
          .updateProfileSettings(next);
      ref.invalidate(doctorProfileProvider);
      ref.invalidate(clinicSettingsProvider);
      _applyLoaded(updated);
      _msg('Profile & clinic updated.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final loaded = _loaded;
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
                  'Profile & Clinic',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text('Doctor credentials, clinic address & change log'),
              ],
            ),
            ElevatedButton.icon(
              onPressed: (_loading || _saving) ? null : _reviewAndSave,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Review changes'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading)
          const LoadingView(message: 'Loading profile & clinic...')
        else if (_error != null)
          ErrorView(message: _error!, onRetry: _load)
        else if (loaded != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Doctor Details',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  SingleLineFieldRow(
                    items: [
                      LineFieldItem(
                        flex: 2,
                        minWidth: 180,
                        child: TextField(
                          controller: _doctorName,
                          decoration: const InputDecoration(
                            labelText: 'Display name',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 2,
                        minWidth: 160,
                        child: TextField(
                          controller: _qualification,
                          decoration: const InputDecoration(
                            labelText: 'Qualifications',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 2,
                        minWidth: 160,
                        child: TextField(
                          controller: _regNo,
                          decoration: const InputDecoration(
                            labelText: 'Registration number',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Clinic Details',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  SingleLineFieldRow(
                    items: [
                      LineFieldItem(
                        flex: 2,
                        minWidth: 180,
                        child: TextField(
                          controller: _clinicName,
                          decoration: const InputDecoration(
                            labelText: 'Clinic name',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 3,
                        minWidth: 220,
                        child: TextField(
                          controller: _address,
                          decoration: const InputDecoration(
                            labelText: 'Address',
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
                        minWidth: 130,
                        child: TextField(
                          controller: _city,
                          decoration: const InputDecoration(labelText: 'City'),
                        ),
                      ),
                      LineFieldItem(
                        flex: 2,
                        minWidth: 130,
                        child: TextField(
                          controller: _state,
                          decoration: const InputDecoration(labelText: 'State'),
                        ),
                      ),
                      LineFieldItem(
                        flex: 1,
                        minWidth: 110,
                        child: TextField(
                          controller: _pincode,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Pincode (6 digits)',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 2,
                        minWidth: 140,
                        child: TextField(
                          controller: _contactPhone,
                          decoration: const InputDecoration(
                            labelText: 'Contact phone',
                          ),
                        ),
                      ),
                      LineFieldItem(
                        flex: 2,
                        minWidth: 140,
                        child: TextField(
                          controller: _whatsapp,
                          decoration: const InputDecoration(
                            labelText: 'WhatsApp number',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Change Log',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  if (loaded.changeLogs.isEmpty)
                    const Text('No settings changes logged yet.')
                  else
                    ...loaded.changeLogs.map(
                      (l) => ListTile(
                        dense: true,
                        leading: Chip(label: Text(l.section)),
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
