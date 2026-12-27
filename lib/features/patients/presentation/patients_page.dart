// File: lib/features/patients/presentation/patients_page.dart
// Purpose: Patient registration, directory (role-scoped), and consent actions
// with loading, empty, error, and offline states.
// Used by: app_router.dart (/patients).
// Security note: Billing sees only name, phone, and patientCode; cannot register.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../queue/presentation/queue_page.dart';
import '../data/patient_repository.dart';
import '../domain/patient.dart';

/// Loads patients for the current user's role.
final patientsListProvider = FutureProvider<List<Patient>>((ref) {
  final user = ref.watch(authControllerProvider).user;
  if (user == null) return Future.value(const []);
  return ref.watch(patientRepositoryProvider).fetchPatientsForRole(user.role);
});

/// Patients screen (register + directory + photo consent shortcut).
class PatientsPage extends ConsumerStatefulWidget {
  const PatientsPage({super.key});

  @override
  ConsumerState<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends ConsumerState<PatientsPage> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _allergiesCtrl = TextEditingController();
  final _timeCtrl = TextEditingController(text: '11:00');
  String _sex = 'F';
  String _skin = 'III';
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _phoneCtrl.dispose();
    _allergiesCtrl.dispose();
    _timeCtrl.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final age = int.tryParse(_ageCtrl.text.trim());
    if (_nameCtrl.text.trim().isEmpty || age == null || age < 0 || age > 120) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid patient name and age (0-120).'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await ref
          .read(patientRepositoryProvider)
          .registerPatient(
            name: _nameCtrl.text.trim(),
            age: age,
            sex: _sex,
            skinType: _skin,
            allergies: _allergiesCtrl.text.trim(),
            phone: _phoneCtrl.text.trim(),
            visitTime: _timeCtrl.text.trim(),
          );
      _nameCtrl.clear();
      _ageCtrl.clear();
      _phoneCtrl.clear();
      _allergiesCtrl.clear();
      ref.invalidate(patientsListProvider);
      ref.invalidate(queueListProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Patient registered and added to queue.'),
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

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    final asyncPatients = ref.watch(patientsListProvider);
    final canRegister = user?.role != StaffRole.billing;

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(patientsListProvider),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Patients',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            canRegister
                ? 'Register once, then add to the queue'
                : 'Billing directory (name, phone, ID only)',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (canRegister) ...[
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
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: 220,
                          child: TextField(
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Name',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: _ageCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Age'),
                          ),
                        ),
                        SizedBox(
                          width: 110,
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
                          width: 150,
                          child: DropdownButtonFormField<String>(
                            value: _skin,
                            decoration: const InputDecoration(
                              labelText: 'Fitzpatrick skin',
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
                          width: 180,
                          child: TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Mobile (10 digits)',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: TextField(
                            controller: _allergiesCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Allergies',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: TextField(
                            controller: _timeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Visit time',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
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
            const SizedBox(height: 16),
          ],
          asyncPatients.when(
            loading: () => const LoadingView(message: 'Loading patients...'),
            error: (err, _) => ErrorView(
              message: err.toString().replaceFirst('Exception: ', ''),
              onRetry: () => ref.invalidate(patientsListProvider),
            ),
            data: (patients) {
              if (patients.isEmpty) {
                return const EmptyView(
                  message: 'No patients registered in this clinic yet.',
                );
              }
              return Card(
                child: Column(
                  children: patients.map((p) {
                    final details = p.age != null
                        ? '${p.patientCode} • Age ${p.age} ${p.sex ?? ''} • Skin ${p.fitzpatrickSkinType ?? '-'} • Allergies: ${p.allergies ?? 'None'}'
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
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
