// File: lib/features/queue/presentation/queue_page.dart
// Purpose: Today's IST visit queue (auto-resets by date in IST), status changes
// (Waiting / InConsultation / Done / Reopen), pagination, and Appointments check-in.
// Used by: app_router.dart (/queue).
// Security note: Never calls AWS directly; uses QueueRepository.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../records/presentation/records_page.dart';
import '../data/queue_repository.dart';
import '../domain/queue_entry.dart';

/// Loads booked appointments via [QueueRepository].
final appointmentsProvider = FutureProvider<List<Appointment>>((ref) {
  final user = ref.watch(authControllerProvider).user;
  if (user == null || user.role == StaffRole.billing) {
    return Future.value(const []);
  }
  return ref.watch(queueRepositoryProvider).fetchAppointments();
});

/// Loads the first page of today's IST queue via [QueueRepository].
final queueControllerProvider = FutureProvider<List<QueueEntry>>((ref) async {
  final res = await ref.watch(queueRepositoryProvider).fetchQueue(limit: 25);
  return res.items;
});

/// Today's IST visit queue and appointments check-in screen.
class QueuePage extends ConsumerStatefulWidget {
  const QueuePage({super.key});

  @override
  ConsumerState<QueuePage> createState() => _QueuePageState();
}

class _QueuePageState extends ConsumerState<QueuePage> {
  bool _busy = false;

  Future<void> _setOwnershipMode(String mode) async {
    setState(() => _busy = true);
    try {
      await ref.read(queueRepositoryProvider).setQueueOwnershipMode(mode);
      ref.invalidate(clinicSettingsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(String id, String status) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(queueRepositoryProvider)
          .updateStatus(queueEntryId: id, status: status);
      ref.invalidate(queueControllerProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkIn(String appointmentId) async {
    setState(() => _busy = true);
    try {
      await ref.read(queueRepositoryProvider).checkInAppointment(appointmentId);
      ref.invalidate(queueControllerProvider);
      ref.invalidate(appointmentsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    final asyncQueue = ref.watch(queueControllerProvider);
    final asyncAppts = ref.watch(appointmentsProvider);
    final clinicCfg = ref.watch(clinicSettingsProvider).valueOrNull;
    final ownershipMode = clinicCfg?.queueOwnershipMode ?? 'ReceptionLed';
    final isDoctor = user?.role == StaffRole.doctor;
    final isReception = user?.role == StaffRole.reception;
    final canMutate = user?.role != StaffRole.billing;
    final canChangeStatus =
        canMutate && !(ownershipMode == 'DoctorLed' && isReception);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(queueControllerProvider);
        ref.invalidate(appointmentsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Today's visit queue",
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${todayIstDate()} (IST) • ${ownershipMode == 'DoctorLed' ? 'Doctor-led' : 'Reception-led'} ownership',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Reception-led'),
                    selected: ownershipMode == 'ReceptionLed',
                    onSelected: isDoctor && !_busy
                        ? (_) => _setOwnershipMode('ReceptionLed')
                        : null,
                  ),
                  ChoiceChip(
                    label: const Text('Doctor-led'),
                    selected: ownershipMode == 'DoctorLed',
                    onSelected: isDoctor && !_busy
                        ? (_) => _setOwnershipMode('DoctorLed')
                        : null,
                  ),
                  if (canMutate)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: VeayosColors.brandTeal,
                      ),
                      onPressed: () => context.go('/patients'),
                      icon: const Icon(Icons.add),
                      label: const Text('Add patient'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          asyncQueue.when(
            loading: () =>
                const LoadingView(message: 'Loading today\'s IST queue...'),
            error: (err, _) => ErrorView(
              message: err.toString().replaceFirst('Exception: ', ''),
              onRetry: () => ref.invalidate(queueControllerProvider),
            ),
            data: (entries) {
              if (entries.isEmpty) {
                return EmptyView(
                  message: 'No patients in today\'s IST queue yet.',
                  action: canMutate
                      ? ElevatedButton(
                          onPressed: () => context.go('/patients'),
                          child: const Text('Register a patient'),
                        )
                      : null,
                );
              }
              return Card(
                child: Column(
                  children: entries.map((q) {
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: VeayosColors.headerBlue,
                        foregroundColor: Colors.white,
                        child: Text('${q.tokenNumber}'),
                      ),
                      title: Text(
                        '${q.patientName.isNotEmpty ? q.patientName : 'Patient'} (${q.patientCode.isNotEmpty ? q.patientCode : q.patientId.substring(0, 6)}) • ${q.visitTime}',
                      ),
                      subtitle: Text(
                        'IST Date: ${q.visitDate} • Status: ${q.statusLabel}',
                      ),
                      trailing: _busy || !canChangeStatus
                          ? null
                          : _buildAction(q, isDoctor),
                    );
                  }).toList(),
                ),
              );
            },
          ),
          if (canMutate) ...[
            const SizedBox(height: 20),
            Text(
              'Appointments',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            asyncAppts.when(
              loading: () =>
                  const LoadingView(message: 'Loading appointments...'),
              error: (err, _) => ErrorView(
                message: err.toString().replaceFirst('Exception: ', ''),
                onRetry: () => ref.invalidate(appointmentsProvider),
              ),
              data: (appts) {
                if (appts.isEmpty) {
                  return const EmptyView(message: 'No booked appointments.');
                }
                return Card(
                  child: Column(
                    children: appts.map((a) {
                      return ListTile(
                        leading: const Icon(
                          Icons.event_available_outlined,
                          color: VeayosColors.brandTeal,
                        ),
                        title: Text('Patient ${a.patientId.substring(0, 8)}'),
                        subtitle: Text(
                          '${a.appointmentDate} at ${a.appointmentTime}',
                        ),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: VeayosColors.brandTeal,
                          ),
                          onPressed: _busy ? null : () => _checkIn(a.id),
                          child: const Text('Check in'),
                        ),
                      );
                    }).toList(),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget? _buildAction(QueueEntry q, bool isDoctor) {
    if (q.status == 'Done') {
      return OutlinedButton(
        onPressed: () => _setStatus(q.id, 'Waiting'),
        child: const Text('Reopen'),
      );
    }
    if (q.status == 'Waiting') {
      return ElevatedButton(
        onPressed: () => _setStatus(q.id, 'InConsultation'),
        child: const Text('Move to consultation'),
      );
    }
    if (isDoctor) {
      return ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: VeayosColors.brandTeal,
        ),
        onPressed: () => context.go(
          '/consultation?patientId=${q.patientId}&queueId=${q.id}',
        ),
        child: const Text('Open consultation'),
      );
    }
    return const Chip(label: Text('In consultation'));
  }
}
