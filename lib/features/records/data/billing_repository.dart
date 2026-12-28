// File: lib/features/records/data/billing_repository.dart
// Purpose: Repository for bills, part payments, receipts, refunds, patient ledger,
// and clinic GST/UPI settings via AppSync.
// Used by: records_page.dart, patient_profile_page.dart, print_rx_page.dart, consultation_page.dart.
// Security note: Server calculates all totals/balances and validates refunds.

import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../domain/billing_models.dart';

/// Provides [BillingRepository] to Records, Profile, and Consultation screens.
final billingRepositoryProvider = Provider<BillingRepository>((ref) {
  return BillingRepository(AppSyncClient());
});

/// Handles Bill, Payment, Refund, Ledger, and Clinic GST settings operations.
class BillingRepository {
  BillingRepository(this._client);
  final AppSyncClient _client;

  Future<List<Bill>> fetchBills() async {
    const doc = 'query FetchBills { fetchBills }';
    final data = await _client.query('fetchBills', doc);
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(Bill.fromJson).toList();
  }

  Future<List<Payment>> fetchPayments() async {
    const doc = 'query FetchPayments { fetchPayments }';
    final data = await _client.query('fetchPayments', doc);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Payment.fromJson)
        .toList();
  }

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

  static final _rng = Random.secure();

  /// Generates a unique per-action idempotency key so retries never double-record money.
  static String _newIdempotencyKey(String prefix) {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final rand = _rng.nextInt(1 << 30).toRadixString(36);
    return '$prefix-$ts-$rand';
  }

  Future<void> recordPayment({
    required String billId,
    required int amountPaise,
    required String mode,
    String? idempotencyKey,
  }) async {
    const doc = r'''
      mutation RecordPay(
        $billId: String!,
        $amountPaise: Int!,
        $mode: String!,
        $idempotencyKey: String!
      ) {
        recordPayment(
          billId: $billId,
          amountPaise: $amountPaise,
          mode: $mode,
          idempotencyKey: $idempotencyKey
        )
      }
    ''';
    await _client.mutate(
      'recordPayment',
      doc,
      variables: {
        'billId': billId,
        'amountPaise': amountPaise,
        'mode': mode,
        'idempotencyKey': idempotencyKey ?? _newIdempotencyKey('pay'),
      },
    );
  }

  Future<void> refundPayment({
    required String paymentId,
    required int amountPaise,
    String? idempotencyKey,
  }) async {
    const doc = r'''
      mutation RefundPay(
        $paymentId: String!,
        $amountPaise: Int!,
        $idempotencyKey: String!
      ) {
        refundPayment(
          paymentId: $paymentId,
          amountPaise: $amountPaise,
          idempotencyKey: $idempotencyKey
        )
      }
    ''';
    await _client.mutate(
      'refundPayment',
      doc,
      variables: {
        'paymentId': paymentId,
        'amountPaise': amountPaise,
        'idempotencyKey': idempotencyKey ?? _newIdempotencyKey('ref'),
      },
    );
  }

  Future<PatientLedger> fetchPatientLedger(String patientId) async {
    const doc = r'''
      query Ledger($patientId: String!) {
        fetchPatientLedger(patientId: $patientId)
      }
    ''';
    final data = await _client.query(
      'fetchPatientLedger',
      doc,
      variables: {'patientId': patientId},
    );
    return PatientLedger.fromJson(data as Map<String, dynamic>);
  }

  Future<ClinicBillingSettings> getClinicSettings() async {
    const doc = 'query GetCfg { getClinicBillingSettings }';
    final data = await _client.query('getClinicBillingSettings', doc);
    return ClinicBillingSettings.fromJson(data as Map<String, dynamic>);
  }

  Future<void> updateClinicSettings({
    required String gstin,
    required int gstPercent,
    required String upiId,
    String? adultDefaultAtlasMode,
    String? childDefaultAtlasMode,
  }) async {
    const doc = r'''
      mutation UpdCfg(
        $gstin: String,
        $gstPercent: Int,
        $upiId: String,
        $adultDefaultAtlasMode: String,
        $childDefaultAtlasMode: String
      ) {
        updateClinicBillingSettings(
          gstin: $gstin,
          gstPercent: $gstPercent,
          upiId: $upiId,
          adultDefaultAtlasMode: $adultDefaultAtlasMode,
          childDefaultAtlasMode: $childDefaultAtlasMode
        )
      }
    ''';
    await _client.mutate(
      'updateClinicBillingSettings',
      doc,
      variables: {
        'gstin': gstin,
        'gstPercent': gstPercent,
        'upiId': upiId,
        'adultDefaultAtlasMode': adultDefaultAtlasMode,
        'childDefaultAtlasMode': childDefaultAtlasMode,
      },
    );
  }
}
