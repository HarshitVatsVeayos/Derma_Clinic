// File: lib/features/auth/presentation/login_page.dart
// Purpose: Clinic sign-in screen matching design/reference.html (#login) with
// VEAYOS logo, blue-teal showcase pane, email + password form, forced first-login
// password change, theme toggle, offline banner, and clear error messages.
// Used by: lib/core/router/app_router.dart when unauthenticated.
// Security note: Never displays a role dropdown; Cognito determines the user's role.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/connectivity_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_download_dialog.dart';
import '../../../core/widgets/state_views.dart';
import '../domain/auth_user.dart';
import 'auth_controller.dart';

/// Login page for Cognito email + password and first-login password change.
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) maybeShowWebDownloadPopup(context);
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isOnline = ref.watch(isOnlineProvider).valueOrNull ?? true;
    final wide = MediaQuery.sizeOf(context).width >= 860;
    final isLoading = auth.status == AuthStatus.loading;
    final needsNewPass = auth.status == AuthStatus.newPasswordRequired;

    final authCard = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'CLINIC ACCESS',
                style: TextStyle(
                  color: VeayosColors.brandTeal,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                needsNewPass
                    ? 'Set your new password'
                    : 'Sign in to your clinic',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                needsNewPass
                    ? 'First-login security check: choose a strong password (12+ chars).'
                    : 'Enter your registered clinic email and password.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              if (auth.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: VeayosColors.kpiCoral.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: VeayosColors.kpiCoral),
                  ),
                  child: Text(
                    auth.errorMessage!,
                    style: const TextStyle(
                      color: VeayosColors.kpiCoral,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (!needsNewPass) ...[
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Staff email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: isLoading || !isOnline
                      ? null
                      : () => ref
                            .read(authControllerProvider.notifier)
                            .signIn(
                              email: _emailCtrl.text,
                              password: _passwordCtrl.text,
                            ),
                  child: isLoading
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Sign in'),
                ),
              ] else ...[
                TextField(
                  controller: _newPassCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New password (12+ chars)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmPassCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm new password',
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: isLoading || !isOnline
                      ? null
                      : () => ref
                            .read(authControllerProvider.notifier)
                            .completeNewPassword(
                              newPassword: _newPassCtrl.text,
                              confirmPassword: _confirmPassCtrl.text,
                            ),
                  child: isLoading
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Set new password and sign in'),
                ),
              ],
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => showAppDownloadDialog(context),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text(
                  'Download App (Windows • macOS • Android • iOS)',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      body: Column(
        children: [
          if (!isOnline) const OfflineBanner(),
          Expanded(
            child: Stack(
              children: [
                if (wide)
                  Row(
                    children: [
                      Expanded(child: _ShowcasePane()),
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: authCard,
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Image.asset(
                              'design/veayos-logo.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(height: 16),
                          authCard,
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  top: 16,
                  right: 16,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        ref.read(themeModeProvider.notifier).toggle(),
                    icon: Icon(
                      themeMode == ThemeMode.dark
                          ? Icons.light_mode
                          : Icons.dark_mode,
                    ),
                    label: Text(themeMode == ThemeMode.dark ? 'Light' : 'Dark'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShowcasePane extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VeayosColors.headerBlueDeep,
            VeayosColors.sidebarBlue,
            VeayosColors.brandTeal,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Image.asset(
                  'design/veayos-logo.png',
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.24),
                  ),
                ),
                child: const Text(
                  'VEAYOS DERMA CLINICALOS',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Precision Dermatology,\nFrom Intake to Follow-up',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  height: 1.18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 12),
              Text(
                'One clinical workspace for lesion mapping, consent-gated photography, billing, and A4 prescriptions.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14.5,
                  height: 1.45,
                ),
              ),
              SizedBox(height: 24),
              _ShowcaseFeatureTile(
                icon: Icons.accessibility_new_outlined,
                title: '8-Mode Skin Atlas & Lesion Tracking',
                subtitle:
                    'Front, back, face, scalp, palms, nails & child maps with persistent lesion IDs.',
              ),
              SizedBox(height: 12),
              _ShowcaseFeatureTile(
                icon: Icons.photo_camera_back_outlined,
                title: 'Consent-Gated Clinical Photos',
                subtitle:
                    'EXIF-stripped Before/After comparisons linked directly to visits and lesions.',
              ),
              SizedBox(height: 12),
              _ShowcaseFeatureTile(
                icon: Icons.receipt_long_outlined,
                title: 'Clinic-Isolated Billing & A4 Print',
                subtitle:
                    'GST-ready invoices, immutable Rx versions & clinic letterhead approval.',
              ),
            ],
          ),
          Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 16,
                color: Colors.white.withValues(alpha: 0.78),
              ),
              const SizedBox(width: 8),
              Text(
                'Role-isolated workspace  •  Encrypted clinic records',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShowcaseFeatureTile extends StatelessWidget {
  const _ShowcaseFeatureTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: VeayosColors.brandTealBright.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: VeayosColors.brandTealBright, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
