// File: lib/features/patients/data/patient_repository.dart
// Purpose: Repository for paginated patient search/list, registration, editing
// (demographics, allergies, medical & skin history), and patient consent.
// Used by: patients_page.dart, patient_edit_sheet.dart, and photos_page.dart.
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

  /// Fetches a paginated list of patients using the endpoint permitted for [role].
  Future<PagedResult<Patient>> fetchPatientsForRole(
    StaffRole role, {
    int limit = 20,
    String? nextToken,
    String? search,
  }) async {
    if (role == StaffRole.billing) {
      const doc = r'''
        query ListBilling($limit: Int, $nextToken: String) {
          listBillingPatients(limit: $limit, nextToken: $nextToken)
        }
      ''';
      final data =
          await _client.query(
                'listBillingPatients',
                doc,
                variables: {'limit': limit, 'nextToken': nextToken},
              )
              as Map<String, dynamic>;
      final rawItems = (data['items'] as List?) ?? const [];
      return PagedResult(
        items: rawItems
            .whereType<Map<String, dynamic>>()
            .map(Patient.fromJson)
            .toList(),
        nextToken: data['nextToken'] as String?,
      );
    }

    const doc = r'''
      query FetchPatients($limit: Int, $nextToken: String, $search: String) {
        fetchPatients(limit: $limit, nextToken: $nextToken, search: $search)
      }
    ''';
    final data =
        await _client.query(
              'fetchPatients',
              doc,
              variables: {
                'limit': limit,
                'nextToken': nextToken,
                'search': search,
              },
            )
            as Map<String, dynamic>;
    final rawItems = (data['items'] as List?) ?? const [];
    return PagedResult(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(Patient.fromJson)
          .toList(),
      nextToken: data['nextToken'] as String?,
    );
  }

  /// Registers a new patient and optionally adds them to today's IST queue.
  Future<void> registerPatient({
    required String name,
    required int age,
    int ageMonths = 0,
    String address = '',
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
        $ageMonths: Int,
        $address: String,
        $sex: String!,
        $skin: String!,
        $allergies: String,
        $phone: String,
        $visitTime: String
      ) {
        registerPatient(
          name: $name,
          age: $age,
          ageMonths: $ageMonths,
          address: $address,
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
        'ageMonths': ageMonths,
        'address': address,
        'sex': sex,
        'skin': skinType,
        'allergies': allergies,
        'phone': phone,
        'visitTime': visitTime,
      },
    );
  }

  /// Updates an existing patient's demographics, allergies, and medical/skin history.
  Future<Patient> editPatient({
    required String patientId,
    required String name,
    required int age,
    int ageMonths = 0,
    String address = '',
    required String phone,
    required String allergies,
    String? medicalHistory,
    String? currentMedicines,
    String? keloidHistory,
    String? scars,
    String? recentTanning,
    String? photosensitisingMeds,
    String? abhaId,
  }) async {
    const doc = r'''
      mutation EditPatient(
        $patientId: String!,
        $name: String,
        $age: Int,
        $ageMonths: Int,
        $address: String,
        $phone: String,
        $allergies: String,
        $medicalHistory: String,
        $currentMedicines: String,
        $keloidHistory: String,
        $scars: String,
        $recentTanning: String,
        $photosensitisingMeds: String,
        $abhaId: String
      ) {
        editPatient(
          patientId: $patientId,
          name: $name,
          age: $age,
          ageMonths: $ageMonths,
          address: $address,
          phone: $phone,
          allergies: $allergies,
          medicalHistory: $medicalHistory,
          currentMedicines: $currentMedicines,
          keloidHistory: $keloidHistory,
          scars: $scars,
          recentTanning: $recentTanning,
          photosensitisingMeds: $photosensitisingMeds,
          abhaId: $abhaId
        )
      }
    ''';
    final data = await _client.mutate(
      'editPatient',
      doc,
      variables: {
        'patientId': patientId,
        'name': name,
        'age': age,
        'ageMonths': ageMonths,
        'address': address,
        'phone': phone,
        'allergies': allergies,
        'medicalHistory': medicalHistory,
        'currentMedicines': currentMedicines,
        'keloidHistory': keloidHistory,
        'scars': scars,
        'recentTanning': recentTanning,
        'photosensitisingMeds': photosensitisingMeds,
        'abhaId': abhaId,
      },
    );
    return Patient.fromJson(data as Map<String, dynamic>);
  }

  /// Records or withdraws a patient's consent ('Photo', 'Treatment', 'WhatsApp', 'SMS').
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
