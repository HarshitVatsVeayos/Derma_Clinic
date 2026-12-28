// File: lib/features/patients/presentation/patients_page.dart
// Purpose: Patient registration (10-digit mobile & age 0-120 validation),
// search, paginated directory, and edit/history/consent sheet trigger.
// Used by: app_router.dart (/patients), consultation_page.dart, photos_page.dart.
// Security note: Billing sees only name, phone, and patientCode; cannot register or edit.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../queue/presentation/queue_page.dart';
import '../data/patient_repository.dart';
import '../domain/patient.dart';
import 'patient_edit_sheet.dart';

/// Convenience provider returning the first page of patients for dropdown selectors.
final patientsListProvider = FutureProvider<List<Patient>>((ref) async {
  final user = ref.watch(authControllerProvider).user;
  if (user == null) return const [];
  final res = await ref
      .watch(patientRepositoryProvider)
      .fetchPatientsForRole(user.role, limit: 50);
  return res.items;
});

/// Patients screen with search, registration, pagination, and edit sheet.
class PatientsPage extends ConsumerStatefulWidget {
  const PatientsPage({super.key});

  @override
  ConsumerState<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends ConsumerState<PatientsPage> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _ageMonthsCtrl = TextEditingController(text: '0');
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _allergiesCtrl = TextEditingController();
  final _timeCtrl = TextEditingController(text: '11:00');
  final _searchCtrl = TextEditingController();

  String _sex = 'F';
  String _skin = 'III';
  bool _saving = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<Patient> _patients = [];
  String? _nextToken;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFirstPage());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _ageMonthsCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _allergiesCtrl.dispose();
    _timeCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFirstPage() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(patientRepositoryProvider)
          .fetchPatientsForRole(
            user.role,
            limit: 15,
            search: _searchCtrl.text.trim().isEmpty
                ? null
                : _searchCtrl.text.trim(),
          );
      if (mounted) {
        setState(() {
          _patients = res.items;
          _nextToken = res.nextToken;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    final user = ref.read(authControllerProvider).user;
    if (user == null || _nextToken == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final res = await ref
          .read(patientRepositoryProvider)
          .fetchPatientsForRole(
            user.role,
            limit: 15,
            nextToken: _nextToken,
            search: _searchCtrl.text.trim().isEmpty
                ? null
                : _searchCtrl.text.trim(),
          );
      if (mounted) {
        setState(() {
          _patients = [..._patients, ...res.items];
          _nextToken = res.nextToken;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _register() async {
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }

    setState(() => _saving = true);
    try {
      await ref
          .read(patientRepositoryProvider)
          .registerPatient(
            name: _nameCtrl.text.trim(),
            age: age!,
            ageMonths: ageMonths,
            address: _addressCtrl.text.trim(),
            sex: _sex,
            skinType: _skin,
            allergies: _allergiesCtrl.text.trim(),
            phone: _phoneCtrl.text.trim(),
            visitTime: _timeCtrl.text.trim(),
          );
      _nameCtrl.clear();
      _ageCtrl.clear();
      _ageMonthsCtrl.text = '0';
      _addressCtrl.clear();
      _phoneCtrl.clear();
      _allergiesCtrl.clear();
      ref.invalidate(patientsListProvider);
      ref.invalidate(queueControllerProvider);
      await _loadFirstPage();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Patient registered and added to today\'s IST queue.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openEdit(Patient p) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PatientEditSheet(
        patient: p,
        onSaved: () {
          ref.invalidate(patientsListProvider);
          _loadFirstPage();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    final canRegister = user?.role != StaffRole.billing;

    return RefreshIndicator(
      onRefresh: _loadFirstPage,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Patients',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(
            canRegister
                ? 'Register, search, edit history, consent & queue'
                : 'Billing directory (name, phone, ID only)',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (canRegister) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Search patient by name, mobile, or ID',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _loadFirstPage(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _loadFirstPage,
                  child: const Text('Search'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Register patient',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: 200,
                          child: TextField(
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Name',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 90,
                          child: TextField(
                            controller: _ageCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Age (yrs)',
                            ),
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
                          width: 100,
                          child: DropdownButtonFormField<String>(
                            value: _sex,
                            decoration: const InputDecoration(labelText: 'Sex'),
                            items: ['F', 'M', 'Other']
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(s),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setState(() => _sex = v ?? 'F'),
                          ),
                        ),
                        SizedBox(
                          width: 140,
                          child: DropdownButtonFormField<String>(
                            value: _skin,
                            decoration: const InputDecoration(
                              labelText: 'Skin type',
                            ),
                            items: ['I', 'II', 'III', 'IV', 'V', 'VI']
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(s),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _skin = v ?? 'III'),
                          ),
                        ),
                        SizedBox(
                          width: 170,
                          child: TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Mobile (10 digits)',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 180,
                          child: TextField(
                            controller: _allergiesCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Allergies',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: TextField(
                            controller: _addressCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Address (optional)',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: _timeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Visit time',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _saving ? null : _register,
                      child: Text(
                        _saving ? 'Saving...' : 'Register and add to queue',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (_loading && _patients.isEmpty)
            const LoadingView(message: 'Loading patients...')
          else if (_error != null && _patients.isEmpty)
            ErrorView(message: _error!, onRetry: _loadFirstPage)
          else if (_patients.isEmpty)
            const EmptyView(message: 'No matching patients found.')
          else
            Card(
              child: Column(
                children: [
                  ..._patients.map((p) {
                    final details = p.age != null
                        ? '${p.patientCode} • Age ${p.ageAtLastVisitLabel} • ${p.sex ?? ''} • Skin ${p.fitzpatrickSkinType ?? '-'} • Allergies: ${p.allergies ?? 'None'}'
                        : '${p.patientCode} • Mobile: ${p.phone}';
                    return ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: VeayosColors.brandTeal,
                        foregroundColor: Colors.white,
                        child: Icon(Icons.person_outline),
                      ),
                      title: Text(
                        p.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(details),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Patient Profile & Ledger',
                            icon: const Icon(Icons.folder_shared_outlined),
                            onPressed: () => context.go('/patients/${p.id}'),
                          ),
                          if (canRegister)
                            IconButton(
                              tooltip: 'Edit & Consent',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _openEdit(p),
                            ),
                        ],
                      ),
                    );
                  }),
                  if (_nextToken != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: OutlinedButton(
                        onPressed: _loadingMore ? null : _loadMore,
                        child: Text(
                          _loadingMore ? 'Loading...' : 'Load more patients',
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
