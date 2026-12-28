// File: lib/core/widgets/state_views.dart
// Purpose: Shared UI state widgets (LoadingView with shimmer, EmptyView, ErrorView,
// OfflineBanner) and the responsive VeayosShell (sidebar >= 900px, drawer/bottom bar
// < 900px, role-filtered menu from Cognito, System/Light/Dark theme toggle).
// Used by: All feature pages in lib/features/*/presentation/*.dart.
// Security note: Menu items are filtered strictly by Cognito StaffRole; no role dropdown.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/domain/auth_user.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/doctor_settings/data/doctor_settings_repository.dart';
import '../../features/records/presentation/records_page.dart';
import '../network/connectivity_provider.dart';
import '../theme/app_theme.dart';
import 'shimmer_loader.dart';
import 'veayos_sidebar.dart';

/// Navigation item definition for the sidebar and phone bottom bar.
class NavDestination {
  const NavDestination({
    required this.route,
    required this.label,
    required this.icon,
    this.allowedRoles,
  });

  final String route;
  final String label;
  final IconData icon;
  final List<StaffRole>? allowedRoles;
}

/// All Today-scope routes; filtered per Cognito [StaffRole].
const List<NavDestination> veayosDestinations = [
  NavDestination(
    route: '/dashboard',
    label: 'Dashboard',
    icon: Icons.analytics_outlined,
    allowedRoles: [StaffRole.doctor],
  ),
  NavDestination(
    route: '/queue',
    label: 'Queue',
    icon: Icons.view_list_rounded,
    allowedRoles: [
      StaffRole.doctor,
      StaffRole.reception,
      StaffRole.assistant,
      StaffRole.billing,
    ],
  ),
  NavDestination(
    route: '/patients',
    label: 'Patients',
    icon: Icons.people_outline_rounded,
    allowedRoles: [
      StaffRole.doctor,
      StaffRole.reception,
      StaffRole.assistant,
      StaffRole.billing,
    ],
  ),
  NavDestination(
    route: '/consultation',
    label: 'Consultation',
    icon: Icons.medical_services_outlined,
    allowedRoles: [StaffRole.doctor],
  ),
  NavDestination(
    route: '/photos',
    label: 'Photos',
    icon: Icons.photo_camera_outlined,
    allowedRoles: [StaffRole.doctor, StaffRole.assistant],
  ),
  NavDestination(
    route: '/records',
    label: 'Records',
    icon: Icons.receipt_long_outlined,
    allowedRoles: [StaffRole.doctor, StaffRole.reception, StaffRole.billing],
  ),
  NavDestination(
    route: '/print-rx',
    label: 'Print Rx',
    icon: Icons.print_outlined,
    allowedRoles: [StaffRole.doctor, StaffRole.reception],
  ),
  NavDestination(
    route: '/admin/onboard',
    label: 'Onboard doctor',
    icon: Icons.add_box_outlined,
    allowedRoles: [StaffRole.admin],
  ),
  NavDestination(
    route: '/admin/presets',
    label: 'Presets',
    icon: Icons.tune_outlined,
    allowedRoles: [StaffRole.admin],
  ),
  NavDestination(
    route: '/admin/access',
    label: 'Access',
    icon: Icons.admin_panel_settings_outlined,
    allowedRoles: [StaffRole.admin],
  ),
];

/// Returns only the destinations permitted for [role].
List<NavDestination> destinationsForRole(StaffRole role) {
  return veayosDestinations
      .where((d) => d.allowedRoles == null || d.allowedRoles!.contains(role))
      .toList();
}

/// Standard first-load shimmer placeholder used by all screens.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message = 'Loading clinic records...'});
  final String message;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          const ShimmerList(itemCount: 3),
        ],
      ),
    );
  }
}

/// Standard empty state widget used by all screens.
class EmptyView extends StatelessWidget {
  const EmptyView({super.key, required this.message, this.action});
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final accent = VeayosColors.accentText(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: accent.withValues(alpha: 0.12),
                child: Icon(Icons.inbox_outlined, size: 24, color: accent),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (action != null) ...[const SizedBox(height: 12), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Standard error state widget with retry action.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              color: VeayosColors.kpiCoral,
              size: 34,
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Banner shown at the top of screens when the device is offline.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: VeayosColors.kpiCoral,
      child: const Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'You are offline. Changes cannot be saved until internet returns.',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Responsive VEAYOS shell with sidebar (>= 900px) and mobile drawer/bottom bar (< 900px).
class VeayosShell extends ConsumerWidget {
  const VeayosShell({
    super.key,
    required this.currentRoute,
    required this.child,
  });

  final String currentRoute;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;
    final themeMode = ref.watch(themeModeProvider);
    final isOnline = ref.watch(isOnlineProvider).valueOrNull ?? true;
    final items = user != null
        ? destinationsForRole(user.role)
        : <NavDestination>[];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final canReadClinic =
        user != null &&
        (user.role == StaffRole.doctor ||
            user.role == StaffRole.reception ||
            user.role == StaffRole.billing);
    final clinicName = canReadClinic
        ? (ref.watch(clinicSettingsProvider).valueOrNull?.name ?? '')
        : '';
    final doctorDisplayName = user?.role == StaffRole.doctor
        ? (ref.watch(doctorProfileProvider).valueOrNull?.doctorName ?? '')
        : '';

    return Scaffold(
      // On narrow screens, provide a clean AppBar for the hamburger drawer trigger.
      appBar: wide
          ? null
          : AppBar(
              backgroundColor: VeayosColors.headerBlue,
              foregroundColor: Colors.white,
              title: const Text(
                'VEAYOS',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              actions: [
                if (user != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Center(
                      child: Text(
                        user.role.label,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
      drawer: wide
          ? null
          : Drawer(
              child: VeayosSidebar(
                user: user,
                clinicName: clinicName,
                displayName: doctorDisplayName,
                items: items,
                currentRoute: currentRoute,
                themeMode: themeMode,
                onToggleTheme: () =>
                    ref.read(themeModeProvider.notifier).toggle(),
                onNavigate: (r) {
                  Navigator.pop(context);
                  context.go(r);
                },
                onSignOut: () {
                  Navigator.pop(context);
                  ref.read(authControllerProvider.notifier).signOut();
                },
              ),
            ),
      body: Column(
        children: [
          if (!isOnline) const OfflineBanner(),
          Expanded(
            child: Row(
              children: [
                if (wide)
                  SizedBox(
                    width: 244,
                    child: VeayosSidebar(
                      user: user,
                      clinicName: clinicName,
                      displayName: doctorDisplayName,
                      items: items,
                      currentRoute: currentRoute,
                      themeMode: themeMode,
                      onToggleTheme: () =>
                          ref.read(themeModeProvider.notifier).toggle(),
                      onNavigate: (r) => context.go(r),
                      onSignOut: () =>
                          ref.read(authControllerProvider.notifier).signOut(),
                    ),
                  ),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: !wide && items.length >= 2
          ? NavigationBar(
              selectedIndex: items
                  .indexWhere((i) => i.route == currentRoute)
                  .clamp(0, items.length - 1),
              onDestinationSelected: (idx) => context.go(items[idx].route),
              destinations: items
                  .take(5)
                  .map(
                    (i) => NavigationDestination(
                      icon: Icon(i.icon),
                      label: i.label,
                    ),
                  )
                  .toList(),
            )
          : null,
    );
  }
}
