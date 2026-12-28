// File: lib/features/patients/presentation/patient_edit_sheet.dart
// Purpose: Bottom sheet / dialog for editing an existing patient's details,
// allergies, medical & skin history, recording WhatsApp/SMS/Treatment consent,
// adding to today's IST queue, and booking an appointment.
// Used by: patients_page.dart.
// Security note: Reception cannot overwrite clinical medicalHistory/currentMedicines.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../queue/data/queue_repository.dart';
import '../../queue/domain/queue_entry.dart';
import '../../queue/presentation/queue_page.dart';
import '../data/patient_repository.dart';
import '../domain/patient.dart';

/// Modal sheet to edit [patient], manage consents, queue, and book appointments.
class PatientEditSheet extends ConsumerStatefulWidget {
  const PatientEditSheet({
    super.key,
    required this.patient,
    required this.onSaved,
  });

  final Patient patient;
  final VoidCallback onSaved;

  @override
  ConsumerState<PatientEditSheet> createState() => _PatientEditSheetState();
}

class _PatientEditSheetState extends ConsumerState<PatientEditSheet> {
  late final _nameCtrl = TextEditingController(text: widget.patient.name);
  late final _phoneCtrl = TextEditingController(text: widget.patient.phone);
  late final _ageCtrl = TextEditingController(
    text: '${widget.patient.age ?? 0}',
  );
  late final _ageMonthsCtrl = TextEditingController(
    text: '${widget.patient.ageMonths}',
  );
  late final _addressCtrl = TextEditingController(text: widget.patient.address);
  late final _alCtrl = TextEditingController(
    text: widget.patient.allergies ?? 'None',
  );
  late final _hxCtrl = TextEditingController(
    text: widget.patient.medicalHistory ?? '',
  );
  late final _cmCtrl = TextEditingController(
    text: widget.patient.currentMedicines ?? '',
  );
  late final _keloidCtrl = TextEditingController(
    text: widget.patient.keloidHistory ?? '',
  );
  late final _scarsCtrl = TextEditingController(
    text: widget.patient.scars ?? '',
  );
  late final _tanCtrl = TextEditingController(
    text: widget.patient.recentTanning ?? '',
  );
  late final _photoMedCtrl = TextEditingController(
    text: widget.patient.photosensitisingMeds ?? '',
  );
  late final _abhaCtrl = TextEditingController(
    text: widget.patient.abhaId ?? '',
  );
  late final _apptDateCtrl = TextEditingController(text: todayIstDate());
  final _apptTimeCtrl = TextEditingController(text: '10:00');

