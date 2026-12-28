// File: lib/features/consultation/domain/consultation_models.dart
// Purpose: Domain models for Visit, LesionPin (persistent lesionCode across visits,
// normalized 0..1 coordinates), Prescription items, PrintablePrescription, and
// pure PinCoordinates conversion helpers.
// Used by: consultation_repository.dart, body_map_widget.dart, consultation_page.dart, and tests.
// Security note: Never log patient names or diagnoses.

import 'dart:math' as math;

/// Pure coordinate conversion and hit-testing helpers for the skin atlas.
class PinCoordinates {
  PinCoordinates._();

  /// Converts a local tap position ([px], [py]) inside a canvas of size ([width], [height])
  /// into normalized coordinates clamped to [0.0, 1.0].
  static ({double x, double y}) pixelToNormalized(
    double px,
    double py,
    double width,
    double height,
  ) {
    if (width <= 0 || height <= 0) return (x: 0.5, y: 0.5);
    return (x: (px / width).clamp(0.0, 1.0), y: (py / height).clamp(0.0, 1.0));
  }

  /// Converts normalized coordinates ([x], [y]) in [0.0, 1.0] back to pixel offsets
  /// on a canvas of size ([width], [height]).
  static ({double px, double py}) normalizedToPixel(
    double x,
    double y,
    double width,
    double height,
  ) {
    return (px: x.clamp(0.0, 1.0) * width, py: y.clamp(0.0, 1.0) * height);
  }

  /// Finds the index of an existing pin on [side] within [hitRadiusPx] of ([tapX], [tapY]),
  /// or returns -1 if no pin was tapped.
  static int hitTestPin({
    required List<LesionPin> pins,
    required String side,
    required double tapX,
    required double tapY,
    required double width,
    required double height,
    double hitRadiusPx = 16.0,
  }) {
    for (int i = 0; i < pins.length; i++) {
      if (pins[i].side != side) continue;
      final pos = normalizedToPixel(pins[i].x, pins[i].y, width, height);
      final dx = pos.px - tapX;
      final dy = pos.py - tapY;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist <= hitRadiusPx) return i;
    }
    return -1;
  }

  /// Maps normalized (x, y) on [side] (any of the 7 AtlasMode keys) to an anatomical zone code.
  static String zoneForPoint(String side, double x, double y) {
    if (side == 'face') {
      if (y < 0.32) return 'FH';
      if (y > 0.72) return 'CH';
      if (x < 0.38) return 'RK';
      if (x > 0.62) return 'LK';
      return y > 0.58 ? 'LI' : 'NS';
    }
    if (side == 'scalp') {
      if (y < 0.30) return 'SC-FR'; // Frontal
      if (y > 0.70) return 'SC-OC'; // Occipital
      if (x < 0.34) return 'SC-RT'; // Right temporal
      if (x > 0.66) return 'SC-LT'; // Left temporal
      return 'SC-VX'; // Vertex
    }
    if (side == 'palms_soles') {
      final isLeft = x < 0.5;
      if (y < 0.5) return isLeft ? 'PL-R' : 'PL-L';
      return isLeft ? 'SL-R' : 'SL-L';
    }
    if (side == 'nails') {
      final digit = (x * 5).floor().clamp(0, 4) + 1;
      return y < 0.5 ? 'FN-$digit' : 'TN-$digit';
    }
    if (y < 0.16) return side == 'front' || side == 'child_body' ? 'H2' : 'H3';
    if (y < 0.22) return side == 'front' || side == 'child_body' ? 'N1' : 'N2';
    if (y < 0.52) {
      if (x < 0.32) {
        return side == 'front' || side == 'child_body' ? 'RA' : 'LB';
      }
      if (x > 0.68) {
        return side == 'front' || side == 'child_body' ? 'LA' : 'RB';
      }
      return side == 'front' || side == 'child_body'
          ? (y < 0.36 ? 'C1' : 'A1')
          : (y < 0.36 ? 'B1' : 'B2');
    }
    return x < 0.5
        ? (side == 'front' || side == 'child_body' ? 'RL' : 'LC')
        : (side == 'front' || side == 'child_body' ? 'LL' : 'RC');
  }
}

/// Represents a dermatology consultation visit (supports v1 and v2+ amendments).
class Visit {
  const Visit({
    required this.id,
    required this.clinicId,
    required this.patientId,
    required this.visitDate,
    required this.status,
    required this.chiefComplaint,
    required this.complaintDuration,
    required this.diagnosis,
    required this.clinicalNotes,
    required this.followUpDate,
    required this.bsaPercent,
    this.version = 1,
    this.rootVisitId,
    this.parentVisitId,
    this.openAmendmentVisitId,
    this.versionCount = 1,
    this.noMedicines = false,
    this.noFollowUp = false,
    this.followUpReason = '',
    this.doctorDisplayNameSnapshot = '',
    this.clinicNameSnapshot = '',
    this.qualificationsSnapshot = '',
    this.registrationNumberSnapshot = '',
    this.clinicAddressSnapshot = '',
    this.clinicContactPhoneSnapshot = '',
  });

