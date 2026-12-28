// File: test/dashboard_and_settings_test.dart
// Purpose: Unit and widget tests for Parity Items 1 & 7: DashboardMetricsEngine
// (IST bucketing, future null vs 0, integer paise net revenue), all 6 Doctor-only
// dashboard templates, Profile diffing, Permit expiry status, and role gating.
// Used by: `flutter test`.
// Security note: Synthetic test data only; no real PHI or credentials.

import 'package:derma/core/widgets/state_views.dart';
import 'package:derma/features/auth/domain/auth_user.dart';
import 'package:derma/features/dashboard/domain/dashboard_metrics_engine.dart';
import 'package:derma/features/dashboard/domain/dashboard_models.dart';
import 'package:derma/features/dashboard/presentation/dashboard_layouts.dart';
import 'package:derma/features/doctor_settings/domain/doctor_settings_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DashboardMetricsEngine (Parity Item 1)', () {
    test('computes net revenue in integer paise (payments - refunds)', () {
      const entries = [
        DashboardReceiptEntry(
          paymentId: 'p1',
          receiptCode: 'RC-0001',
          patientName: 'A',
          amountPaise: 150000,
          mode: 'UPI',
          paidAt: '2026-12-28T06:00:00Z',
          isRefund: false,
        ),
        DashboardReceiptEntry(
          paymentId: 'p2',
          receiptCode: 'RC-0002',
          patientName: 'A',
          amountPaise: 50000,
          mode: 'Cash',
          paidAt: '2026-12-28T07:00:00Z',
          isRefund: true,
        ),
      ];
      expect(DashboardMetricsEngine.computeNetRevenuePaise(entries), 100000);
    });

    test('weekly buckets mark future days null and completed empty days 0', () {
      // 2026-12-28 is Monday; today is Wednesday 2026-12-30.
      final buckets = DashboardMetricsEngine.buildBuckets(
        window: DashboardWindow.weekly,
        referenceIstDate: '2026-12-28',
        todayIstDate: '2026-12-30',
        visits: const [
          DashboardVisitEntry(
            visitId: 'v1',
            patientId: 'pt1',
            patientName: 'Test',
            patientCode: 'P-0001',
            visitDate: '2026-12-28',
            diagnosis: 'Acne',
            status: 'Finalised',
          ),
        ],
      );
      expect(buckets.length, 7);
      expect(buckets[0].visitCount, 1); // Mon
      expect(buckets[1].visitCount, 0); // Tue (completed empty day -> 0)
      expect(buckets[2].isPartial, isTrue); // Wed (today)
      expect(buckets[3].isFuture, isTrue); // Thu (future -> null)
      expect(buckets[3].visitCount, isNull);
      expect(buckets[3].revenuePaise, isNull);
    });

    test(
      'monthly and quarterly buckets match clipped segments and partial month',
      () {
        final monthly = DashboardMetricsEngine.buildBuckets(
          window: DashboardWindow.monthly,
          referenceIstDate: '2026-12-15',
          todayIstDate: '2026-12-15',
        );
        expect(monthly.map((b) => b.key).toList(), [
          '1-6',
          '7-13',
          '14-20',
          '21-27',
          '28-31',
        ]);
        expect(monthly[2].isPartial, isTrue);
        expect(monthly[3].isFuture, isTrue);

        final quarterly = DashboardMetricsEngine.buildBuckets(
          window: DashboardWindow.quarterly,
          referenceIstDate: '2026-12-15',
          todayIstDate: '2026-12-15',
        );
        expect(quarterly.map((b) => b.label).toList(), ['Oct', 'Nov', 'Dec']);
        expect(quarterly[2].isPartial, isTrue);
      },
    );

    test('Dashboard route is Doctor-only in destinationsForRole', () {
      expect(
        destinationsForRole(
          StaffRole.doctor,
        ).any((d) => d.route == '/dashboard'),
        isTrue,
      );
      for (final r in [
        StaffRole.reception,
        StaffRole.assistant,
        StaffRole.billing,
        StaffRole.admin,
      ]) {
        expect(
          destinationsForRole(r).any((d) => d.route == '/dashboard'),
          isFalse,
        );
      }
    });

    testWidgets('all 6 Doctor dashboard templates render cleanly', (
      tester,
    ) async {
      for (final tpl in DashboardTemplate.values) {
        final data = DashboardMetricsData(
          todayIst: '2026-12-28',
          window: DashboardWindow.weekly,
          template: tpl,
          queueOwnershipMode: 'ReceptionLed',
          clinicName: 'VEAYOS Demo',
          todayPatientsCount: 2,
          totalPatientsCount: 15,
          totalRevenuePaise: 250000,
          todayQueue: const [
            DashboardQueueItem(
              queueEntryId: 'q1',
              patientId: 'pt1',
              patientName: 'Demo Patient',
              patientCode: 'P-0001',
              age: 29,
              tokenNumber: 1,
              visitTime: '10:00',
              status: 'InConsultation',
            ),
          ],
          series: DashboardMetricsEngine.buildBuckets(
            window: DashboardWindow.weekly,
            referenceIstDate: '2026-12-28',
            todayIstDate: '2026-12-28',
          ),
          latestReceipts: const [],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DashboardTemplateView(data: data, onTapBucket: (_) {}),
              ),
            ),
          ),
        );
        expect(find.text("Today's patients"), findsOneWidget);
      }
    });
  });

  group('Doctor MY SETTINGS (Parity Item 7)', () {
    test('DoctorProfileSettings.diffWith returns only modified fields', () {
      const before = DoctorProfileSettings(
        doctorName: 'Dr. A',
        email: 'a@example.com',
        qualification: 'MD',
        registrationNo: 'REG-1',
        clinicName: 'Clinic A',
        address: '101 Road',
        city: 'Pune',
        state: 'MH',
        pincode: '411001',
        contactPhone: '9876543210',
        whatsappNumber: '9876543210',
      );
      const after = DoctorProfileSettings(
        doctorName: 'Dr. A',
        email: 'a@example.com',
        qualification: 'MD',
        registrationNo: 'REG-1',
        clinicName: 'Clinic A',
        address: '101 Road',
        city: 'Mumbai',
        state: 'MH',
        pincode: '400001',
        contactPhone: '9876543210',
        whatsappNumber: '9876543210',
      );
      final diff = before.diffWith(after);
      expect(diff.keys.toSet(), {'City', 'Pincode'});
      expect(diff['City']?.before, 'Pune');
      expect(diff['City']?.after, 'Mumbai');
    });

    test(
      'DoctorPermit.expiryStatus classifies valid, expiringSoon, and expired',
      () {
        final today = DateTime(2026, 12, 28);
        const valid = DoctorPermit(
          id: '1',
          permitType: 'CEA',
          permitNumber: '1',
          issuingAuthority: 'State',
          issuedDate: '2026-01-01',
          expiryDate: '2027-06-01',
          status: 'active',
        );
        const soon = DoctorPermit(
          id: '2',
          permitType: 'CEA',
          permitNumber: '2',
          issuingAuthority: 'State',
          issuedDate: '2026-01-01',
          expiryDate: '2027-01-10',
          status: 'active',
        );
        const expired = DoctorPermit(
          id: '3',
          permitType: 'CEA',
          permitNumber: '3',
          issuingAuthority: 'State',
          issuedDate: '2025-01-01',
          expiryDate: '2026-12-01',
          status: 'active',
        );
        expect(valid.expiryStatus(today: today), PermitExpiryStatus.valid);
        expect(
          soon.expiryStatus(today: today),
          PermitExpiryStatus.expiringSoon,
        );
        expect(expired.expiryStatus(today: today), PermitExpiryStatus.expired);
      },
    );
  });
}
