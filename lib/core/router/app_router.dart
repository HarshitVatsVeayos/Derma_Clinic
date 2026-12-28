// File: lib/core/router/app_router.dart
// Purpose: Configures go_router with Cognito auth redirects, post-login landing
// on /queue, and client-side role route guards matching server permissions.
// Used by: lib/main.dart.
// Security note: Server enforces all permissions; route guards only improve UX.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/admin/presentation/admin_access_page.dart';
import '../../features/admin/presentation/admin_onboard_page.dart';
import '../../features/admin/presentation/admin_presets_page.dart';
import '../../features/auth/domain/auth_user.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/lockout_pages.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/consultation/presentation/consultation_page.dart';
import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/doctor_settings/presentation/permits_settings_page.dart';
import '../../features/doctor_settings/presentation/profile_settings_page.dart';
import '../../features/doctor_settings/presentation/security_settings_page.dart';
import '../../features/letterhead/presentation/letterhead_page.dart';
import '../../features/patients/presentation/patient_profile_page.dart';
import '../../features/patients/presentation/patients_page.dart';
import '../../features/photos/presentation/photos_page.dart';
import '../../features/queue/presentation/queue_page.dart';
import '../../features/records/presentation/print_rx_page.dart';
import '../../features/records/presentation/records_page.dart';
import '../widgets/state_views.dart';

/// Provides the [GoRouter] wired to [authControllerProvider].
final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authControllerProvider);

  return GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      if (authState.status == AuthStatus.suspended) {
        return state.matchedLocation == '/suspended' ? null : '/suspended';
      }
      if (authState.status == AuthStatus.notRegistered) {
        return state.matchedLocation == '/not-registered'
            ? null
            : '/not-registered';
      }

      final isSignedIn = authState.status == AuthStatus.authenticated;
      final onLogin = state.matchedLocation == '/login';

      if (!isSignedIn) {
        return onLogin ? null : '/login';
      }
      final role = authState.user?.role;
      if (onLogin) {
        if (role == StaffRole.admin) return '/admin/onboard';
        if (role == StaffRole.doctor) return '/dashboard';
        return '/queue';
      }

      // Enforce role-based route access.
      final loc = state.matchedLocation;
      if (role == StaffRole.admin && !loc.startsWith('/admin/')) {
        return '/admin/onboard';
      }
      if (loc.startsWith('/admin/') && role != StaffRole.admin) {
        return '/queue';
      }
      if (loc == '/consultation' && role != StaffRole.doctor) return '/queue';
      if (loc == '/dashboard' && role != StaffRole.doctor) return '/queue';
      if (loc.startsWith('/my-settings/') && role != StaffRole.doctor) {
        return '/queue';
      }
      if (loc == '/photos' &&
          role != StaffRole.doctor &&
          role != StaffRole.assistant) {
        return '/queue';
      }
      if (loc == '/print-rx' &&
          role != StaffRole.doctor &&
          role != StaffRole.reception) {
        return '/queue';
      }
      if (loc == '/records' &&
          role != StaffRole.doctor &&
          role != StaffRole.reception &&
          role != StaffRole.billing) {
        return '/queue';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(
        path: '/suspended',
        builder: (_, __) => const AccountSuspendedPage(),
      ),
      GoRoute(
        path: '/not-registered',
        builder: (_, __) => const NotRegisteredPage(),
      ),
      ShellRoute(
        builder: (_, state, child) =>
            VeayosShell(currentRoute: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (_, __) => const DashboardPage(),
          ),
          GoRoute(path: '/queue', builder: (_, __) => const QueuePage()),
          GoRoute(path: '/patients', builder: (_, __) => const PatientsPage()),
          GoRoute(
            path: '/patients/:id',
            builder: (_, state) =>
                PatientProfilePage(patientId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/consultation',
            builder: (_, state) => ConsultationPage(
              initialPatientId: state.uri.queryParameters['patientId'],
              queueEntryId: state.uri.queryParameters['queueId'],
            ),
          ),
          GoRoute(
            path: '/photos',
            builder: (_, state) => PhotosPage(
              initialPatientId: state.uri.queryParameters['patientId'],
            ),
          ),
          GoRoute(path: '/records', builder: (_, __) => const RecordsPage()),
          GoRoute(
            path: '/my-settings/letterhead',
            builder: (_, __) => const LetterheadPage(),
          ),
          GoRoute(
            path: '/my-settings/profile',
            builder: (_, __) => const ProfileSettingsPage(),
          ),
          GoRoute(
            path: '/my-settings/permits',
            builder: (_, __) => const PermitsSettingsPage(),
          ),
          GoRoute(
            path: '/my-settings/security',
            builder: (_, __) => const SecuritySettingsPage(),
          ),
          GoRoute(
            path: '/admin/onboard',
            builder: (_, __) => const AdminOnboardPage(),
          ),
          GoRoute(
            path: '/admin/presets',
            builder: (_, __) => const AdminPresetsPage(),
          ),
          GoRoute(
            path: '/admin/access',
            builder: (_, __) => const AdminAccessPage(),
          ),
          GoRoute(
            path: '/print-rx',
            builder: (_, state) => PrintRxPage(
              initialVisitId: state.uri.queryParameters['visitId'],
            ),
          ),
        ],
      ),
    ],
  );
});
