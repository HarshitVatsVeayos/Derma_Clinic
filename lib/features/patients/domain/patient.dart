// File: lib/features/patients/domain/patient.dart
// Purpose: Domain model for clinic patients (including limited Billing projection).
// Used by: patient_repository.dart and patients_page.dart.
// Security note: Never log patient names or phone numbers.

/// Represents a patient record in a clinic.
class Patient {
  const Patient({
    required this.id,
    required this.clinicId,
    required this.patientCode,
    required this.name,
    required this.phone,
    this.age,
    this.sex,
    this.fitzpatrickSkinType,
    this.allergies,
  });

  final String id;
  final String clinicId;
  final String patientCode;
  final String name;
  final String phone;
  final int? age;
  final String? sex;
  final String? fitzpatrickSkinType;
  final String? allergies;

  /// Creates a [Patient] from a JSON map returned by AppSync.
  factory Patient.fromJson(Map<String, dynamic> json) {
    return Patient(
      id: (json['id'] ?? '').toString(),
      clinicId: (json['clinicId'] ?? '').toString(),
      patientCode: (json['patientCode'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      age: (json['age'] as num?)?.toInt(),
      sex: json['sex']?.toString(),
      fitzpatrickSkinType: json['fitzpatrickSkinType']?.toString(),
      allergies: json['allergies']?.toString(),
    );
  }
}
