// File: lib/features/admin/domain/admin_models.dart
// Purpose: Domain models for the VEAYOS Employee Admin Console: AdminWorkspace,
// AdminAuditEntry (masked emails/phones), PresetItem, and AdminPresetsBundle.
// Used by: admin_repository.dart, csv_preset_validator.dart, and Admin pages.
// Security note: Admin never reads patient PHI; audit entries mask emails and phones.

class AdminWorkspace {
  const AdminWorkspace({
    required this.clinicId,
    required this.clinicCode,
    required this.clinicName,
    required this.doctorName,
    required this.doctorEmailMasked,
    required this.accountStatus,
    required this.billingStatus,
    required this.welcomePdfStatus,
    required this.welcomeAttempts,
    required this.adultDefaultAtlasMode,
    required this.childDefaultAtlasMode,
  });

  final String clinicId;
  final String clinicCode;
  final String clinicName;
  final String doctorName;
  final String doctorEmailMasked;
  final String accountStatus;
  final String billingStatus;
  final String welcomePdfStatus;
  final int welcomeAttempts;
  final String adultDefaultAtlasMode;
  final String childDefaultAtlasMode;

  bool get isSuspended => accountStatus == 'suspended';

  factory AdminWorkspace.fromJson(Map<String, dynamic> json) {
    return AdminWorkspace(
      clinicId: (json['clinicId'] ?? '') as String,
      clinicCode: (json['clinicCode'] ?? '') as String,
      clinicName: (json['clinicName'] ?? '') as String,
      doctorName: (json['doctorName'] ?? 'Doctor') as String,
      doctorEmailMasked: (json['doctorEmailMasked'] ?? '') as String,
      accountStatus: (json['accountStatus'] ?? 'active') as String,
      billingStatus: (json['billingStatus'] ?? 'Paid') as String,
      welcomePdfStatus: (json['welcomePdfStatus'] ?? 'Ready') as String,
      welcomeAttempts: (json['welcomeAttempts'] as num?)?.toInt() ?? 0,
      adultDefaultAtlasMode:
          (json['adultDefaultAtlasMode'] ?? 'front') as String,
      childDefaultAtlasMode:
          (json['childDefaultAtlasMode'] ?? 'child_body') as String,
    );
  }
}

class AdminAuditEntry {
  const AdminAuditEntry({
    required this.id,
    required this.clinicId,
    required this.event,
    required this.maskedDetails,
    required this.occurredAt,
  });

  final String id;
  final String clinicId;
  final String event;
  final String maskedDetails;
  final String occurredAt;

  factory AdminAuditEntry.fromJson(Map<String, dynamic> json) {
    return AdminAuditEntry(
      id: (json['id'] ?? '') as String,
      clinicId: (json['clinicId'] ?? '') as String,
      event: (json['event'] ?? '') as String,
      maskedDetails: (json['maskedDetails'] ?? '') as String,
      occurredAt: (json['occurredAt'] ?? '') as String,
    );
  }
}

class AdminWorkspacesBundle {
  const AdminWorkspacesBundle({
    required this.suggestedNextCode,
    required this.workspaces,
    required this.auditLogs,
  });

  final String suggestedNextCode;
  final List<AdminWorkspace> workspaces;
  final List<AdminAuditEntry> auditLogs;
}

class PresetItem {
  const PresetItem({
    this.id = '',
    required this.category,
    required this.code,
    required this.name,
    this.defaultFeePaise = 0,
    this.formOrStrength = '',
    this.version = 1,
    this.isActive = true,
  });

  final String id;
  final String category;
  final String code;
  final String name;
  final int defaultFeePaise;
  final String formOrStrength;
  final int version;
  final bool isActive;

  Map<String, dynamic> toJson() => {
    'code': code,
    'name': name,
    'defaultFeePaise': defaultFeePaise,
    'formOrStrength': formOrStrength,
  };

  factory PresetItem.fromJson(Map<String, dynamic> json) {
    return PresetItem(
      id: (json['id'] ?? '') as String,
      category: (json['category'] ?? 'Diagnosis') as String,
      code: (json['code'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      defaultFeePaise: (json['defaultFeePaise'] as num?)?.toInt() ?? 0,
      formOrStrength: (json['formOrStrength'] ?? '') as String,
      version: (json['version'] as num?)?.toInt() ?? 1,
      isActive: json['isActive'] != false,
    );
  }
}

class AdminPresetsBundle {
  const AdminPresetsBundle({
    required this.clinicId,
    required this.adultDefaultAtlasMode,
    required this.childDefaultAtlasMode,
    required this.presets,
  });

  final String clinicId;
  final String adultDefaultAtlasMode;
  final String childDefaultAtlasMode;
  final List<PresetItem> presets;
}
