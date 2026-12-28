// File: lib/features/auth/presentation/lockout_pages.dart
// Purpose: Dedicated AccountSuspendedPage and NotRegisteredPage lockout screens
// when a staff account is suspended by Platform Admin or lacks a clinic role.
// Used by: lib/core/router/app_router.dart.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import 'auth_controller.dart';

/// Shown when a clinic or staff account has been suspended by VEAYOS Admin.
class AccountSuspendedPage extends ConsumerWidget {
  const AccountSuspendedPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _LockoutScaffold(
      icon: Icons.block_outlined,
      iconColor: VeayosColors.kpiCoral,
      title: 'Clinic account suspended',
      message:
          'Your clinic workspace access has been temporarily suspended by VEAYOS Administration. Please contact VEAYOS Support to restore access.',
      onBackToLogin: () => ref.read(authControllerProvider.notifier).signOut(),
    );
  }
}

/// Shown when a Cognito user is authenticated but not assigned to a clinic role.
class NotRegisteredPage extends ConsumerWidget {
  const NotRegisteredPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _LockoutScaffold(
      icon: Icons.person_off_outlined,
      iconColor: Colors.amber.shade700,
      title: 'Account not registered to a clinic',
      message:
          'Your login is not linked to an active VEAYOS Derma clinic or role. Ask your clinic Doctor or VEAYOS Admin to onboard your account.',
      onBackToLogin: () => ref.read(authControllerProvider.notifier).signOut(),
    );
  }
}

class _LockoutScaffold extends StatelessWidget {
  const _LockoutScaffold({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.message,
    required this.onBackToLogin,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final VoidCallback onBackToLogin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: iconColor.withValues(alpha: 0.14),
                    child: Icon(icon, color: iconColor, size: 30),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: onBackToLogin,
                      icon: const Icon(Icons.logout),
                      label: const Text('Back to sign in'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
