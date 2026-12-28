// File: test/admin_console_test.dart
// Purpose: Unit and widget tests for Parity Item 8 (VEAYOS Admin Console):
// CSV duplicate code/name blocking, Admin-only zero-PHI navigation, and
// onboarding two doctors sequentially in one session without logging out.
// Used by: `flutter test`.
// Security note: Synthetic test data only; no real Cognito calls or PHI.

import 'package:derma/core/widgets/state_views.dart';
import 'package:derma/features/admin/data/admin_repository.dart';
import 'package:derma/features/admin/domain/admin_models.dart';
import 'package:derma/features/admin/domain/csv_preset_validator.dart';
import 'package:derma/features/admin/presentation/admin_onboard_page.dart';
import 'package:derma/features/auth/domain/auth_user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdminRepo implements AdminRepository {
  int count = 0;
  final List<AdminWorkspace> _workspaces = [];

  @override
  Future<AdminWorkspacesBundle> listWorkspaces() async {
    return AdminWorkspacesBundle(
      suggestedNextCode: 'D-${(count + 1).toString().padLeft(4, '0')}',
      workspaces: List.of(_workspaces),
      auditLogs: const [],
    );
  }

  @override
  Future<Map<String, dynamic>> onboardDoctor({
    required String clinicCode,
    required String doctorName,
    required String clinicName,
    required String email,
    String? whatsappNumber,
    String? idempotencyKey,
  }) async {
    count += 1;
    _workspaces.add(
      AdminWorkspace(
        clinicId: 'c-$count',
        clinicCode: clinicCode,
        clinicName: clinicName,
        doctorName: doctorName,
        doctorEmailMasked: 'do***@veayos.test',
        accountStatus: 'active',
        billingStatus: 'Paid',
        welcomePdfStatus: 'Generated',
        welcomeAttempts: 1,
        adultDefaultAtlasMode: 'front',
        childDefaultAtlasMode: 'child_body',
      ),
    );
    return {
      'clinicId': 'c-$count',
      'clinicCode': clinicCode,
      'clinicName': clinicName,
      'emailMasked': 'do***@veayos.test',
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('CsvPresetValidator (Parity Item 8)', () {
    test('blocks duplicate codes and duplicate names', () {
      final dupCode = CsvPresetValidator.validateCsv(
        'DX-01,Acne\nDX-01,Eczema',
        'Diagnosis',
      );
      expect(dupCode.isValid, isFalse);
      expect(dupCode.errors.any((e) => e.contains('Duplicate code')), isTrue);

      final dupName = CsvPresetValidator.validateCsv(
        'DX-01,Acne\nDX-02,acne',
        'Diagnosis',
      );
      expect(dupName.isValid, isFalse);
      expect(dupName.errors.any((e) => e.contains('Duplicate name')), isTrue);
    });

    test(
      'parses valid Procedures CSV in integer paise and blocks negative fees',
      () {
        final ok = CsvPresetValidator.validateCsv(
          'code,name,fee\nTX-01,Peel,1500\nTX-02,Laser,2500',
          'Procedures',
        );
        expect(ok.isValid, isTrue);
        expect(ok.items.length, 2);
        expect(ok.items[0].defaultFeePaise, 150000);

        final bad = CsvPresetValidator.validateCsv(
          'TX-01,Peel,-100',
          'Procedures',
        );
        expect(bad.isValid, isFalse);
      },
    );
  });

  group('Admin RBAC & 2-Doctor Session Onboarding', () {
    test('Admin sees only Admin routes and non-Admins never see /admin/*', () {
      final adminRoutes = destinationsForRole(
        StaffRole.admin,
      ).map((d) => d.route).toList();
      expect(adminRoutes, [
        '/admin/onboard',
        '/admin/presets',
        '/admin/access',
      ]);

      for (final r in [
        StaffRole.doctor,
        StaffRole.reception,
        StaffRole.assistant,
        StaffRole.billing,
      ]) {
        expect(
          destinationsForRole(r).any((d) => d.route.startsWith('/admin/')),
          isFalse,
        );
      }
    });

    testWidgets('onboards two doctors in one session without logging out', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final fakeRepo = _FakeAdminRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [adminRepositoryProvider.overrideWithValue(fakeRepo)],
          child: const MaterialApp(home: Scaffold(body: AdminOnboardPage())),
        ),
      );
      await tester.pumpAndSettle();

      // Doctor 1
      await tester.enterText(
        find.widgetWithText(TextField, 'Doctor display name'),
        'Dr. One',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Clinic name'),
        'Clinic One',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Doctor login email'),
        'doc1@veayos.test',
      );
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(fakeRepo.count, 1);
      expect(find.textContaining('Onboarded D-0001'), findsOneWidget);
      // Form cleared & next D-code suggested automatically.
      expect(find.text('D-0002'), findsWidgets);

      // Doctor 2 immediately in the same session
      await tester.enterText(
        find.widgetWithText(TextField, 'Doctor display name'),
        'Dr. Two',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Clinic name'),
        'Clinic Two',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Doctor login email'),
        'doc2@veayos.test',
      );
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(fakeRepo.count, 2);
      expect(find.textContaining('Onboarded D-0002'), findsOneWidget);
      expect(find.text('D-0003'), findsWidgets);
    });
  });
}
