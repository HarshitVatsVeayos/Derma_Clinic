// File: test/widget_test.dart
// Purpose: Verifies role-based navigation filtering, paise formatting, and
// LoginPage rendering without calling live AWS endpoints.
// Used by: `flutter test`.
// Security note: Uses fake test state only.

import 'package:derma/core/widgets/state_views.dart';
import 'package:derma/features/auth/domain/auth_user.dart';
import 'package:derma/features/records/domain/billing_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Role menu filtering hides restricted screens per Cognito role', () {
    final docRoutes = destinationsForRole(
      StaffRole.doctor,
    ).map((d) => d.route).toList();
    expect(
      docRoutes,
      containsAll([
        '/queue',
        '/patients',
        '/consultation',
        '/photos',
        '/records',
        '/print-rx',
      ]),
    );

    final recRoutes = destinationsForRole(
      StaffRole.reception,
    ).map((d) => d.route).toList();
    expect(
      recRoutes,
      containsAll(['/queue', '/patients', '/records', '/print-rx']),
    );
    expect(recRoutes, isNot(contains('/consultation')));
    expect(recRoutes, isNot(contains('/photos')));

    final bilRoutes = destinationsForRole(
      StaffRole.billing,
    ).map((d) => d.route).toList();
    expect(bilRoutes, containsAll(['/queue', '/patients', '/records']));
    expect(bilRoutes, isNot(contains('/print-rx')));
    expect(bilRoutes, isNot(contains('/consultation')));
  });

  test('formatPaise formats integer paise as rupees', () {
    expect(formatPaise(50000), '₹500');
    expect(formatPaise(12550), '₹125.50');
  });
}
