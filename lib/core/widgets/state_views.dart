// File: lib/core/widgets/state_views.dart
// Purpose: Shared UI state widgets (LoadingView, EmptyView, ErrorView, OfflineBanner)
// and the responsive VeayosShell (blue topbar, sidebar on wide screens, drawer/bottom bar
// on phones, role-filtered menu from Cognito, theme toggle, and sign-out button).
// Used by: All feature pages in lib/features/*/presentation/*.dart.
// Security note: Menu items are filtered strictly by Cognito StaffRole; no role dropdown.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/domain/auth_user.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../network/connectivity_provider.dart';
import '../theme/app_theme.dart';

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
];

/// Returns only the destinations permitted for [role].
List<NavDestination> destinationsForRole(StaffRole role) {
  return veayosDestinations
      .where((d) => d.allowedRoles == null || d.allowedRoles!.contains(role))
      .toList();
}

/// Standard loading indicator used by all screens.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message = 'Loading clinic records...'});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(message, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.inbox_outlined, size: 36),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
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

/// Responsive VEAYOS shell with blue topbar, sidebar (>= 900px), and bottom bar/drawer (< 900px).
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

    return Scaffold(
      appBar: AppBar(
        backgroundColor: VeayosColors.headerBlue,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Image.asset('design/veayos-logo.png', fit: BoxFit.contain),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'VEAYOS',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                Text('DERMA CLINIC MANAGEMENT', style: TextStyle(fontSize: 10)),
              ],
            ),
          ],
        ),
        actions: [
          if (user != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Chip(
                backgroundColor: Colors.white.withValues(alpha: 0.16),
                label: Text(
                  user.role.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: themeMode == ThemeMode.dark
                ? 'Switch to light theme'
                : 'Switch to dark theme',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              themeMode == ThemeMode.dark ? Icons.light_mode : Icons.dark_mode,
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      drawer: wide
          ? null
          : Drawer(
              child: _SidebarContent(
                user: user,
                items: items,
                currentRoute: currentRoute,
                onNavigate: (r) {
                  Navigator.pop(context);
                  context.go(r);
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
                    width: 250,
                    child: _SidebarContent(
                      user: user,
                      items: items,
                      currentRoute: currentRoute,
                      onNavigate: (r) => context.go(r),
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

class _SidebarContent extends StatelessWidget {
  const _SidebarContent({
    required this.user,
    required this.items,
    required this.currentRoute,
    required this.onNavigate,
  });

  final AuthUser? user;
  final List<NavDestination> items;
  final String currentRoute;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        border: Border(
          right: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [VeayosColors.headerBlueDeep, VeayosColors.sidebarBlue],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user?.role.label ?? 'Clinic Staff',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  user?.clinicId ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(8),
              children: items.map((item) {
                final selected = item.route == currentRoute;
                return ListTile(
                  selected: selected,
                  selectedTileColor: VeayosColors.sidebarBlue,
                  selectedColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  leading: Icon(item.icon),
                  title: Text(
                    item.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: () => onNavigate(item.route),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
