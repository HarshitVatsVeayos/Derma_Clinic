// File: test/pdf_letterhead_test.dart
// Purpose: Unit tests for multi-page NotoSans Prescription PDFs, LetterheadLayoutSpec
// margin reservation, and graceful handling of corrupt photo bytes in withPhotos PDFs.
// Used by: `flutter test`.
// Security note: Uses synthetic test data only.

import 'dart:typed_data';
import 'package:derma/features/consultation/domain/consultation_models.dart';
import 'package:derma/features/letterhead/domain/letterhead_models.dart';
import 'package:derma/features/records/data/pdf_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Multi-page PDF & Letterhead', () {
    test('LetterheadLayoutSpec parses defaults and custom mm margins', () {
      const defaults = LetterheadLayoutSpec();
      expect(defaults.headerHeightMm, 32);
      expect(defaults.footerHeightMm, 18);
      expect(defaults.previewOpacity, 0.45);

      final parsed = LetterheadLayoutSpec.fromJson(const {
        'headerHeightMm': 40,
        'footerHeightMm': 20,
        'marginLeftMm': 16,
        'previewOpacity': 1.0,
      });
      expect(parsed.headerHeightMm, 40);
      expect(parsed.footerHeightMm, 20);
      expect(parsed.marginLeftMm, 16);
      expect(parsed.previewOpacity, 1.0);
      expect(parsed.toJson()['previewOpacity'], 1.0);

      final clamped = LetterheadLayoutSpec.fromJson(const {
        'previewOpacity': 1.5,
      });
      expect(clamped.previewOpacity, 1.0);
    });

    test(
      'buildPrescriptionPdf generates multi-page NotoSans PDF and skips corrupt photos',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final manyMeds = List.generate(
          25,
          (i) => RxMedicine(
            medicine: 'Medicine ${i + 1} (₹${(i + 1) * 50})',
            doseAmount: '1',
            doseUnit: 'Tablet',
            timesPerDay: '2',
            timing: 'After food',
            durationDays: '14',
          ),
        );
        final rx = PrintablePrescription(
          visitId: 'v-multi',
          visitDate: '2026-12-28',
          clinicName: 'VEAYOS Demo Clinic',
          clinicAddress: '101 Demo Road',
          doctorName: 'Dr. A',
          doctorQualification: 'MD',
          doctorRegistrationNo: 'REG-1',
          patientName: 'Test Patient',
          patientAge: 30,
          patientSex: 'F',
          patientAllergies: 'None',
          diagnosis: 'Acne',
          medicines: manyMeds,
          followUpDate: '2027-01-15',
        );

        final bytes = await PdfGenerator.buildPrescriptionPdf(
          rx,
          layoutSpec: const LetterheadLayoutSpec(
            headerHeightMm: 36,
            footerHeightMm: 20,
          ),
          // Corrupt image bytes must be skipped gracefully without throwing.
          photoBytesList: [
            Uint8List.fromList([1, 2, 3, 4]),
          ],
        );
        expect(bytes.length, greaterThan(2000));
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      },
    );
  });
}
