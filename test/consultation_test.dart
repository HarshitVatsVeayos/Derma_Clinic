// File: test/consultation_test.dart
// Purpose: Unit and widget tests for single-page consultation rules:
// structured medicine formatting, explicit no-medicine/no-follow-up ticks,
// diagnosis requirement, and SingleLineFieldRow responsive layout.
// Used by: `flutter test`.
// Security note: Uses synthetic test values only.

import 'package:derma/core/widgets/single_line_field_row.dart';
import 'package:derma/features/consultation/domain/consultation_models.dart';
import 'package:derma/features/consultation/presentation/consultation_draft_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Structured Medicines & Finalise Validation', () {
    test('RxMedicine plainLanguagePreview formats structured fields', () {
      const med = RxMedicine(
        medicine: 'Adapalene 0.1% gel',
        doseAmount: '1',
        doseUnit: 'Application',
        timesPerDay: '1',
        timing: 'Night',
        durationDays: '56',
      );
      expect(
        med.plainLanguagePreview,
        '1 Application • 1x/day • Night • 56 days',
      );
    });

    test(
      'Ticks and validateForFinalise require diagnosis and explicit choices',
      () {
        const empty = ConsultationDraft();
        expect(empty.hasDiagnosisTick, isFalse);
        expect(empty.hasMedicinesTick, isFalse);
        expect(empty.hasFollowUpTick, isFalse);
        expect(empty.validateForFinalise(), isNotNull);

        final withExplicitNone = empty.copyWith(
          diagnosis: 'Acne',
          noMedicines: true,
          noFollowUp: true,
        );
        expect(withExplicitNone.hasDiagnosisTick, isTrue);
        expect(withExplicitNone.hasMedicinesTick, isTrue);
        expect(withExplicitNone.hasFollowUpTick, isTrue);
        expect(withExplicitNone.validateForFinalise(), isNull);
      },
    );
  });

  group('SingleLineFieldRow', () {
    testWidgets(
      'uses Row on 1280px desktop and horizontal Scrollbar on 360px phone',
      (tester) async {
        Widget buildAt(double width) {
          return MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: width,
                child: const SingleLineFieldRow(
                  items: [
                    LineFieldItem(minWidth: 180, child: Text('Field A')),
                    LineFieldItem(minWidth: 180, child: Text('Field B')),
                    LineFieldItem(minWidth: 180, child: Text('Field C')),
                  ],
                ),
              ),
            ),
          );
        }

        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(buildAt(1280));
        expect(find.byType(Scrollbar), findsNothing);
        expect(find.text('Field A'), findsOneWidget);

        tester.view.physicalSize = const Size(360, 800);
        await tester.pumpWidget(buildAt(360));
        expect(find.byType(Scrollbar), findsOneWidget);
        expect(find.byType(SingleChildScrollView), findsOneWidget);
      },
    );
  });
}