  final String id;
  final String clinicId;
  final String patientId;
  final String visitDate;
  final String status;
  final String chiefComplaint;
  final String complaintDuration;
  final String diagnosis;
  final String clinicalNotes;
  final String followUpDate;
  final double bsaPercent;
  final int version;
  final String? rootVisitId;
  final String? parentVisitId;
  final String? openAmendmentVisitId;
  final int versionCount;
  final bool noMedicines;
  final bool noFollowUp;
  final String followUpReason;
  final String doctorDisplayNameSnapshot;
  final String clinicNameSnapshot;
  final String qualificationsSnapshot;
  final String registrationNumberSnapshot;
  final String clinicAddressSnapshot;
  final String clinicContactPhoneSnapshot;

  bool get isFinalised => status == 'Finalised';

  factory Visit.fromJson(Map<String, dynamic> json) {
    return Visit(
      id: (json['id'] ?? '').toString(),
      clinicId: (json['clinicId'] ?? '').toString(),
      patientId: (json['patientId'] ?? '').toString(),
      visitDate: (json['visitDate'] ?? '').toString(),
      status: (json['status'] ?? 'Draft').toString(),
      chiefComplaint: (json['chiefComplaint'] ?? '').toString(),
      complaintDuration: (json['complaintDuration'] ?? '').toString(),
      diagnosis: (json['diagnosis'] ?? '').toString(),
      clinicalNotes: (json['clinicalNotes'] ?? '').toString(),
      followUpDate: (json['followUpDate'] ?? '').toString(),
      bsaPercent: (json['bsaPercent'] as num?)?.toDouble() ?? 0.0,
      version: (json['version'] as num?)?.toInt() ?? 1,
      rootVisitId: json['rootVisitId']?.toString(),
      parentVisitId: json['parentVisitId']?.toString(),
      openAmendmentVisitId: json['openAmendmentVisitId']?.toString(),
      versionCount: (json['versionCount'] as num?)?.toInt() ?? 1,
      noMedicines: json['noMedicines'] == true,
      noFollowUp: json['noFollowUp'] == true,
      followUpReason: (json['followUpReason'] ?? '').toString(),
      doctorDisplayNameSnapshot: (json['doctorDisplayNameSnapshot'] ?? '')
          .toString(),
      clinicNameSnapshot: (json['clinicNameSnapshot'] ?? '').toString(),
      qualificationsSnapshot: (json['qualificationsSnapshot'] ?? '').toString(),
      registrationNumberSnapshot: (json['registrationNumberSnapshot'] ?? '')
          .toString(),
      clinicAddressSnapshot: (json['clinicAddressSnapshot'] ?? '').toString(),
      clinicContactPhoneSnapshot: (json['clinicContactPhoneSnapshot'] ?? '')
          .toString(),
    );
  }
}

/// Represents a skin lesion pin with persistent [lesionCode] and normalized 0..1 coordinates.
class LesionPin {
  const LesionPin({
    required this.id,
    required this.visitId,
    required this.lesionCode,
    required this.zoneCode,
    required this.side,
    required this.x,
    required this.y,
    required this.lesionType,
    required this.severity,
    required this.symptom,
    required this.extentPercent,
  });

  final String id;
  final String visitId;
  final String lesionCode;
  final String zoneCode;
  final String side; // 'front', 'back', or 'face'
  final double x; // 0.0 to 1.0
  final double y; // 0.0 to 1.0
  final String lesionType;
  final String severity;
  final String symptom;
  final double extentPercent;

  factory LesionPin.fromJson(Map<String, dynamic> json) {
    return LesionPin(
      id: (json['id'] ?? '').toString(),
      visitId: (json['visitId'] ?? '').toString(),
      lesionCode: (json['lesionCode'] ?? '').toString(),
      zoneCode: (json['zoneCode'] ?? '').toString(),
      side: (json['side'] ?? 'front').toString(),
      x: (json['x'] as num?)?.toDouble() ?? 0.5,
      y: (json['y'] as num?)?.toDouble() ?? 0.5,
      lesionType: (json['lesionType'] ?? 'Papule').toString(),
      severity: (json['severity'] ?? 'Mild').toString(),
      symptom: (json['symptom'] ?? 'Itching').toString(),
      extentPercent: (json['extentPercent'] as num?)?.toDouble() ?? 20.0,
    );
  }
}

/// A single medicine entry in a prescription (supports structured & legacy fields).
class RxMedicine {
  const RxMedicine({
    required this.medicine,
    this.doseAndDuration = '',
    this.doseAmount = '',
    this.doseUnit = '',
    this.timesPerDay = '',
    this.timing = '',
    this.durationDays = '',
    this.additionalDirections = '',
  });

