// File: lib/features/queue/presentation/queue_page.dart
// Purpose: Today's visit queue screen (default landing screen after login).
// Supports Reception-led / Doctor-led toggle and status actions, with loading,
// empty, error, and offline states.
// Used by: app_router.dart (/queue).
// Security note: Never calls AWS directly; uses queueRepositoryProvider.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/queue_repository.dart';
import '../domain/queue_entry.dart';

/// Loads the clinic's today queue via [QueueRepository].
final queueListProvider = FutureProvider<List<QueueEntry>>((ref) {
  return ref.watch(queueRepositoryProvider).fetchQueue();
});

/// Today's visit queue screen.
class QueuePage extends ConsumerStatefulWidget {
  const QueuePage({super.key});

  @override
  ConsumerState<QueuePage> createState() => _QueuePageState();
}

class _QueuePageState extends ConsumerState<QueuePage> {
  String _ownershipMode = 'ReceptionLed';
  bool _busy = false;

  Future<void> _setStatus(String id, String status) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(queueRepositoryProvider)
          .updateStatus(queueEntryId: id, status: status);
      ref.invalidate(queueListProvider);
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
    final asyncQueue = ref.watch(queueListProvider);
    final isDoctor = user?.role == StaffRole.doctor;
    final canMutate = user?.role != StaffRole.billing;

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(queueListProvider),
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
                    '$_ownershipMode ownership',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Reception-led'),
                    selected: _ownershipMode == 'ReceptionLed',
                    onSelected: (_) =>
                        setState(() => _ownershipMode = 'ReceptionLed'),
                  ),
                  ChoiceChip(
                    label: const Text('Doctor-led'),
                    selected: _ownershipMode == 'DoctorLed',
                    onSelected: (_) =>
                        setState(() => _ownershipMode = 'DoctorLed'),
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
            loading: () => const LoadingView(message: 'Loading visit queue...'),
            error: (err, _) => ErrorView(
              message: err.toString().replaceFirst('Exception: ', ''),
              onRetry: () => ref.invalidate(queueListProvider),
            ),
            data: (entries) {
              if (entries.isEmpty) {
                return EmptyView(
                  message: 'No patients in today\'s queue yet.',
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
                        'Patient ${q.patientId.substring(0, 8)} • ${q.visitTime}',
                      ),
                      subtitle: Text(
                        'Date: ${q.visitDate} • Status: ${q.status}',
                      ),
                      trailing: _busy || !canMutate
                          ? null
                          : _buildAction(q, isDoctor),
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
