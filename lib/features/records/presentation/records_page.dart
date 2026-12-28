// File: lib/features/records/presentation/records_page.dart
// Purpose: Clinic bills, part payments, receipts, refunds (cannot exceed receipt),
// clinic GSTIN/GST % settings (default 0), and cross-platform Tax Invoice PDF export.
// Used by: app_router.dart (/records, Doctor/Reception/Billing).
// Security note: All money is stored as integer paise; server calculates totals & balances.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../consultation/domain/lesion_pin_controller.dart';
import '../../patients/presentation/patients_page.dart';
import '../data/billing_repository.dart';
import '../data/pdf_generator.dart';
import '../domain/billing_models.dart';

final billsListProvider = FutureProvider<List<Bill>>((ref) {
  return ref.watch(billingRepositoryProvider).fetchBills();
});

final paymentsListProvider = FutureProvider<List<Payment>>((ref) {
  return ref.watch(billingRepositoryProvider).fetchPayments();
});

final clinicSettingsProvider = FutureProvider<ClinicBillingSettings>((ref) {
  return ref.watch(billingRepositoryProvider).getClinicSettings();
});

/// Bills, part payments, receipts, refunds, GST settings, and Invoice PDF screen.
class RecordsPage extends ConsumerStatefulWidget {
  const RecordsPage({super.key});

