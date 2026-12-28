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

  /// Validates an optional 10-digit mobile number, age 0..120, and child ageMonths 0..11.
  /// Returns an error string if invalid, or null if valid.
  static String? validate({
    required String name,
    required String phone,
    required int? age,
    int ageMonths = 0,
  }) {
    if (name.trim().isEmpty) return 'Enter the patient name.';
    if (phone.trim().isNotEmpty &&
        !RegExp(r'^\d{10}$').hasMatch(phone.trim())) {
      return 'Mobile number must be 10 digits.';
    }
    if (age == null || age < 0 || age > 120) {
      return 'Enter an age from 0 to 120.';
    }
    if (ageMonths < 0 || ageMonths > 11) {
      return 'Child months must be from 0 to 11.';
    }
    return null;
  }
}

/// Formats adult/child age cleanly (e.g. "6 yrs 4 mos" or "32 yrs").
String formatPatientAge(int? age, [int ageMonths = 0]) {
  if (age == null) return '-';
  if (ageMonths > 0) return '$age yrs $ageMonths mos';
  return '$age yrs';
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
    this.ageMonths = 0,
    this.address = '',
    this.lastVisitDate,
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
  final int ageMonths;
  final String address;
  final String? lastVisitDate;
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

  /// Returns formatted age or "Age at last visit" label when [lastVisitDate] is present.
  String get ageAtLastVisitLabel {
    final base = formatPatientAge(age, ageMonths);
    if (lastVisitDate == null || lastVisitDate!.isEmpty) return base;
    return '$base (last visit $lastVisitDate)';
  }

  /// Creates a [Patient] from a JSON map returned by AppSync.
  factory Patient.fromJson(Map<String, dynamic> json) {
    return Patient(
      id: (json['id'] ?? '').toString(),
      clinicId: (json['clinicId'] ?? '').toString(),
      patientCode: (json['patientCode'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      age: (json['age'] as num?)?.toInt(),
      ageMonths: (json['ageMonths'] as num?)?.toInt() ?? 0,
      address: (json['address'] ?? '').toString(),
      lastVisitDate: json['lastVisitDate']?.toString(),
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
