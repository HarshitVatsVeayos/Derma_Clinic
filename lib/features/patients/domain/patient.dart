// File: lib/features/patients/domain/patient.dart
// Purpose: Domain model for clinic patients, skin/medical history, pagination
// wrapper, and pure validation helpers (10-digit mobile, age 0-120).
// Used by: patient_repository.dart, patients_page.dart, patient_edit_sheet.dart, and unit tests.
// Security note: Never log patient names or phone numbers.

/// Generic paginated response returned by list endpoints.
class PagedResult<T> {
  const PagedResult({required this.items, this.nextToken});
  final List<T> items;
  final String? nextToken;
}

/// Pure validation helpers for patient registration and editing.
class PatientValidator {
  PatientValidator._();

  /// Validates an optional 10-digit mobile number and age 0..120.
  /// Returns an error string if invalid, or null if valid.
  static String? validate({
    required String name,
    required String phone,
    required int? age,
  }) {
    if (name.trim().isEmpty) return 'Enter the patient name.';
    if (phone.trim().isNotEmpty &&
        !RegExp(r'^\d{10}$').hasMatch(phone.trim())) {
      return 'Mobile number must be 10 digits.';
    }
    if (age == null || age < 0 || age > 120) {
      return 'Enter an age from 0 to 120.';
    }
    return null;
  }
}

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
    this.medicalHistory,
    this.currentMedicines,
    this.keloidHistory,
    this.scars,
    this.recentTanning,
    this.photosensitisingMeds,
    this.abhaId,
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
  final String? medicalHistory;
  final String? currentMedicines;
  final String? keloidHistory;
  final String? scars;
  final String? recentTanning;
  final String? photosensitisingMeds;
  final String? abhaId;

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
      medicalHistory: json['medicalHistory']?.toString(),
      currentMedicines: json['currentMedicines']?.toString(),
      keloidHistory: json['keloidHistory']?.toString(),
      scars: json['scars']?.toString(),
      recentTanning: json['recentTanning']?.toString(),
      photosensitisingMeds: json['photosensitisingMeds']?.toString(),
      abhaId: json['abhaId']?.toString(),
    );
  }
}
