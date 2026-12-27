// File: test/pin_coordinates_test.dart
// Purpose: Unit tests for pin coordinate conversion across screen sizes,
// pin hit-testing, zone mapping, and photo EXIF stripping / resizing.
// Used by: `flutter test`.
// Security note: Uses synthetic in-memory test data only.

import 'dart:typed_data';
import 'package:derma/features/consultation/domain/consultation_models.dart';
import 'package:derma/features/photos/data/photo_processor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  group('PinCoordinates', () {
    test(
      'converts pixel <-> normalized 0..1 consistently across screen sizes',
      () {
        // Tap center-right on a 200x400 canvas -> (0.75, 0.25)
        final norm = PinCoordinates.pixelToNormalized(150, 100, 200, 400);
        expect(norm.x, closeTo(0.75, 0.0001));
        expect(norm.y, closeTo(0.25, 0.0001));

        // Project the same normalized pin onto a larger 400x800 canvas
        final large = PinCoordinates.normalizedToPixel(
          norm.x,
          norm.y,
          400,
          800,
        );
        expect(large.px, closeTo(300, 0.001));
        expect(large.py, closeTo(200, 0.001));
      },
    );

    test('clamps out-of-bounds coordinates to [0.0, 1.0]', () {
      final neg = PinCoordinates.pixelToNormalized(-20, -5, 200, 400);
      expect(neg.x, 0.0);
      expect(neg.y, 0.0);

      final over = PinCoordinates.pixelToNormalized(500, 900, 200, 400);
      expect(over.x, 1.0);
      expect(over.y, 1.0);
    });

    test('hitTestPin detects tapped pin and ignores empty skin', () {
      const pins = [
        LesionPin(
          id: 'p1',
          visitId: 'v1',
          lesionCode: 'L-001',
          zoneCode: 'H2',
          side: 'front',
          x: 0.5,
          y: 0.1,
          lesionType: 'Papule',
          severity: 'Moderate',
          symptom: 'Itching',
          extentPercent: 20,
        ),
      ];

      expect(
        PinCoordinates.hitTestPin(
          pins: pins,
          side: 'front',
          tapX: 102,
          tapY: 42,
          width: 200,
          height: 400,
        ),
        0,
      );
      expect(
        PinCoordinates.hitTestPin(
          pins: pins,
          side: 'front',
          tapX: 20,
          tapY: 300,
          width: 200,
          height: 400,
        ),
        -1,
      );
    });

    test('zoneForPoint maps front, back, and face zones', () {
      expect(PinCoordinates.zoneForPoint('front', 0.5, 0.1), 'H2');
      expect(PinCoordinates.zoneForPoint('back', 0.5, 0.3), 'B1');
      expect(PinCoordinates.zoneForPoint('face', 0.5, 0.2), 'FH');
    });
  });

  group('PhotoProcessor', () {
    test('resizes oversized image and removes EXIF metadata', () {
      final big = img.Image(width: 2000, height: 1000);
      big.exif.gpsIfd[2] = [19, 4, 33];
      final encodedWithExif = Uint8List.fromList(img.encodeJpg(big));

      final cleaned = PhotoProcessor.stripMetadataAndResize(
        encodedWithExif,
        maxWidth: 1280,
      );
      final decodedClean = img.decodeJpg(cleaned)!;
      expect(decodedClean.width, 1280);
      expect(decodedClean.height, 640);
      expect(decodedClean.exif.gpsIfd.isEmpty, isTrue);
    });
  });
}
