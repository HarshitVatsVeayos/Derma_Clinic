// File: lib/features/doctor_settings/domain/doctor_settings_models.dart
// Purpose: Domain models for Doctor MY SETTINGS: Profile & Clinic with before/after diff,
// regulatory Permits with expiry calculation and soft delete, and DoctorChangeLog.
// Used by: doctor_settings_repository.dart, profile/permits/security pages, and tests.
// Security note: Doctor-only data; never stores passwords, tokens, or MFA secrets.

/// Computed expiry status for a regulatory permit.
enum PermitExpiryStatus { valid, expiringSoon, expired }

class DoctorChangeLogEntry {
  const DoctorChangeLogEntry({
    required this.id,
    required this.section,
    required this.summary,
    required this.occurredAt,
    this.diff = const {},
  });

  final String id;
  final String section;
  final String summary;
  final String occurredAt;
  final Map<String, dynamic> diff;

  factory DoctorChangeLogEntry.fromJson(Map<String, dynamic> json) {
    final rawDiff = json['diffJson'];
    final diffMap = rawDiff is Map
        ? Map<String, dynamic>.from(rawDiff)
        : const <String, dynamic>{};
    return DoctorChangeLogEntry(
      id: (json['id'] ?? '') as String,
      section: (json['section'] ?? 'profile') as String,
      summary: (json['summary'] ?? '') as String,
      occurredAt: (json['occurredAt'] ?? '') as String,
      diff: diffMap,
    );
  }
}

class DoctorProfileSettings {
  const DoctorProfileSettings({
    required this.doctorName,
    required this.email,
    required this.qualification,
    required this.registrationNo,
    required this.clinicName,
    required this.address,
    required this.city,
    required this.state,
    required this.pincode,
    required this.contactPhone,
    required this.whatsappNumber,
    this.changeLogs = const [],
  });

  final String doctorName;
  final String email;
  final String qualification;
  final String registrationNo;
  final String clinicName;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final String contactPhone;
  final String whatsappNumber;
  final List<DoctorChangeLogEntry> changeLogs;

  /// Computes a before/after diff of only modified fields for the Review Changes dialog.
  Map<String, ({String before, String after})> diffWith(
    DoctorProfileSettings updated,
  ) {
    final pairs = <String, (String, String)>{
      'Doctor name': (doctorName, updated.doctorName),
      'Qualification': (qualification, updated.qualification),
      'Registration no': (registrationNo, updated.registrationNo),
      'Clinic name': (clinicName, updated.clinicName),
      'Address': (address, updated.address),
      'City': (city, updated.city),
      'State': (state, updated.state),
      'Pincode': (pincode, updated.pincode),
      'Contact phone': (contactPhone, updated.contactPhone),
      'WhatsApp number': (whatsappNumber, updated.whatsappNumber),
    };
    final out = <String, ({String before, String after})>{};
    for (final e in pairs.entries) {
      final b = e.value.$1.trim();
      final a = e.value.$2.trim();
      if (b != a) {
        out[e.key] = (before: b, after: a);
      }
    }
    return out;
  }

  factory DoctorProfileSettings.fromJson(Map<String, dynamic> json) {
    return DoctorProfileSettings(
      doctorName: (json['doctorName'] ?? '') as String,
      email: (json['email'] ?? '') as String,
      qualification: (json['qualification'] ?? '') as String,
      registrationNo: (json['registrationNo'] ?? '') as String,
      clinicName: (json['clinicName'] ?? '') as String,
      address: (json['address'] ?? '') as String,
      city: (json['city'] ?? '') as String,
      state: (json['state'] ?? '') as String,
      pincode: (json['pincode'] ?? '') as String,
      contactPhone: (json['contactPhone'] ?? '') as String,
      whatsappNumber: (json['whatsappNumber'] ?? '') as String,
      changeLogs: (json['changeLogs'] as List<dynamic>? ?? const [])
          .map(
            (e) => DoctorChangeLogEntry.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
    );
  }
}

class DoctorPermit {
  const DoctorPermit({
    required this.id,
    required this.permitType,
    required this.permitNumber,
    required this.issuingAuthority,
    required this.issuedDate,
    required this.expiryDate,
    required this.status,
  });

  final String id;
  final String permitType;
  final String permitNumber;
  final String issuingAuthority;
  final String issuedDate;
  final String expiryDate;
  final String status;

  bool get isRemoved => status == 'removed';

  /// Evaluates expiry status against [today] (defaults to `DateTime.now()`).
  PermitExpiryStatus expiryStatus({DateTime? today}) {
    final now = today ?? DateTime.now();
    final ref = DateTime(now.year, now.month, now.day);
    final exp = DateTime.tryParse(expiryDate);
    if (exp == null) return PermitExpiryStatus.valid;
    final expDay = DateTime(exp.year, exp.month, exp.day);
    if (expDay.isBefore(ref)) return PermitExpiryStatus.expired;
    if (expDay.difference(ref).inDays <= 30) {
      return PermitExpiryStatus.expiringSoon;
    }
    return PermitExpiryStatus.valid;
  }

  factory DoctorPermit.fromJson(Map<String, dynamic> json) {
    return DoctorPermit(
      id: (json['id'] ?? '') as String,
      permitType: (json['permitType'] ?? '') as String,
      permitNumber: (json['permitNumber'] ?? '') as String,
      issuingAuthority: (json['issuingAuthority'] ?? '') as String,
      issuedDate: (json['issuedDate'] ?? '') as String,
      expiryDate: (json['expiryDate'] ?? '') as String,
      status: (json['status'] ?? 'active') as String,
    );
  }
}

class DoctorPermitsBundle {
  const DoctorPermitsBundle({required this.permits, required this.changeLogs});

  final List<DoctorPermit> permits;
  final List<DoctorChangeLogEntry> changeLogs;
}
