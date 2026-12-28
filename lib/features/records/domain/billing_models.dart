// File: lib/features/records/domain/billing_models.dart
// Purpose: Domain models for Bill, Payment, ClinicBillingSettings, PatientLedger,
// and pure integer-paise MoneyCalculator helpers (zero floating point).
// Used by: billing_repository.dart, records_page.dart, pdf_generator.dart, and unit tests.
// Security note: Bills never contain diagnosis; server calculates totals and balances.

/// Formats integer paise (e.g., 50000 or -20000) into rupees string ('₹500', '-₹200.50')
/// using strictly integer division and modulo (no floating-point math).
String formatPaise(int paise) {
  final sign = paise < 0 ? '-' : '';
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final rem = abs % 100;
  if (rem == 0) return '$sign₹$rupees';
  return '$sign₹$rupees.${rem.toString().padLeft(2, '0')}';
}

/// Pure integer-paise calculations for bills, GST breakdown, and refunds.
class MoneyCalculator {
  MoneyCalculator._();

  /// Computes inclusive GST breakdown in integer paise.
  /// Guarantees `taxablePaise + cgstPaise + sgstPaise == totalPaise`.
  static ({int taxablePaise, int cgstPaise, int sgstPaise, int totalPaise})
  computeGstBreakdown(int totalPaise, int gstPercent) {
    if (totalPaise <= 0 || gstPercent <= 0) {
      return (
        taxablePaise: totalPaise,
        cgstPaise: 0,
        sgstPaise: 0,
        totalPaise: totalPaise,
      );
    }
    final taxable = (totalPaise * 100) ~/ (100 + gstPercent);
    final gst = totalPaise - taxable;
    final cgst = gst ~/ 2;
    final sgst = gst - cgst;
    return (
      taxablePaise: taxable,
      cgstPaise: cgst,
      sgstPaise: sgst,
      totalPaise: totalPaise,
    );
  }

  /// Computes paid, balance, and status from integer paise totals.
  static ({int paidAmountPaise, int balancePaise, String status})
  computeBillTotals(int amountPaise, int netPaidPaise) {
    final clampedPaid = netPaidPaise.clamp(0, amountPaise);
    final balance = amountPaise - clampedPaid;
    final status = balance == 0
        ? 'Paid'
        : (clampedPaid > 0 ? 'Partial' : 'Unpaid');
    return (
      paidAmountPaise: clampedPaid,
      balancePaise: balance,
      status: status,
    );
  }

  /// Validates that [requestedRefundPaise] is > 0 and does not exceed remaining receipt.
  static String? validateRefund({
    required int originalReceiptPaise,
    required int alreadyRefundedPaise,
    required int requestedRefundPaise,
  }) {
    if (requestedRefundPaise <= 0) {
      return 'Refund amount must be greater than zero.';
    }
    final remaining = originalReceiptPaise - alreadyRefundedPaise;
    if (requestedRefundPaise > remaining) {
      return 'Refund cannot exceed remaining receipt (${formatPaise(remaining)}).';
    }
    return null;
  }
}

/// Clinic billing, GST, queue ownership & default atlas settings.
class ClinicBillingSettings {
  const ClinicBillingSettings({
    required this.clinicId,
    required this.name,
    required this.address,
    required this.gstin,
    required this.gstPercent,
    required this.upiId,
    this.queueOwnershipMode = 'ReceptionLed',
    this.adultDefaultAtlasMode = 'front',
    this.childDefaultAtlasMode = 'child_body',
  });

  final String clinicId;
  final String name;
  final String address;
  final String gstin;
  final int gstPercent;
  final String upiId;
  final String queueOwnershipMode;
  final String adultDefaultAtlasMode;
  final String childDefaultAtlasMode;

