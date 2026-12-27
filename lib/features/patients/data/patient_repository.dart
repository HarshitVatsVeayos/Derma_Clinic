// File: lib/features/patients/data/patient_repository.dart
// Purpose: Repository for registering patients, listing patients (role-projected),
// and recording patient consent via AppSync.
// Used by: patients_page.dart and photos_page.dart.
// Security note: Billing calls listBillingPatients (id, code, name, phone only).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../../auth/domain/auth_user.dart';
import '../domain/patient.dart';

/// Provides [PatientRepository] to UI controllers.
final patientRepositoryProvider = Provider<PatientRepository>((ref) {
  return PatientRepository(AppSyncClient());
});

/// Manages Patient and Consent GraphQL operations.
class PatientRepository {
  PatientRepository(this._client);
  final AppSyncClient _client;

  /// Fetches patients using the endpoint permitted for [role].
  Future<List<Patient>> fetchPatientsForRole(StaffRole role) async {
    final field = role == StaffRole.billing
        ? 'listBillingPatients'
        : 'fetchPatients';
    final doc = 'query Fetch { $field }';
    final data = await _client.query(field, doc);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(Patient.fromJson)
        .toList();
  }

  /// Registers a new patient and optionally adds them to today's queue.
  Future<void> registerPatient({
    required String name,
    required int age,
    required String sex,
    required String skinType,
    required String allergies,
    required String phone,
    required String visitTime,
  }) async {
    const doc = r'''
      mutation RegisterPatient(
        $name: String!,
        $age: Int!,
        $sex: String!,
        $skin: String!,
        $allergies: String,
        $phone: String,
        $visitTime: String
      ) {
        registerPatient(
          name: $name,
          age: $age,
          sex: $sex,
          fitzpatrickSkinType: $skin,
          allergies: $allergies,
          phone: $phone,
          visitTime: $visitTime
        )
      }
    ''';
    await _client.mutate(
      'registerPatient',
      doc,
      variables: {
        'name': name,
        'age': age,
        'sex': sex,
        'skin': skinType,
        'allergies': allergies,
        'phone': phone,
        'visitTime': visitTime,
      },
    );
  }

  /// Records or withdraws a patient's consent ('Photo' or 'Treatment').
  Future<void> recordConsent({
    required String patientId,
    required String type,
    required bool granted,
  }) async {
    const doc = r'''
      mutation RecordConsent($patientId: String!, $type: String!, $granted: Boolean!) {
        recordConsent(patientId: $patientId, type: $type, granted: $granted)
      }
    ''';
    await _client.mutate(
      'recordConsent',
      doc,
      variables: {'patientId': patientId, 'type': type, 'granted': granted},
    );
  }
}
