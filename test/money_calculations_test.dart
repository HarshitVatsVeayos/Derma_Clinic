// File: test/money_calculations_test.dart
// Purpose: Unit tests for all integer-paise money calculations: formatting,
// bill totals/status, inclusive GST split (default 0 and 18%), and refund limits.
// Used by: `flutter test`.
// Security note: Uses synthetic test values only; zero floating-point math.

import 'package:derma/features/records/domain/billing_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MoneyCalculator (Integer Paise)', () {
    test(
      'formatPaise formats positive, zero, and negative paise without floats',
      () {
        expect(formatPaise(0), '₹0');
        expect(formatPaise(50000), '₹500');
        expect(formatPaise(12505), '₹125.05');
        expect(formatPaise(-20000), '-₹200');
      },
    );

    test(
      'computeBillTotals computes paid, balance, and Unpaid/Partial/Paid status',
      () {
        final unpaid = MoneyCalculator.computeBillTotals(50000, 0);
        expect(unpaid.paidAmountPaise, 0);
        expect(unpaid.balancePaise, 50000);
        expect(unpaid.status, 'Unpaid');

        final partial = MoneyCalculator.computeBillTotals(50000, 20000);
        expect(partial.paidAmountPaise, 20000);
        expect(partial.balancePaise, 30000);
        expect(partial.status, 'Partial');

        final paid = MoneyCalculator.computeBillTotals(50000, 50000);
        expect(paid.paidAmountPaise, 50000);
        expect(paid.balancePaise, 0);
        expect(paid.status, 'Paid');
      },
    );

    test(
      'computeGstBreakdown defaults to 0% and splits 18% GST cleanly in paise',
      () {
        final zeroGst = MoneyCalculator.computeGstBreakdown(50000, 0);
        expect(zeroGst.taxablePaise, 50000);
        expect(zeroGst.cgstPaise, 0);
        expect(zeroGst.sgstPaise, 0);
        expect(zeroGst.totalPaise, 50000);

        final gst18 = MoneyCalculator.computeGstBreakdown(118000, 18);
        expect(gst18.taxablePaise, 100000);
        expect(gst18.cgstPaise, 9000);
        expect(gst18.sgstPaise, 9000);
        expect(gst18.taxablePaise + gst18.cgstPaise + gst18.sgstPaise, 118000);

        // Odd paise amount preserves exact sum
        final oddGst = MoneyCalculator.computeGstBreakdown(50000, 18);
        expect(
          oddGst.taxablePaise + oddGst.cgstPaise + oddGst.sgstPaise,
          50000,
        );
      },
    );

    test('validateRefund enforces refund <= remaining receipt amount', () {
      expect(
        MoneyCalculator.validateRefund(
          originalReceiptPaise: 50000,
          alreadyRefundedPaise: 0,
          requestedRefundPaise: 0,
        ),
        isNotNull,
      );
      expect(
        MoneyCalculator.validateRefund(
          originalReceiptPaise: 50000,
          alreadyRefundedPaise: 20000,
          requestedRefundPaise: 30001,
        ),
        isNotNull,
      );
      expect(
        MoneyCalculator.validateRefund(
          originalReceiptPaise: 50000,
          alreadyRefundedPaise: 20000,
          requestedRefundPaise: 30000,
        ),
        isNull,
      );
    });
  });
}