  factory ClinicBillingSettings.fromJson(Map<String, dynamic> json) {
    return ClinicBillingSettings(
      clinicId: (json['clinicId'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      gstin: (json['gstin'] ?? '').toString(),
      gstPercent: (json['gstPercent'] as num?)?.toInt() ?? 0,
      upiId: (json['upiId'] ?? '').toString(),
      queueOwnershipMode: (json['queueOwnershipMode'] ?? 'ReceptionLed')
          .toString(),
      adultDefaultAtlasMode: (json['adultDefaultAtlasMode'] ?? 'front')
          .toString(),
      childDefaultAtlasMode: (json['childDefaultAtlasMode'] ?? 'child_body')
          .toString(),
    );
  }
}

/// Represents a clinic bill with server-calculated paidAmountPaise, balancePaise, and status.
class Bill {
  const Bill({
    required this.id,
    required this.patientId,
    this.visitId,
    required this.billType,
    required this.itemDescription,
    required this.amountPaise,
    required this.paidAmountPaise,
    required this.balancePaise,
    required this.status,
  });

  final String id;
  final String patientId;
  final String? visitId;
  final String billType;
  final String itemDescription;
  final int amountPaise;
  final int paidAmountPaise;
  final int balancePaise;
  final String status;

  factory Bill.fromJson(Map<String, dynamic> json) {
    return Bill(
      id: (json['id'] ?? '').toString(),
      patientId: (json['patientId'] ?? '').toString(),
      visitId: json['visitId']?.toString(),
      billType: (json['billType'] ?? 'Consultation').toString(),
      itemDescription: (json['itemDescription'] ?? '').toString(),
      amountPaise: (json['amountPaise'] as num?)?.toInt() ?? 0,
      paidAmountPaise: (json['paidAmountPaise'] as num?)?.toInt() ?? 0,
      balancePaise: (json['balancePaise'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? 'Unpaid').toString(),
    );
  }
}

/// Represents a payment receipt or refund entry against a [Bill].
class Payment {
  const Payment({
    required this.id,
    required this.billId,
    required this.patientId,
    required this.receiptCode,
    required this.amountPaise,
    required this.mode,
    required this.paidAt,
    this.refundOfPaymentId,
  });

  final String id;
  final String billId;
  final String patientId;
  final String receiptCode;
  final int amountPaise;
  final String mode;
  final String paidAt;
  final String? refundOfPaymentId;

  bool get isRefund => amountPaise < 0;

  factory Payment.fromJson(Map<String, dynamic> json) {
    return Payment(
      id: (json['id'] ?? '').toString(),
      billId: (json['billId'] ?? '').toString(),
      patientId: (json['patientId'] ?? '').toString(),
      receiptCode: (json['receiptCode'] ?? '').toString(),
      amountPaise: (json['amountPaise'] as num?)?.toInt() ?? 0,
      mode: (json['mode'] ?? 'Cash').toString(),
      paidAt: (json['paidAt'] ?? '').toString(),
      refundOfPaymentId: json['refundOfPaymentId']?.toString(),
    );
  }
}

/// Patient financial ledger returned by the server.
class PatientLedger {
  const PatientLedger({
    required this.bills,
    required this.payments,
    required this.totalBilledPaise,
    required this.netPaidPaise,
    required this.balancePaise,
  });

  final List<Bill> bills;
  final List<Payment> payments;
  final int totalBilledPaise;
  final int netPaidPaise;
  final int balancePaise;

  factory PatientLedger.fromJson(Map<String, dynamic> json) {
    final rawBills = (json['bills'] as List?) ?? const [];
    final rawPays = (json['payments'] as List?) ?? const [];
    return PatientLedger(
      bills: rawBills
          .whereType<Map<String, dynamic>>()
          .map(Bill.fromJson)
          .toList(),
      payments: rawPays
          .whereType<Map<String, dynamic>>()
          .map(Payment.fromJson)
          .toList(),
      totalBilledPaise: (json['totalBilledPaise'] as num?)?.toInt() ?? 0,
      netPaidPaise: (json['netPaidPaise'] as num?)?.toInt() ?? 0,
      balancePaise: (json['balancePaise'] as num?)?.toInt() ?? 0,
    );
  }
}
