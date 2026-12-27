// File: lib/features/consultation/domain/consultation_models.dart
// Purpose: Domain models for Visit, LesionPin (normalized 0..1 coordinates),
// Prescription items, and PrintablePrescription DTO.
// Used by: consultation_repository.dart, body_map_widget.dart, consultation_page.dart, print_rx_page.dart.
// Security note: Never log patient names or diagnoses.

/// Represents a dermatology consultation visit.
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
    );
  }
}

/// Represents a skin lesion pin with normalized 0..1 coordinates on front/back/face.
class LesionPin {
  const LesionPin({
    required this.id,
    required this.visitId,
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

/// A single medicine entry in a prescription.
class RxMedicine {
  const RxMedicine({required this.medicine, required this.doseAndDuration});
  final String medicine;
  final String doseAndDuration;

  Map<String, dynamic> toJson() => {
    'medicine': medicine,
    'doseAndDuration': doseAndDuration,
  };

  factory RxMedicine.fromJson(Map<String, dynamic> json) {
    return RxMedicine(
      medicine: (json['medicine'] ?? json['m'] ?? '').toString(),
      doseAndDuration: (json['doseAndDuration'] ?? json['h'] ?? '').toString(),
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
