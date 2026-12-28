// File: lib/features/queue/presentation/queue_entry_row.dart
// Purpose: Status-differentiated animated row for Today's Visit Queue matching
// design/dental/queue_waiting.png, queue_in_consult.png, and queue_status_menu.png.
// Used by: queue_page.dart.
// Security note: Pure presentation widget; status transitions are enforced on server.

import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motion.dart';
import '../domain/queue_entry.dart';

/// Animated queue row with distinct Waiting (amber), In consultation (teal/green),
/// and Done (muted check) visual treatments plus a 3-dot status menu.
class QueueEntryRow extends StatelessWidget {
  const QueueEntryRow({
    super.key,
    required this.entry,
    required this.index,
    required this.isDoctor,
    required this.canChangeStatus,
    required this.busy,
    required this.onChangeStatus,
    required this.onOpenConsultation,
  });

  final QueueEntry entry;
  final int index;
  final bool isDoctor;
  final bool canChangeStatus;
  final bool busy;
  final ValueChanged<String> onChangeStatus;
  final VoidCallback onOpenConsultation;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final isWaiting = entry.status == 'Waiting';
    final isActive = entry.status == 'InConsultation';

    final Color bg;
    final Color border;
    final Color statusColor;
    if (isActive) {
      bg = VeayosColors.brandTeal.withValues(alpha: isDark ? 0.18 : 0.12);
      border = VeayosColors.brandTeal;
      statusColor = isDark
          ? VeayosColors.brandTealBright
          : VeayosColors.brandTealDeep;
    } else if (isWaiting) {
      bg = Colors.orange.withValues(alpha: isDark ? 0.10 : 0.06);
      border = Colors.orange.withValues(alpha: 0.45);
      statusColor = isDark ? Colors.orangeAccent : Colors.orange.shade800;
    } else {
      bg = isDark
          ? VeayosColors.darkSurfaceMuted
          : VeayosColors.lightSurfaceMuted;
      border = isDark ? VeayosColors.darkBorder : VeayosColors.lightBorder;
      statusColor = isDark ? VeayosColors.kpiGreenDark : VeayosColors.kpiGreen;
    }

    final displayName = entry.patientName.isNotEmpty
        ? entry.patientName
        : 'Patient';
    final code = entry.patientCode.isNotEmpty
        ? entry.patientCode
        : entry.patientId.substring(0, 6);

    final statusPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: statusColor.withValues(alpha: 0.65)),
      ),
      child: Text(
        entry.statusLabel,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: statusColor,
        ),
      ),
    );

    final actions = !canChangeStatus || busy
        ? <Widget>[statusPill]
        : <Widget>[
            statusPill,
            if (isWaiting)
              ElevatedButton(
                onPressed: () => onChangeStatus('InConsultation'),
                child: const Text('Start consultation'),
              ),
            if (isActive) ...[
              ElevatedButton(
                onPressed: () => onChangeStatus('Done'),
                child: const Text('Mark done'),
              ),
              if (isDoctor)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: VeayosColors.brandTeal,
                    foregroundColor: VeayosColors.darkCanvas,
                  ),
                  onPressed: onOpenConsultation,
                  icon: const Icon(Icons.medical_services_outlined, size: 16),
                  label: const Text('Open consultation'),
                ),
            ],
            if (!isWaiting && !isActive)
              OutlinedButton(
                onPressed: () => onChangeStatus('Waiting'),
                child: const Text('Reopen'),
              ),
            PopupMenuButton<String>(
              tooltip: 'Change queue status',
              onSelected: onChangeStatus,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'Waiting',
                  enabled: entry.status != 'Waiting',
                  child: const Text('Set Waiting'),
                ),
                PopupMenuItem(
                  value: 'InConsultation',
                  enabled: entry.status != 'InConsultation',
                  child: const Text('Set In consultation'),
                ),
                PopupMenuItem(
                  value: 'Done',
                  enabled: entry.status != 'Done',
                  child: const Text('Set Done'),
                ),
              ],
            ),
          ];

    return AnimatedSection(
      index: index,
      child: AnimatedContainer(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 220),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border, width: isActive ? 1.6 : 1),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final compact = c.maxWidth < 680;
            final identity = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: statusColor,
                  foregroundColor: Colors.white,
                  child: Text(
                    '${entry.tokenNumber}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$displayName • $code',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'Time ${entry.visitTime} • IST ${entry.visitDate}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  identity,
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 6, children: actions),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: identity),
                const SizedBox(width: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
