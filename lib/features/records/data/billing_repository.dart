// File: lib/features/records/data/billing_repository.dart
// Purpose: Repository for listing bills/payments, issuing bills, and recording
// payments in integer paise via AppSync.
// Used by: records_page.dart and consultation_page.dart.
// Security note: Server calculates paidAmountPaise, balancePaise, and status.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../domain/billing_models.dart';

/// Provides [BillingRepository] to Records and Consultation screens.
final billingRepositoryProvider = Provider<BillingRepository>((ref) {
  return BillingRepository(AppSyncClient());
});

/// Handles Bill and Payment GraphQL operations.
class BillingRepository {
  BillingRepository(this._client);
  final AppSyncClient _client;

  /// Fetches all bills for the caller's clinic.
  Future<List<Bill>> fetchBills() async {
    const doc = 'query FetchBills { fetchBills }';
    final data = await _client.query('fetchBills', doc);
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(Bill.fromJson).toList();
  }

  /// Fetches all payment receipts for the caller's clinic.
  Future<List<Payment>> fetchPayments() async {
    const doc = 'query FetchPayments { fetchPayments }';
    final data = await _client.query('fetchPayments', doc);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Payment.fromJson)
        .toList();
  }

  /// Issues a new bill in integer paise.
  Future<void> issueBill({
    required String patientId,
    String? visitId,
    required String billType,
    required String itemDescription,
    required int amountPaise,
    int? paidNowPaise,
    String mode = 'Cash',
  }) async {
    const doc = r'''
      mutation IssueBill(
        $patientId: String!,
        $visitId: String,
        $billType: String!,
        $itemDescription: String!,
        $amountPaise: Int!,
        $paidNowPaise: Int,
        $mode: String
      ) {
        issueBill(
          patientId: $patientId,
          visitId: $visitId,
          billType: $billType,
          itemDescription: $itemDescription,
          amountPaise: $amountPaise,
          paidNowPaise: $paidNowPaise,
          mode: $mode
        )
      }
    ''';
    await _client.mutate(
      'issueBill',
      doc,
      variables: {
        'patientId': patientId,
        'visitId': visitId,
        'billType': billType,
        'itemDescription': itemDescription,
        'amountPaise': amountPaise,
        'paidNowPaise': paidNowPaise,
        'mode': mode,
      },
    );
  }

  /// Records a payment against [billId] in integer paise.
  Future<void> recordPayment({
    required String billId,
    required int amountPaise,
    required String mode,
  }) async {
    const doc = r'''
      mutation RecordPay($billId: String!, $amountPaise: Int!, $mode: String!) {
        recordPayment(billId: $billId, amountPaise: $amountPaise, mode: $mode)
      }
    ''';
    await _client.mutate(
      'recordPayment',
      doc,
      variables: {'billId': billId, 'amountPaise': amountPaise, 'mode': mode},
    );
  }
}
