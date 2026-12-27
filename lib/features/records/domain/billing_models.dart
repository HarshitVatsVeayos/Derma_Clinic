// File: lib/features/records/domain/billing_models.dart
// Purpose: Domain models for Bill and Payment using integer paise.
// Used by: billing_repository.dart and records_page.dart.
// Security note: Bills never contain diagnosis; totals are calculated on the server.

/// Formats integer paise (e.g., 50000) into rupees string (e.g., '₹500').
String formatPaise(int paise) {
  final rupees = paise / 100.0;
  return rupees == rupees.roundToDouble()
      ? '₹${rupees.toInt()}'
      : '₹${rupees.toStringAsFixed(2)}';
}

/// Represents a clinic bill with server-calculated paidAmountPaise, balancePaise, and status.
class Bill {
  const Bill({
    required this.id,
    required this.patientId,
    required this.billType,
    required this.itemDescription,
    required this.amountPaise,
    required this.paidAmountPaise,
    required this.balancePaise,
    required this.status,
  });

  final String id;
  final String patientId;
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
      billType: (json['billType'] ?? 'Consultation').toString(),
      itemDescription: (json['itemDescription'] ?? '').toString(),
      amountPaise: (json['amountPaise'] as num?)?.toInt() ?? 0,
      paidAmountPaise: (json['paidAmountPaise'] as num?)?.toInt() ?? 0,
      balancePaise: (json['balancePaise'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? 'Unpaid').toString(),
    );
  }
}

/// Represents a payment receipt against a [Bill].
class Payment {
  const Payment({
    required this.id,
    required this.billId,
    required this.receiptCode,
    required this.amountPaise,
    required this.mode,
    required this.paidAt,
  });

  final String id;
  final String billId;
  final String receiptCode;
  final int amountPaise;
  final String mode;
  final String paidAt;

  factory Payment.fromJson(Map<String, dynamic> json) {
    return Payment(
      id: (json['id'] ?? '').toString(),
      billId: (json['billId'] ?? '').toString(),
      receiptCode: (json['receiptCode'] ?? '').toString(),
      amountPaise: (json['amountPaise'] as num?)?.toInt() ?? 0,
      mode: (json['mode'] ?? 'Cash').toString(),
      paidAt: (json['paidAt'] ?? '').toString(),
    );
  }
}
