// File: lib/features/doctor_settings/presentation/security_settings_page.dart
// Purpose: Doctor MY SETTINGS -> Login & Security screen for Cognito password
// updates and optional Authenticator TOTP MFA setup.
// Used by: app_router.dart (/my-settings/security).
// Security note: Never logs passwords, tokens, or TOTP shared secrets.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/doctor_settings_repository.dart';

/// Doctor Login & Security self-service page (password change + TOTP MFA).
class SecuritySettingsPage extends ConsumerStatefulWidget {
  const SecuritySettingsPage({super.key});

  @override
  ConsumerState<SecuritySettingsPage> createState() =>
      _SecuritySettingsPageState();
}

class _SecuritySettingsPageState extends ConsumerState<SecuritySettingsPage> {
  final _oldPass = TextEditingController();
  final _newPass = TextEditingController();
  final _totpCode = TextEditingController();

  String? _sharedSecret;
  bool _busy = false;

  @override
  void dispose() {
    _oldPass.dispose();
    _newPass.dispose();
    _totpCode.dispose();
    super.dispose();
  }

  String _maskEmail(String email) {
    final parts = email.split('@');
    if (parts.length != 2 || parts[0].length < 2) return email;
    final name = parts[0];
    return '${name.substring(0, 2)}***@${parts[1]}';
  }

  Future<void> _changePassword() async {
    if (_oldPass.text.isEmpty || _newPass.text.length < 12) {
      _msg('Enter current password and a new password (12+ characters).');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(doctorSettingsRepositoryProvider)
          .updatePassword(
            oldPassword: _oldPass.text,
            newPassword: _newPass.text,
          );
      _oldPass.clear();
      _newPass.clear();
      _msg('Password updated successfully.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startTotp() async {
    setState(() => _busy = true);
    try {
      final details = await ref
          .read(doctorSettingsRepositoryProvider)
          .setUpTotp();
      if (mounted) {
        setState(() => _sharedSecret = details.sharedSecret);
      }
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyTotp() async {
    final code = _totpCode.text.trim();
    if (code.length < 6) {
      _msg('Enter the 6-digit code from your Authenticator app.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(doctorSettingsRepositoryProvider).verifyTotp(code);
      _totpCode.clear();
      if (mounted) setState(() => _sharedSecret = null);
      _msg('Authenticator TOTP MFA enabled.');
    } catch (e) {
      _msg(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authControllerProvider).user?.email ?? '';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Login & Security',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text('Signed in as ${_maskEmail(email)} • 15-minute idle lock active'),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Change Password',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _oldPass,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Current password',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _newPass,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText:
                        'New password (12+ chars, upper/lower/num/symbol)',
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _busy ? null : _changePassword,
                  child: const Text('Update password'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Authenticator App MFA (TOTP)',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (_sharedSecret == null)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _startTotp,
                    icon: const Icon(Icons.security_outlined),
                    label: const Text('Set up Authenticator MFA'),
                  )
                else ...[
                  SelectableText('Setup key: $_sharedSecret'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _totpCode,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '6-digit verification code',
                    ),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _busy ? null : _verifyTotp,
                    child: const Text('Verify & Enable MFA'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
