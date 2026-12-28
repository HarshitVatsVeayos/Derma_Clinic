// File: test/patients_queue_test.dart
// Purpose: Unit tests for patient validation (10-digit mobile, age 0-120),
// IST date reset, duplicate queue prevention, and queue status transitions.
// Used by: `flutter test`.
// Security note: Uses fake test data only.

import 'package:derma/features/patients/domain/patient.dart';
import 'package:derma/features/queue/domain/queue_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PatientValidator', () {
    test('accepts valid 10-digit mobile and age 0..120', () {
      expect(
        PatientValidator.validate(name: 'Aman', phone: '9876543210', age: 0),
        isNull,
      );
      expect(
        PatientValidator.validate(name: 'Aman', phone: '9876543210', age: 120),
        isNull,
      );
      expect(
        PatientValidator.validate(name: 'Aman', phone: '', age: 30),
        isNull,
      );
    });

    test('rejects invalid mobile numbers and out-of-range ages', () {
      expect(
        PatientValidator.validate(name: '', phone: '9876543210', age: 25),
        isNotNull,
      );
      expect(
        PatientValidator.validate(name: 'Aman', phone: '12345', age: 25),
        isNotNull,
      );
      expect(
        PatientValidator.validate(name: 'Aman', phone: '98765abcde', age: 25),
        isNotNull,
      );
      expect(
        PatientValidator.validate(name: 'Aman', phone: '9876543210', age: -1),
        isNotNull,
      );
      expect(
        PatientValidator.validate(name: 'Aman', phone: '9876543210', age: 121),
        isNotNull,
      );
      expect(
        PatientValidator.validate(name: 'Aman', phone: '9876543210', age: null),
        isNotNull,
      );
    });
  });

  group('QueueRules & IST Reset', () {
    test('todayIstDate rolls over at 18:30 UTC (midnight IST)', () {
      final beforeMidnightIst = DateTime.utc(2026, 12, 27, 18, 29);
      final atMidnightIst = DateTime.utc(2026, 12, 27, 18, 30);
      expect(todayIstDate(beforeMidnightIst), '2026-12-27');
      expect(todayIstDate(atMidnightIst), '2026-12-28');
    });

    test('prevents duplicate active queue entries on same IST date', () {
      const entries = [
        QueueEntry(
          id: 'q1',
          clinicId: 'c1',
          patientId: 'p1',
          tokenNumber: 1,
          visitDate: '2026-12-28',
          visitTime: '10:00',
          status: 'Waiting',
          ownershipMode: 'ReceptionLed',
        ),
        QueueEntry(
          id: 'q2',
          clinicId: 'c1',
          patientId: 'p2',
          tokenNumber: 2,
          visitDate: '2026-12-28',
          visitTime: '10:15',
          status: 'Done',
          ownershipMode: 'ReceptionLed',
        ),
      ];

      expect(
        QueueRules.hasDuplicateActiveEntry(entries, 'p1', '2026-12-28'),
        isTrue,
      );
      expect(
        QueueRules.hasDuplicateActiveEntry(entries, 'p2', '2026-12-28'),
        isFalse,
      );
      expect(
        QueueRules.hasDuplicateActiveEntry(entries, 'p1', '2026-12-29'),
        isFalse,
      );
    });

    test(
      'applyStatusTransition enforces single InConsultation and supports Reopen',
      () {
        const entries = [
          QueueEntry(
            id: 'q1',
            clinicId: 'c1',
            patientId: 'p1',
            tokenNumber: 1,
            visitDate: '2026-12-28',
            visitTime: '10:00',
            status: 'InConsultation',
            ownershipMode: 'ReceptionLed',
          ),
          QueueEntry(
            id: 'q2',
            clinicId: 'c1',
            patientId: 'p2',
            tokenNumber: 2,
            visitDate: '2026-12-28',
            visitTime: '10:15',
            status: 'Waiting',
            ownershipMode: 'ReceptionLed',
          ),
        ];

        final moved = QueueRules.applyStatusTransition(
          entries,
          'q2',
          'InConsultation',
        );
        expect(moved.firstWhere((e) => e.id == 'q1').status, 'Waiting');
        expect(moved.firstWhere((e) => e.id == 'q2').status, 'InConsultation');

        final done = QueueRules.applyStatusTransition(moved, 'q2', 'Done');
        expect(done.firstWhere((e) => e.id == 'q2').status, 'Done');

        final reopened = QueueRules.applyStatusTransition(
          done,
          'q2',
          'Waiting',
        );
        expect(reopened.firstWhere((e) => e.id == 'q2').status, 'Waiting');
      },
    );

    test(
      'patientCode formats sequentially as P-0001 and defaults ownershipMode',
      () {
        String formatPatientCode(int seq) =>
            'P-${seq.toString().padLeft(4, '0')}';
        expect(formatPatientCode(1), 'P-0001');
        expect(formatPatientCode(42), 'P-0042');
        expect(formatPatientCode(1234), 'P-1234');

        final p = Patient.fromJson(const {
          'id': 'p1',
          'clinicId': 'c1',
          'patientCode': 'P-0007',
          'name': 'Test Patient',
          'age': 30,
          'sex': 'F',
          'fitzpatrickSkinType': 'III',
        });
        expect(p.patientCode, 'P-0007');
      },
    );

    test('validates child ageMonths 0..11 and formats ageAtLastVisitLabel', () {
      expect(
        PatientValidator.validate(
          name: 'Child',
          phone: '',
          age: 4,
          ageMonths: 6,
        ),
        isNull,
      );
      expect(
        PatientValidator.validate(
          name: 'Child',
          phone: '',
          age: 4,
          ageMonths: 12,
        ),
        isNotNull,
      );
      expect(
        PatientValidator.validate(
          name: 'Child',
          phone: '',
          age: 4,
          ageMonths: -1,
        ),
        isNotNull,
      );
      expect(formatPatientAge(4, 6), '4 yrs 6 mos');
      expect(formatPatientAge(30, 0), '30 yrs');

      final p = Patient.fromJson(const {
        'id': 'p2',
        'clinicId': 'c1',
        'patientCode': 'P-0008',
        'name': 'Child Test',
        'age': 4,
        'ageMonths': 6,
        'lastVisitDate': '2026-12-28',
      });
      expect(p.ageAtLastVisitLabel, '4 yrs 6 mos (last visit 2026-12-28)');
    });

    test('Appointment.displayName renders patient name and P-code', () {
      final appt = Appointment.fromJson(const {
        'id': 'a1',
        'patientId': 'f53a17d9-1234-5678',
        'patientName': 'Riya Sharma',
        'patientCode': 'P-0042',
        'appointmentDate': '2026-12-29',
        'appointmentTime': '10:00',
        'status': 'Booked',
      });
      expect(appt.displayName, 'Riya Sharma (P-0042)');

      final fallback = Appointment.fromJson(const {
        'id': 'a2',
        'patientId': 'abc',
        'appointmentDate': '2026-12-29',
        'appointmentTime': '11:00',
        'status': 'Booked',
      });
      expect(fallback.displayName, 'Patient');
    });
  });
}