  @override
  ConsumerState<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends ConsumerState<RecordsPage> {
  String _mode = 'Cash';
  String _billType = 'Consultation';
  String? _selectedPatientId;
  bool _busy = false;

  final _itemCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  final _gstPctCtrl = TextEditingController();
  final _upiCtrl = TextEditingController();
  String _adultAtlasMode = 'front';
  String _childAtlasMode = 'child_body';
  bool _gstLoaded = false;

  @override
  void dispose() {
    _itemCtrl.dispose();
    _amountCtrl.dispose();
    _gstinCtrl.dispose();
    _gstPctCtrl.dispose();
    _upiCtrl.dispose();
    super.dispose();
  }

  /// Parses a whole-rupee input string into integer paise (no floating point).
  int? _parseRupeesToPaise(String text) {
    final rupees = int.tryParse(text.trim());
    if (rupees == null || rupees <= 0) return null;
    return rupees * 100;
  }

  Future<void> _addBill() async {
    final pid = _selectedPatientId;
    final paise = _parseRupeesToPaise(_amountCtrl.text);
    if (pid == null || _itemCtrl.text.trim().isEmpty || paise == null) {
      _showMsg(
        'Select a patient, enter item description, and enter a valid whole-rupee amount.',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(billingRepositoryProvider)
          .issueBill(
            patientId: pid,
            billType: _billType,
            itemDescription: _itemCtrl.text.trim(),
            amountPaise: paise,
          );
      _itemCtrl.clear();
      _amountCtrl.clear();
      ref.invalidate(billsListProvider);
      _showMsg('Bill added.');
    } catch (e) {
      _showMsg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recordPartPayment(Bill bill) async {
    final ctrl = TextEditingController(text: '${bill.balancePaise ~/ 100}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Payment for ${bill.itemDescription}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Amount in ₹ (Max ${formatPaise(bill.balancePaise)})',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Record'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final paise = _parseRupeesToPaise(ctrl.text);
    if (paise == null || paise > bill.balancePaise) {
      _showMsg('Enter a valid amount up to ${formatPaise(bill.balancePaise)}.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(billingRepositoryProvider)
          .recordPayment(billId: bill.id, amountPaise: paise, mode: _mode);
      ref.invalidate(billsListProvider);
      ref.invalidate(paymentsListProvider);
    } catch (e) {
      _showMsg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refundReceipt(
    Payment receipt,
    List<Payment> allPayments,
  ) async {
    final alreadyRefunded = allPayments
        .where((p) => p.refundOfPaymentId == receipt.id)
        .fold<int>(0, (s, p) => s + p.amountPaise.abs());
    final remaining = receipt.amountPaise - alreadyRefunded;
    if (remaining <= 0) {
      _showMsg('This receipt has already been fully refunded.');
      return;
    }

    final ctrl = TextEditingController(text: '${remaining ~/ 100}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Refund ${receipt.receiptCode}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Refund ₹ (Max ${formatPaise(remaining)})',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Refund'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final paise = _parseRupeesToPaise(ctrl.text) ?? 0;
    final err = MoneyCalculator.validateRefund(
      originalReceiptPaise: receipt.amountPaise,
      alreadyRefundedPaise: alreadyRefunded,
      requestedRefundPaise: paise,
    );
    if (err != null) {
      _showMsg(err);
      return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(billingRepositoryProvider)
          .refundPayment(paymentId: receipt.id, amountPaise: paise);
      ref.invalidate(billsListProvider);
      ref.invalidate(paymentsListProvider);
      _showMsg('Refund recorded.');
    } catch (e) {
      _showMsg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveGstSettings() async {
    final pct = int.tryParse(_gstPctCtrl.text.trim()) ?? 0;
    if (pct < 0 || pct > 100) {
      _showMsg('GST % must be 0 to 100.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(billingRepositoryProvider)
          .updateClinicSettings(
            gstin: _gstinCtrl.text.trim(),
            gstPercent: pct,
            upiId: _upiCtrl.text.trim(),
            adultDefaultAtlasMode: _adultAtlasMode,
            childDefaultAtlasMode: _childAtlasMode,
          );
      ref.invalidate(clinicSettingsProvider);
      _showMsg('Clinic GST/UPI settings saved.');
    } catch (e) {
      _showMsg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportInvoicePdf(
    ClinicBillingSettings clinic,
    List<Bill> bills,
    String patientName,
  ) async {
    final bytes = await PdfGenerator.buildInvoicePdf(
      clinic: clinic,
      patientName: patientName,
      date: DateTime.now().toIso8601String().split('T').first,
      bills: bills,
    );
    await PdfGenerator.printOrSave(bytes, 'veayos-invoice.pdf');
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    final asyncBills = ref.watch(billsListProvider);
    final asyncPayments = ref.watch(paymentsListProvider);
    final asyncSettings = ref.watch(clinicSettingsProvider);
    final patients = ref.watch(patientsListProvider).valueOrNull ?? const [];
    if (_selectedPatientId == null && patients.isNotEmpty) {
      _selectedPatientId = patients.first.id;
    }
    final settings = asyncSettings.valueOrNull;
    if (settings != null && !_gstLoaded) {
      _gstLoaded = true;
      _gstinCtrl.text = settings.gstin;
      _gstPctCtrl.text = '${settings.gstPercent}';
      _upiCtrl.text = settings.upiId;
      _adultAtlasMode = settings.adultDefaultAtlasMode;
      _childAtlasMode = settings.childDefaultAtlasMode;
    }

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(billsListProvider);
        ref.invalidate(paymentsListProvider);
        ref.invalidate(clinicSettingsProvider);
      },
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
                    'Bills, receipts & refunds',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Text(
                    'Integer paise • Server-calculated totals & balances',
                  ),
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
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add a bill',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if (patients.isNotEmpty)
                        SizedBox(
                          width: 200,
                          child: DropdownButtonFormField<String>(
                            value: _selectedPatientId,
                            decoration: const InputDecoration(
                              labelText: 'Patient',
                            ),
                            items: patients
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p.id,
                                    child: Text(p.name),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _selectedPatientId = v),
                          ),
                        ),
                      SizedBox(
                        width: 150,
                        child: DropdownButtonFormField<String>(
                          value: _billType,
                          decoration: const InputDecoration(labelText: 'Type'),
                          items: ['Consultation', 'Procedure', 'Product']
                              .map(
                                (t) =>
                                    DropdownMenuItem(value: t, child: Text(t)),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _billType = v ?? 'Consultation'),
                        ),
                      ),
                      SizedBox(
                        width: 200,
                        child: TextField(
                          controller: _itemCtrl,
                          decoration: const InputDecoration(labelText: 'Item'),
                        ),
                      ),
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: _amountCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Amount (₹)',
                          ),
                        ),
                      ),
                      ElevatedButton(
                        onPressed: _busy ? null : _addBill,
                        child: const Text('Add bill'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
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
                  children: [
                    if (settings != null)
                      ListTile(
                        title: Text(
                          'Tax Invoice (${settings.gstPercent}% GST)',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          'GSTIN: ${settings.gstin.isEmpty ? 'Not set' : settings.gstin}',
                        ),
                        trailing: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: VeayosColors.brandTeal,
                          ),
                          onPressed: () => _exportInvoicePdf(
                            settings,
                            bills,
                            'Clinic Patients',
                          ),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('Invoice PDF'),
                        ),
                      ),
                    ...bills.map(
                      (b) => ListTile(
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
                                onPressed: _busy
                                    ? null
                                    : () => _recordPartPayment(b),
                                child: const Text('Pay'),
                              )
                            : const Chip(label: Text('Paid')),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          asyncPayments.when(
            loading: () => const LoadingView(message: 'Loading receipts...'),
            error: (err, _) => ErrorView(
              message: err.toString().replaceFirst('Exception: ', ''),
              onRetry: () => ref.invalidate(paymentsListProvider),
            ),
            data: (payments) {
              if (payments.isEmpty) {
                return const EmptyView(message: 'No receipts yet.');
              }
              return Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'Receipts & refunds',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    ...payments.map(
                      (p) => ListTile(
                        leading: Icon(
                          p.isRefund ? Icons.undo : Icons.receipt_outlined,
                          color: p.isRefund
                              ? VeayosColors.kpiCoral
                              : VeayosColors.brandTeal,
                        ),
                        title: Text(
                          '${p.receiptCode} (${p.mode}) • ${formatPaise(p.amountPaise)}',
                        ),
                        subtitle: Text(p.paidAt.split('T').first),
                        // Refunds are Doctor-only on both UI and server.
                        trailing: p.isRefund
                            ? const Chip(label: Text('Refund'))
                            : (user?.role == StaffRole.doctor
                                  ? OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _refundReceipt(p, payments),
                                      child: const Text('Refund'),
                                    )
                                  : null),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          if (user?.role == StaffRole.doctor) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Clinic GST & UPI settings',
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
                            controller: _gstinCtrl,
                            decoration: const InputDecoration(
                              labelText: 'GSTIN',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 140,
                          child: TextField(
                            controller: _gstPctCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'GST % (default 0)',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: TextField(
                            controller: _upiCtrl,
                            decoration: const InputDecoration(
                              labelText: 'UPI ID',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 190,
                          child: DropdownButtonFormField<String>(
                            value: _adultAtlasMode,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Default Adult Atlas',
                            ),
                            items: AtlasMode.values
                                .map(
                                  (m) => DropdownMenuItem(
                                    value: m.key,
                                    child: Text(m.label),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _adultAtlasMode = v ?? 'front'),
                          ),
                        ),
                        SizedBox(
                          width: 190,
                          child: DropdownButtonFormField<String>(
                            value: _childAtlasMode,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Default Child Atlas',
                            ),
                            items: AtlasMode.values
                                .map(
                                  (m) => DropdownMenuItem(
                                    value: m.key,
                                    child: Text(m.label),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setState(
                              () => _childAtlasMode = v ?? 'child_body',
                            ),
                          ),
                        ),
                        ElevatedButton(
                          onPressed: _busy ? null : _saveGstSettings,
                          child: const Text('Save clinic settings'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
