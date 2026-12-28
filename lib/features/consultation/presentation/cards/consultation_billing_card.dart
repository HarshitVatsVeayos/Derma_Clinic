// File: lib/features/consultation/presentation/cards/consultation_billing_card.dart
// Purpose: Card 3 of the single-page consultation — Treatment Plan & Billing,
// carried-forward unpaid balances from prior visits, and per-bill payment entry
// keeping each bill's idempotencyKey until server confirmation.
// Used by: consultation_page.dart.
// Security note: Autosave never writes a payment; payments only run on explicit button tap.

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/single_line_field_row.dart';
import '../../../records/data/billing_repository.dart';
import '../../../records/domain/billing_models.dart';

final consultationLedgerProvider = FutureProvider.family<PatientLedger, String>(
  (ref, patientId) {
    return ref.watch(billingRepositoryProvider).fetchPatientLedger(patientId);
  },
);

/// Card 3: Treatment plan, carried-forward balance, and per-bill payment rows.
class ConsultationBillingCard extends ConsumerStatefulWidget {
  const ConsultationBillingCard({
    super.key,
    required this.patientId,
    this.visitId,
  });

  final String patientId;
  final String? visitId;

  @override
  ConsumerState<ConsultationBillingCard> createState() =>
      _ConsultationBillingCardState();
}

class _ConsultationBillingCardState
    extends ConsumerState<ConsultationBillingCard> {
  final _descCtrl = TextEditingController(text: 'Consultation fee');
  final _amountCtrl = TextEditingController(text: '500');
  String _billType = 'Consultation';
  bool _busy = false;

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _issueBill() async {
    final rupees = int.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (rupees <= 0 || _descCtrl.text.trim().isEmpty) {
      _msg('Enter a valid item description and rupee amount.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(billingRepositoryProvider)
          .issueBill(
            patientId: widget.patientId,
            visitId: widget.visitId,
            billType: _billType,
            itemDescription: _descCtrl.text.trim(),
            amountPaise: rupees * 100,
          );
      ref.invalidate(consultationLedgerProvider(widget.patientId));
      _msg('Bill added.');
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
    final ledger = ref
        .watch(consultationLedgerProvider(widget.patientId))
        .valueOrNull;
    final bills = ledger?.bills ?? const <Bill>[];
    final carriedForwardPaise = bills
        .where((b) => b.balancePaise > 0 && b.visitId != widget.visitId)
        .fold<int>(0, (sum, b) => sum + b.balancePaise);
    // Section tick reflects THIS visit's bills only, never carried-forward balances.
    final hasThisVisitTick =
        widget.visitId != null && bills.any((b) => b.visitId == widget.visitId);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '3. Treatment Plan & Billing',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                if (hasThisVisitTick)
                  Icon(
                    Icons.check_circle,
                    color: VeayosColors.accentText(context),
                    size: 20,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (carriedForwardPaise > 0) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: VeayosColors.kpiCoral.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Carried-forward unpaid balance: ${formatPaise(carriedForwardPaise)}',
                  style: const TextStyle(
                    color: VeayosColors.kpiCoral,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            SingleLineFieldRow(
              items: [
                LineFieldItem(
                  minWidth: 160,
                  child: DropdownButtonFormField<String>(
                    value: _billType,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: ['Consultation', 'Procedure']
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _billType = v ?? 'Consultation'),
                  ),
                ),
                LineFieldItem(
                  flex: 2,
                  minWidth: 180,
                  child: TextField(
                    controller: _descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Procedure / Item',
                    ),
                  ),
                ),
                LineFieldItem(
                  minWidth: 110,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Fee ₹'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _busy ? null : _issueBill,
              child: const Text('Add bill item'),
            ),
            if (bills.isNotEmpty) ...[
              const Divider(height: 20),
              ...bills
                  .take(5)
                  .map(
                    (b) => _UnpaidBillRow(
                      key: ValueKey('bill-row-${b.id}'),
                      bill: b,
                      patientId: widget.patientId,
                      onNotify: _msg,
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UnpaidBillRow extends ConsumerStatefulWidget {
  const _UnpaidBillRow({
    super.key,
    required this.bill,
    required this.patientId,
    required this.onNotify,
  });

  final Bill bill;
  final String patientId;
  final ValueChanged<String> onNotify;

  @override
  ConsumerState<_UnpaidBillRow> createState() => _UnpaidBillRowState();
}

class _UnpaidBillRowState extends ConsumerState<_UnpaidBillRow> {
  static final _rng = Random.secure();
  late final TextEditingController _payCtrl = TextEditingController(
    text: (widget.bill.balancePaise ~/ 100).toString(),
  );
  String _mode = 'Cash';
  bool _busy = false;
  late String _idempotencyKey = _newKey();

  static String _newKey() {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final r = _rng.nextInt(1 << 30).toRadixString(36);
    return 'pay-$ts-$r';
  }

  @override
  void dispose() {
    _payCtrl.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    final rupees = int.tryParse(_payCtrl.text.trim()) ?? 0;
    if (rupees <= 0) {
      widget.onNotify('Enter payment rupees > 0.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(billingRepositoryProvider)
          .recordPayment(
            billId: widget.bill.id,
            amountPaise: rupees * 100,
            mode: _mode,
            idempotencyKey: _idempotencyKey,
          );
      _idempotencyKey = _newKey();
      ref.invalidate(consultationLedgerProvider(widget.patientId));
      widget.onNotify('Payment recorded.');
    } catch (e) {
      widget.onNotify(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bill;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${b.billType}: ${b.itemDescription} (${b.status})',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(
            'Total ${formatPaise(b.amountPaise)} • Paid ${formatPaise(b.paidAmountPaise)} • Due ${formatPaise(b.balancePaise)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (b.balancePaise > 0) ...[
            const SizedBox(height: 6),
            SingleLineFieldRow(
              items: [
                LineFieldItem(
                  minWidth: 110,
                  child: TextField(
                    controller: _payCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Pay ₹',
                      isDense: true,
                    ),
                  ),
                ),
                LineFieldItem(
                  minWidth: 130,
                  child: DropdownButtonFormField<String>(
                    value: _mode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Mode',
                      isDense: true,
                    ),
                    items: ['Cash', 'UPI', 'Card']
                        .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                        .toList(),
                    onChanged: (v) => setState(() => _mode = v ?? 'Cash'),
                  ),
                ),
                LineFieldItem(
                  minWidth: 160,
                  child: OutlinedButton(
                    onPressed: _busy ? null : _pay,
                    child: Text(_busy ? 'Saving...' : 'Record payment'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