  final String medicine;
  final String doseAndDuration;
  final String doseAmount;
  final String doseUnit;
  final String timesPerDay;
  final String timing;
  final String durationDays;
  final String additionalDirections;

  /// Plain-language instruction preview computed from structured fields.
  String get plainLanguagePreview {
    if (doseAndDuration.trim().isNotEmpty) return doseAndDuration.trim();
    final parts = <String>[
      if (doseAmount.trim().isNotEmpty || doseUnit.trim().isNotEmpty)
        '${doseAmount.trim()} ${doseUnit.trim()}'.trim(),
      if (timesPerDay.trim().isNotEmpty) '${timesPerDay.trim()}x/day',
      if (timing.trim().isNotEmpty) timing.trim(),
      if (durationDays.trim().isNotEmpty) '${durationDays.trim()} days',
      if (additionalDirections.trim().isNotEmpty) additionalDirections.trim(),
    ];
    return parts.join(' • ');
  }

  RxMedicine copyWith({
    String? medicine,
    String? doseAndDuration,
    String? doseAmount,
    String? doseUnit,
    String? timesPerDay,
    String? timing,
    String? durationDays,
    String? additionalDirections,
  }) {
    return RxMedicine(
      medicine: medicine ?? this.medicine,
      doseAndDuration: doseAndDuration ?? this.doseAndDuration,
      doseAmount: doseAmount ?? this.doseAmount,
      doseUnit: doseUnit ?? this.doseUnit,
      timesPerDay: timesPerDay ?? this.timesPerDay,
      timing: timing ?? this.timing,
      durationDays: durationDays ?? this.durationDays,
      additionalDirections: additionalDirections ?? this.additionalDirections,
    );
  }

  Map<String, dynamic> toJson() => {
    'medicine': medicine,
    'doseAndDuration': plainLanguagePreview,
    'doseAmount': doseAmount,
    'doseUnit': doseUnit,
    'timesPerDay': timesPerDay,
    'timing': timing,
    'durationDays': durationDays,
    'additionalDirections': additionalDirections,
  };

  factory RxMedicine.fromJson(Map<String, dynamic> json) {
    return RxMedicine(
      medicine: (json['medicine'] ?? json['m'] ?? '').toString(),
      doseAndDuration: (json['doseAndDuration'] ?? json['h'] ?? '').toString(),
      doseAmount: (json['doseAmount'] ?? '').toString(),
      doseUnit: (json['doseUnit'] ?? '').toString(),
      timesPerDay: (json['timesPerDay'] ?? '').toString(),
      timing: (json['timing'] ?? '').toString(),
      durationDays: (json['durationDays'] ?? '').toString(),
      additionalDirections: (json['additionalDirections'] ?? '').toString(),
    );
  }
}

/// Printable prescription DTO returned by `getPrintablePrescription` for Finalised visits.
class PrintablePrescription {
  const PrintablePrescription({
    required this.visitId,
    required this.visitDate,
    required this.clinicName,
    required this.clinicAddress,
    required this.doctorName,
    required this.doctorQualification,
    required this.doctorRegistrationNo,
    required this.patientName,
    required this.patientAge,
    required this.patientSex,
    required this.patientAllergies,
    required this.diagnosis,
    required this.medicines,
    required this.followUpDate,
  });

  final String visitId;
  final String visitDate;
  final String clinicName;
  final String clinicAddress;
  final String doctorName;
  final String doctorQualification;
  final String doctorRegistrationNo;
  final String patientName;
  final int patientAge;
  final String patientSex;
  final String patientAllergies;
  final String diagnosis;
  final List<RxMedicine> medicines;
  final String followUpDate;

  factory PrintablePrescription.fromJson(Map<String, dynamic> json) {
    final rawMeds = (json['medicines'] as List?) ?? const [];
    return PrintablePrescription(
      visitId: (json['visitId'] ?? '').toString(),
      visitDate: (json['visitDate'] ?? '').toString(),
      clinicName: (json['clinicName'] ?? '').toString(),
      clinicAddress: (json['clinicAddress'] ?? '').toString(),
      doctorName: (json['doctorName'] ?? '').toString(),
      doctorQualification: (json['doctorQualification'] ?? '').toString(),
      doctorRegistrationNo: (json['doctorRegistrationNo'] ?? '').toString(),
      patientName: (json['patientName'] ?? '').toString(),
      patientAge: (json['patientAge'] as num?)?.toInt() ?? 0,
      patientSex: (json['patientSex'] ?? '').toString(),
      patientAllergies: (json['patientAllergies'] ?? 'None').toString(),
      diagnosis: (json['diagnosis'] ?? '').toString(),
      medicines: rawMeds
          .whereType<Map<String, dynamic>>()
          .map(RxMedicine.fromJson)
          .toList(),
      followUpDate: (json['followUpDate'] ?? '').toString(),
    );
  }
}
