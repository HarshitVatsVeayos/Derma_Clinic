// File: lib/features/dashboard/data/dashboard_repository.dart
// Purpose: GraphQL repository for Doctor-only analytics metrics and dashboard template selection.
// Used by: dashboard_page.dart and dashboard providers.
// Security note: Server enforces Doctor-only access and derives clinicId from JWT.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/graphql_client.dart';
import '../domain/dashboard_models.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => DashboardRepository(AppSyncClient()),
);

class DashboardRepository {
  DashboardRepository(this._client);
  final AppSyncClient _client;

  /// Fetches Doctor-only metrics for [window] ('weekly', 'monthly', 'quarterly').
  Future<DashboardMetricsData> fetchMetrics(
    DashboardWindow window, {
    String? referenceDate,
  }) async {
    const query = '''
      query FetchDoctorDashboardMetrics(\$window: String!, \$referenceDate: String) {
        fetchDoctorDashboardMetrics(window: \$window, referenceDate: \$referenceDate)
      }
    ''';
    final data = await _client.query(
      'fetchDoctorDashboardMetrics',
      query,
      variables: {
        'window': window.key,
        if (referenceDate != null) 'referenceDate': referenceDate,
      },
    );
    return DashboardMetricsData.fromJson(
      Map<String, dynamic>.from(data as Map),
    );
  }

  /// Persists the Doctor's chosen dashboard layout template.
  Future<DashboardTemplate> setTemplate(DashboardTemplate template) async {
    const mutation = '''
      mutation SetDashboardTemplate(\$template: String!) {
        setDashboardTemplate(template: \$template)
      }
    ''';
    final data = await _client.mutate(
      'setDashboardTemplate',
      mutation,
      variables: {'template': template.key},
    );
    final map = Map<String, dynamic>.from(data as Map);
    return DashboardTemplate.fromKey(map['dashboardTemplate'] as String?);
  }
}
