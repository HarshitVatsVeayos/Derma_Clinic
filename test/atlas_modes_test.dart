// File: test/atlas_modes_test.dart
// Purpose: Tests all 7 dermatology atlas modes (front, back, face, scalp,
// palms_soles, nails, child_body), LesionPinController persistence across mode/zoom/
// screen-size changes, clinic adult/child default selection, and zone mapping.
// Used by: `flutter test`.
// Security note: Uses synthetic LesionPin data only.

import 'package:derma/features/consultation/domain/consultation_models.dart';
import 'package:derma/features/consultation/domain/lesion_pin_controller.dart';
import 'package:derma/features/consultation/presentation/body_map_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LesionPinController & 7 Atlas Modes', () {
    test(
      'preserves pin id, lesionCode, and position across mode and zoom changes',
      () {
        const pin = LesionPin(
          id: 'pin-1',
          visitId: 'v1',
          lesionCode: 'L-001',
          zoneCode: 'LA',
          side: 'front',
          x: 0.72,
          y: 0.34,
          lesionType: 'Plaque',
          severity: 'Moderate',
          symptom: 'Itching',
          extentPercent: 20,
        );
        final ctrl = LesionPinController(initialPins: const [pin]);

        for (final mode in AtlasMode.values) {
          ctrl.setMode(mode);
          ctrl.setZoom(2.5);
          expect(ctrl.pins.length, 1);
          expect(ctrl.pins.first.id, 'pin-1');
          expect(ctrl.pins.first.lesionCode, 'L-001');
          expect(ctrl.pins.first.x, 0.72);
          expect(ctrl.pins.first.y, 0.34);
        }

        ctrl.setMode(AtlasMode.front);
        ctrl.setZoom(1.0);
        expect(ctrl.pins.first.id, 'pin-1');
        expect(ctrl.pins.first.x, 0.72);
        expect(ctrl.pins.first.y, 0.34);
      },
    );

    test('applies clinic adult and child default atlas modes by age', () {
      final ctrl = LesionPinController(
        adultDefaultMode: AtlasMode.face,
        childDefaultMode: AtlasMode.childBody,
      );
      ctrl.applyDefaultForAge(6);
      expect(ctrl.activeMode, AtlasMode.childBody);

      ctrl.applyDefaultForAge(28);
      expect(ctrl.activeMode, AtlasMode.face);
    });

    test(
      'maps zones for scalp, palms_soles, nails, child_body, and child_back',
      () {
        expect(PinCoordinates.zoneForPoint('scalp', 0.5, 0.5), 'SC-VX');
        expect(PinCoordinates.zoneForPoint('palms_soles', 0.25, 0.25), 'PL-R');
        expect(PinCoordinates.zoneForPoint('palms_soles', 0.75, 0.75), 'SL-L');
        expect(PinCoordinates.zoneForPoint('nails', 0.1, 0.25), 'FN-1');
        expect(PinCoordinates.zoneForPoint('nails', 0.9, 0.75), 'TN-5');
        expect(PinCoordinates.zoneForPoint('child_body', 0.5, 0.1), 'H2');
        expect(PinCoordinates.zoneForPoint('child_back', 0.5, 0.1), 'H3');
        expect(PinCoordinates.zoneForPoint('child_back', 0.5, 0.3), 'B1');
      },
    );

    testWidgets(
      'renders all 8 AtlasMode drawings and preserves pin across screen sizes',
      (tester) async {
        final ctrl = LesionPinController(
          initialPins: const [
            LesionPin(
              id: 'pin-1',
              visitId: 'v1',
              lesionCode: 'L-001',
              zoneCode: 'LA',
              side: 'front',
              x: 0.7,
              y: 0.35,
              lesionType: 'Papule',
              severity: 'Mild',
              symptom: 'Itching',
              extentPercent: 10,
            ),
          ],
        );

        for (final width in [360.0, 1000.0]) {
          for (final mode in AtlasMode.values) {
            ctrl.setMode(mode);
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: SizedBox(
                    width: width,
                    child: SingleChildScrollView(
                      child: BodyMapWidget(
                        side: mode.key,
                        skinType: 'III',
                        pins: ctrl.pins,
                        selectedPinIndex: ctrl.selectedPinIndex,
                        draftX: ctrl.draftX,
                        draftY: ctrl.draftY,
                        controller: ctrl,
                        onTapSkin: (_, __, ___) {},
                        onSelectPin: (_) {},
                      ),
                    ),
                  ),
                ),
              ),
            );
            expect(find.byType(BodyMapWidget), findsOneWidget);
            expect(ctrl.pins.first.id, 'pin-1');
            expect(ctrl.pins.first.x, 0.7);
            expect(ctrl.pins.first.y, 0.35);
          }
        }
      },
    );
  });
}
