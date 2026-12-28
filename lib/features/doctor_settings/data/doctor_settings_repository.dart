// File: lib/features/doctor_settings/data/doctor_settings_repository.dart
// Purpose: GraphQL + Cognito repository for Doctor MY SETTINGS: Profile & Clinic
// (with before/after diff & DoctorChangeLog), Permits (with soft delete), and Login & Security.
// Used by: profile_settings_page.dart, permits_settings_page.dart, security_settings_page.dart.
// Security note: Server enforces Doctor-only access; never logs passwords or MFA secrets.

import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../domain/doctor_settings_models.dart';

final doctorSettingsRepositoryProvider = Provider<DoctorSettingsRepository>(
  (ref) => DoctorSettingsRepository(AppSyncClient()),
);

/// Provides the Doctor's current Profile & Clinic settings for sidebar/UI display.
final doctorProfileProvider = FutureProvider<DoctorProfileSettings>((ref) {
  return ref.read(doctorSettingsRepositoryProvider).fetchProfileSettings();
});

class DoctorSettingsRepository {
  DoctorSettingsRepository(this._client);
  final AppSyncClient _client;

  Future<DoctorProfileSettings> fetchProfileSettings() async {
    const query = 'query { getDoctorProfileSettings }';
    final data = await _client.query('getDoctorProfileSettings', query);
    return DoctorProfileSettings.fromJson(
      Map<String, dynamic>.from(data as Map),
    );
  }

  Future<DoctorProfileSettings> updateProfileSettings(
    DoctorProfileSettings next,
  ) async {
    const mutation = '''
      mutation UpdateDoctorProfileSettings(
        \$doctorName: String,
        \$qualification: String,
        \$registrationNo: String,
        \$clinicName: String,
        \$address: String,
        \$city: String,
        \$state: String,
        \$pincode: String,
        \$contactPhone: String,
        \$whatsappNumber: String
      ) {
        updateDoctorProfileSettings(
          doctorName: \$doctorName,
          qualification: \$qualification,
          registrationNo: \$registrationNo,
          clinicName: \$clinicName,
          address: \$address,
          city: \$city,
          state: \$state,
          pincode: \$pincode,
          contactPhone: \$contactPhone,
          whatsappNumber: \$whatsappNumber
        )
      }
    ''';
    final data = await _client.mutate(
      'updateDoctorProfileSettings',
      mutation,
      variables: {
        'doctorName': next.doctorName,
        'qualification': next.qualification,
        'registrationNo': next.registrationNo,
        'clinicName': next.clinicName,
        'address': next.address,
        'city': next.city,
        'state': next.state,
        'pincode': next.pincode,
        'contactPhone': next.contactPhone,
        'whatsappNumber': next.whatsappNumber,
      },
    );
    return DoctorProfileSettings.fromJson(
      Map<String, dynamic>.from(data as Map),
    );
  }

  Future<DoctorPermitsBundle> fetchPermits() async {
    const query = 'query { fetchDoctorPermits }';
    final data = await _client.query('fetchDoctorPermits', query);
    final map = Map<String, dynamic>.from(data as Map);
    final permits = (map['permits'] as List<dynamic>? ?? const [])
        .map((e) => DoctorPermit.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final logs = (map['changeLogs'] as List<dynamic>? ?? const [])
        .map(
          (e) => DoctorChangeLogEntry.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
    return DoctorPermitsBundle(permits: permits, changeLogs: logs);
  }

  Future<void> upsertPermit({
    String? permitId,
    required String permitType,
    required String permitNumber,
    required String issuingAuthority,
    required String issuedDate,
    required String expiryDate,
  }) async {
    const mutation = '''
      mutation UpsertDoctorPermit(
        \$permitId: String,
        \$permitType: String!,
        \$permitNumber: String!,
        \$issuingAuthority: String!,
        \$issuedDate: String!,
        \$expiryDate: String!
      ) {
        upsertDoctorPermit(
          permitId: \$permitId,
          permitType: \$permitType,
          permitNumber: \$permitNumber,
          issuingAuthority: \$issuingAuthority,
          issuedDate: \$issuedDate,
          expiryDate: \$expiryDate
        )
      }
    ''';
    await _client.mutate(
      'upsertDoctorPermit',
      mutation,
      variables: {
        if (permitId != null) 'permitId': permitId,
        'permitType': permitType,
        'permitNumber': permitNumber,
        'issuingAuthority': issuingAuthority,
        'issuedDate': issuedDate,
        'expiryDate': expiryDate,
      },
    );
  }

  Future<void> removePermit(String permitId) async {
    const mutation = '''
      mutation RemoveDoctorPermit(\$permitId: String!) {
        removeDoctorPermit(permitId: \$permitId)
      }
    ''';
    await _client.mutate(
      'removeDoctorPermit',
      mutation,
      variables: {'permitId': permitId},
    );
  }

  /// Updates the signed-in Doctor's Cognito password and records an audit log without secrets.
  Future<void> updatePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await Amplify.Auth.updatePassword(
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
    await _logSecurityEvent('Updated account password');
  }

  /// Starts Authenticator TOTP MFA setup and returns the shared secret / URI.
  Future<TotpSetupDetails> setUpTotp() async {
    return Amplify.Auth.setUpTotp();
  }

  /// Verifies a 6-digit TOTP code and enables preferred TOTP MFA in Cognito.
  Future<void> verifyTotp(String code) async {
    await Amplify.Auth.verifyTotpSetup(code);
    final cognitoPlugin = Amplify.Auth.getPlugin(AmplifyAuthCognito.pluginKey);
    await cognitoPlugin.updateMfaPreference(totp: MfaPreference.preferred);
    await _logSecurityEvent('Enabled Authenticator TOTP MFA');
  }

  Future<void> _logSecurityEvent(String summary) async {
    const mutation = '''
      mutation LogSecurityChange(\$summary: String!) {
        logSecurityChange(summary: \$summary)
      }
    ''';
    await _client.mutate(
      'logSecurityChange',
      mutation,
      variables: {'summary': summary},
    );
  }
}