  bool _waConsent = false;
  bool _smsConsent = false;
  bool _txConsent = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _phoneCtrl,
      _ageCtrl,
      _ageMonthsCtrl,
      _addressCtrl,
      _alCtrl,
      _hxCtrl,
      _cmCtrl,
      _keloidCtrl,
      _scarsCtrl,
      _tanCtrl,
      _photoMedCtrl,
      _abhaCtrl,
      _apptDateCtrl,
      _apptTimeCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveDetails() async {
    final age = int.tryParse(_ageCtrl.text.trim());
    final ageMonths = _ageMonthsCtrl.text.trim().isEmpty
        ? 0
        : int.tryParse(_ageMonthsCtrl.text.trim()) ?? -1;
    final err = PatientValidator.validate(
      name: _nameCtrl.text,
      phone: _phoneCtrl.text,
      age: age,
      ageMonths: ageMonths,
    );
    if (err != null) {
      setState(() => _message = err);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref
          .read(patientRepositoryProvider)
          .editPatient(
            patientId: widget.patient.id,
            name: _nameCtrl.text.trim(),
            age: age!,
            ageMonths: ageMonths,
            address: _addressCtrl.text.trim(),
            phone: _phoneCtrl.text.trim(),
            allergies: _alCtrl.text.trim(),
            medicalHistory: _hxCtrl.text.trim(),
            currentMedicines: _cmCtrl.text.trim(),
            keloidHistory: _keloidCtrl.text.trim(),
            scars: _scarsCtrl.text.trim(),
            recentTanning: _tanCtrl.text.trim(),
            photosensitisingMeds: _photoMedCtrl.text.trim(),
            abhaId: _abhaCtrl.text.trim(),
          );
      widget.onSaved();
      setState(() => _message = 'Details saved.');
    } catch (e) {
      setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleConsent(String type, bool value) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(patientRepositoryProvider)
          .recordConsent(
            patientId: widget.patient.id,
            type: type,
            granted: value,
          );
      setState(
        () => _message = '$type consent ${value ? 'recorded' : 'withdrawn'}.',
      );
    } catch (e) {
      setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addToTodayQueue() async {
    setState(() => _busy = true);
    try {
      final nowIst = DateTime.now().toUtc().add(
        const Duration(hours: 5, minutes: 30),
      );
      final hhmm =
          '${nowIst.hour.toString().padLeft(2, '0')}:${nowIst.minute.toString().padLeft(2, '0')}';
      await ref
          .read(queueRepositoryProvider)
          .addToQueue(patientId: widget.patient.id, visitTime: hhmm);
      ref.invalidate(queueControllerProvider);
      ref.invalidate(queueControllerProvider);
      setState(() => _message = 'Added to today\'s IST queue.');
    } catch (e) {
      setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _bookAppointment() async {
    if (_apptDateCtrl.text.trim().compareTo(todayIstDate()) < 0) {
      setState(() => _message = 'Choose today or a later date (IST).');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(queueRepositoryProvider)
          .bookAppointment(
            patientId: widget.patient.id,
            appointmentDate: _apptDateCtrl.text.trim(),
            appointmentTime: _apptTimeCtrl.text.trim(),
          );
      ref.invalidate(appointmentsProvider);
      setState(() => _message = 'Appointment booked.');
    } catch (e) {
      setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(authControllerProvider).user?.role;
    final canEditClinical = role != StaffRole.reception;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Edit ${widget.patient.name} (${widget.patient.patientCode})',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (_message != null) ...[
              Text(
                _message!,
                style: const TextStyle(
                  color: VeayosColors.brandTeal,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                ),
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Mobile (10 digits)',
                    ),
                  ),
                ),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: _ageCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Age (yrs)'),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _ageMonthsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Months (0-11)',
                    ),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Address (optional)',
                    ),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _alCtrl,
                    decoration: const InputDecoration(labelText: 'Allergies'),
                  ),
                ),
                if (canEditClinical) ...[
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _hxCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Medical history',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _cmCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Current medicines',
                      ),
                    ),
                  ),
                ],
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _keloidCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Keloid history',
                    ),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _scarsCtrl,
                    decoration: const InputDecoration(labelText: 'Scars'),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _tanCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Recent tanning',
                    ),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _photoMedCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Photosensitising meds',
                    ),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: TextField(
                    controller: _abhaCtrl,
                    decoration: const InputDecoration(labelText: 'ABHA ID'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              children: [
                ElevatedButton(
                  onPressed: _busy ? null : _saveDetails,
                  child: const Text('Save details'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: VeayosColors.brandTeal,
                  ),
                  onPressed: _busy ? null : _addToTodayQueue,
                  child: const Text("Add to today's queue"),
                ),
              ],
            ),
            const Divider(height: 24),
            Text(
              'Consent',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            CheckboxListTile(
              value: _waConsent,
              title: const Text('WhatsApp messages consent'),
              onChanged: _busy
                  ? null
                  : (v) {
                      setState(() => _waConsent = v ?? false);
                      _toggleConsent('WhatsApp', _waConsent);
                    },
            ),
            CheckboxListTile(
              value: _smsConsent,
              title: const Text('SMS messages consent'),
              onChanged: _busy
                  ? null
                  : (v) {
                      setState(() => _smsConsent = v ?? false);
                      _toggleConsent('SMS', _smsConsent);
                    },
            ),
            CheckboxListTile(
              value: _txConsent,
              title: const Text('Treatment consent'),
              onChanged: _busy
                  ? null
                  : (v) {
                      setState(() => _txConsent = v ?? false);
                      _toggleConsent('Treatment', _txConsent);
                    },
            ),
            const Divider(height: 24),
            Text(
              'Book appointment',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: _apptDateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Date (YYYY-MM-DD)',
                    ),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _apptTimeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Time (HH:MM)',
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: _busy ? null : _bookAppointment,
                  child: const Text('Book appointment'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
