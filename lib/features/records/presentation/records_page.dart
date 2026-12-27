// File: lib/features/records/presentation/records_page.dart
// Purpose: Clinic bills and payments screen (integer paise formatted as ₹)
// with loading, empty, error, and offline states.
// Used by: app_router.dart (/records, Doctor/Reception/Billing).
// Security note: Bills never display diagnosis; server calculates paid/balance/status.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../data/billing_repository.dart';
import '../domain/billing_models.dart';

/// Loads clinic bills via [BillingRepository].
final billsListProvider = FutureProvider<List<Bill>>((ref) {
  return ref.watch(billingRepositoryProvider).fetchBills();
});

/// Bills and payments management screen.
class RecordsPage extends ConsumerStatefulWidget {
  const RecordsPage({super.key});

  @override
  ConsumerState<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends ConsumerState<RecordsPage> {
  String _mode = 'Cash';
  bool _busy = false;

  Future<void> _markPaid(Bill bill) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(billingRepositoryProvider)
          .recordPayment(
            billId: bill.id,
            amountPaise: bill.balancePaise,
            mode: _mode,
          );
      ref.invalidate(billsListProvider);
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
    final asyncBills = ref.watch(billsListProvider);

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(billsListProvider),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bills and receipts',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Text('Server-calculated totals (paise)'),
                ],
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<String>(
                  value: _mode,
                  decoration: const InputDecoration(labelText: 'Payment mode'),
                  items: ['Cash', 'UPI', 'Card']
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) => setState(() => _mode = v ?? 'Cash'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          asyncBills.when(
            loading: () =>
                const LoadingView(message: 'Loading clinic bills...'),
            error: (err, _) => ErrorView(
              message: err.toString().replaceFirst('Exception: ', ''),
              onRetry: () => ref.invalidate(billsListProvider),
            ),
            data: (bills) {
              if (bills.isEmpty) {
                return const EmptyView(message: 'No bills recorded yet.');
              }
              return Card(
                child: Column(
                  children: bills.map((b) {
                    return ListTile(
                      title: Text(
                        '${b.billType}: ${b.itemDescription}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Fee ${formatPaise(b.amountPaise)} • Paid ${formatPaise(b.paidAmountPaise)} • Balance ${formatPaise(b.balancePaise)} • ${b.status}',
                      ),
                      trailing: b.balancePaise > 0
                          ? ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: VeayosColors.brandTeal,
                              ),
                              onPressed: _busy ? null : () => _markPaid(b),
                              child: const Text('Mark paid'),
                            )
                          : const Chip(label: Text('Paid')),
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
