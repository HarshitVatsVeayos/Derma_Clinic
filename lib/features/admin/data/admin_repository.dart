// File: lib/features/admin/data/admin_repository.dart
// Purpose: AppSync GraphQL repository for all VEAYOS Admin Console operations:
// onboarding doctors, single-clinic staff creation, versioned presets, atlas defaults,
// suspend/reactivate with global sign-out, email recovery, and masked audit logs.
// Used by: admin_onboard_page.dart, admin_presets_page.dart, admin_access_page.dart.
// Security note: Server enforces Admin-only role and never exposes patient PHI.

import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../domain/admin_models.dart';

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(AppSyncClient()),
);

class AdminRepository {
  AdminRepository(this._client);
  final AppSyncClient _client;

  Future<AdminWorkspacesBundle> listWorkspaces() async {
    const query = 'query { adminListWorkspaces }';
    final data = await _client.query('adminListWorkspaces', query);
    final map = Map<String, dynamic>.from(data as Map);
    final workspaces = (map['workspaces'] as List<dynamic>? ?? const [])
        .map(
          (e) => AdminWorkspace.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    final logs = (map['auditLogs'] as List<dynamic>? ?? const [])
        .map(
          (e) => AdminAuditEntry.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    return AdminWorkspacesBundle(
      suggestedNextCode: (map['suggestedNextCode'] ?? 'D-0001') as String,
      workspaces: workspaces,
      auditLogs: logs,
    );
  }

  Future<Map<String, dynamic>> onboardDoctor({
    required String clinicCode,
    required String doctorName,
    required String clinicName,
    required String email,
    String? whatsappNumber,
    String? idempotencyKey,
  }) async {
    const mutation = '''
      mutation AdminOnboardDoctor(
        \$clinicCode: String!,
        \$doctorName: String!,
        \$clinicName: String!,
        \$email: String!,
        \$whatsappNumber: String,
        \$idempotencyKey: String
      ) {
        adminOnboardDoctor(
          clinicCode: \$clinicCode,
          doctorName: \$doctorName,
          clinicName: \$clinicName,
          email: \$email,
          whatsappNumber: \$whatsappNumber,
          idempotencyKey: \$idempotencyKey
        )
      }
    ''';
    final data = await _client.mutate(
      'adminOnboardDoctor',
      mutation,
      variables: {
        'clinicCode': clinicCode,
        'doctorName': doctorName,
        'clinicName': clinicName,
        'email': email,
        if (whatsappNumber != null && whatsappNumber.isNotEmpty)
          'whatsappNumber': whatsappNumber,
        if (idempotencyKey != null && idempotencyKey.isNotEmpty)
          'idempotencyKey': idempotencyKey,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> createClinicStaff({
    required String clinicId,
    required String role,
    required String name,
    required String email,
    String? phone,
  }) async {
    const mutation = '''
      mutation AdminCreateClinicStaff(
        \$clinicId: String!,
        \$role: String!,
        \$name: String!,
        \$email: String!,
        \$phone: String
      ) {
        adminCreateClinicStaff(
          clinicId: \$clinicId,
          role: \$role,
          name: \$name,
          email: \$email,
          phone: \$phone
        )
      }
    ''';
    final data = await _client.mutate(
      'adminCreateClinicStaff',
      mutation,
      variables: {
        'clinicId': clinicId,
        'role': role,
        'name': name,
        'email': email,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> retryWelcome(String clinicId) async {
    const mutation = '''
      mutation AdminRetryWelcome(\$clinicId: String!) {
        adminRetryWelcome(clinicId: \$clinicId)
      }
    ''';
    await _client.mutate(
      'adminRetryWelcome',
      mutation,
      variables: {'clinicId': clinicId},
    );
  }

  Future<AdminPresetsBundle> fetchPresets(String clinicId) async {
    const query = '''
      query AdminFetchPresets(\$clinicId: String!) {
        adminFetchPresets(clinicId: \$clinicId)
      }
    ''';
    final data = await _client.query(
      'adminFetchPresets',
      query,
      variables: {'clinicId': clinicId},
    );
    final map = Map<String, dynamic>.from(data as Map);
    final presets = (map['presets'] as List<dynamic>? ?? const [])
        .map((e) => PresetItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return AdminPresetsBundle(
      clinicId: (map['clinicId'] ?? clinicId) as String,
      adultDefaultAtlasMode:
          (map['adultDefaultAtlasMode'] ?? 'front') as String,
      childDefaultAtlasMode:
          (map['childDefaultAtlasMode'] ?? 'child_body') as String,
      presets: presets,
    );
  }

  Future<void> publishPresets({
    required String clinicId,
    required String category,
    required List<PresetItem> items,
  }) async {
    const mutation = '''
      mutation AdminPublishPresets(
        \$clinicId: String!,
        \$category: String!,
        \$itemsJson: AWSJSON!
      ) {
        adminPublishPresets(
          clinicId: \$clinicId,
          category: \$category,
          itemsJson: \$itemsJson
        )
      }
    ''';
    await _client.mutate(
      'adminPublishPresets',
      mutation,
      variables: {
        'clinicId': clinicId,
        'category': category,
        'itemsJson': jsonEncode(items.map((e) => e.toJson()).toList()),
      },
    );
  }

  Future<void> updateAtlasDefaults({
    required String clinicId,
    required String adultDefaultAtlasMode,
    required String childDefaultAtlasMode,
  }) async {
    const mutation = '''
      mutation AdminUpdateAtlasDefaults(
        \$clinicId: String!,
        \$adultDefaultAtlasMode: String!,
        \$childDefaultAtlasMode: String!
      ) {
        adminUpdateAtlasDefaults(
          clinicId: \$clinicId,
          adultDefaultAtlasMode: \$adultDefaultAtlasMode,
          childDefaultAtlasMode: \$childDefaultAtlasMode
        )
      }
    ''';
    await _client.mutate(
      'adminUpdateAtlasDefaults',
      mutation,
      variables: {
        'clinicId': clinicId,
        'adultDefaultAtlasMode': adultDefaultAtlasMode,
        'childDefaultAtlasMode': childDefaultAtlasMode,
      },
    );
  }

  Future<void> setClinicAccess({
    required String clinicId,
    required String accountStatus,
    String? billingStatus,
    required String reason,
  }) async {
    const mutation = '''
      mutation AdminSetClinicAccess(
        \$clinicId: String!,
        \$accountStatus: String!,
        \$billingStatus: String,
        \$reason: String!
      ) {
        adminSetClinicAccess(
          clinicId: \$clinicId,
          accountStatus: \$accountStatus,
          billingStatus: \$billingStatus,
          reason: \$reason
        )
      }
    ''';
    await _client.mutate(
      'adminSetClinicAccess',
      mutation,
      variables: {
        'clinicId': clinicId,
        'accountStatus': accountStatus,
        if (billingStatus != null) 'billingStatus': billingStatus,
        'reason': reason,
      },
    );
  }

  Future<void> recoverDoctorEmail({
    required String clinicId,
    required String newEmail,
    required String reviewerName,
    required String verificationNotes,
  }) async {
    const mutation = '''
      mutation AdminRecoverDoctorEmail(
        \$clinicId: String!,
        \$newEmail: String!,
        \$reviewerName: String!,
        \$verificationNotes: String!
      ) {
        adminRecoverDoctorEmail(
          clinicId: \$clinicId,
          newEmail: \$newEmail,
          reviewerName: \$reviewerName,
          verificationNotes: \$verificationNotes
        )
      }
    ''';
    await _client.mutate(
      'adminRecoverDoctorEmail',
      mutation,
      variables: {
        'clinicId': clinicId,
        'newEmail': newEmail,
        'reviewerName': reviewerName,
        'verificationNotes': verificationNotes,
      },
    );
  }
}
