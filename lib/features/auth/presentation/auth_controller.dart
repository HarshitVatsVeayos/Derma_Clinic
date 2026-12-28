// File: lib/features/auth/presentation/auth_controller.dart
// Purpose: Riverpod StateNotifier managing authentication state, forced first-login
// password change, clear error messages, and sign-out (manual or idle).
// Used by: login_page.dart, app_router.dart, idle_logout_wrapper.dart, and VeayosShell.
// Security note: Maps Cognito exceptions to safe user messages without leaking secrets.

import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/auth_repository.dart';
import '../domain/auth_user.dart';

/// Provides the singleton [AuthRepository].
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(),
);

/// Controls [AppAuthState] across the application.
class AuthController extends StateNotifier<AppAuthState> {
  AuthController(this._repo)
    : super(const AppAuthState(status: AuthStatus.initial)) {
    restoreSession();
  }

  final AuthRepository _repo;

  /// Checks Cognito on startup to restore an existing signed-in session.
  Future<void> restoreSession() async {
    try {
      final user = await _repo.getCurrentUser();
      if (user == null) {
        state = const AppAuthState(status: AuthStatus.unauthenticated);
      } else {
        state = AppAuthState(status: AuthStatus.authenticated, user: user);
      }
    } catch (_) {
      state = const AppAuthState(status: AuthStatus.unauthenticated);
    }
  }

  /// Signs in with [email] and [password], handling first-login password change.
  Future<void> signIn({required String email, required String password}) async {
    if (email.trim().isEmpty || password.isEmpty) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Please enter both your email and password.',
      );
      return;
    }

    state = state.copyWith(status: AuthStatus.loading, clearError: true);
    try {
      final outcome = await _repo.signIn(email: email, password: password);
      if (outcome == SignInOutcome.newPasswordRequired) {
        state = state.copyWith(
          status: AuthStatus.newPasswordRequired,
          clearError: true,
        );
        return;
      }

      final user = await _repo.getCurrentUser();
      if (user == null) {
        state = const AppAuthState(
          status: AuthStatus.notRegistered,
          errorMessage: 'Account is not registered to a clinic workspace.',
        );
        return;
      }
      state = AppAuthState(status: AuthStatus.authenticated, user: user);
    } on AuthException catch (e) {
      if (_isDisabledAccountError(e)) {
        state = const AppAuthState(
          status: AuthStatus.suspended,
          errorMessage: 'Your clinic account has been suspended.',
        );
        return;
      }
      state = AppAuthState(
        status: AuthStatus.error,
        errorMessage: _mapAuthError(e),
      );
    } catch (e) {
      state = AppAuthState(
        status: AuthStatus.error,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  /// Completes the forced first-login password change challenge.
  Future<void> completeNewPassword({
    required String newPassword,
    required String confirmPassword,
  }) async {
    if (newPassword.length < 12) {
      state = state.copyWith(
        status: AuthStatus.newPasswordRequired,
        errorMessage:
            'Password must be at least 12 characters with upper, lower, number, and symbol.',
      );
      return;
    }
    if (newPassword != confirmPassword) {
      state = state.copyWith(
        status: AuthStatus.newPasswordRequired,
        errorMessage: 'Passwords do not match.',
      );
      return;
    }

    state = state.copyWith(status: AuthStatus.loading, clearError: true);
    try {
      await _repo.confirmNewPassword(newPassword);
      final user = await _repo.getCurrentUser();
      if (user == null) {
        state = const AppAuthState(
          status: AuthStatus.error,
          errorMessage: 'Signed in, but failed to load clinic profile.',
        );
        return;
      }
      state = AppAuthState(status: AuthStatus.authenticated, user: user);
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.newPasswordRequired,
        errorMessage: _mapAuthError(e),
      );
    } catch (_) {
      state = state.copyWith(
        status: AuthStatus.newPasswordRequired,
        errorMessage:
            'Could not update password. Ensure it meets complexity rules.',
      );
    }
  }

  /// Signs out manually or automatically after 15 minutes of inactivity.
  Future<void> signOut({String? reason}) async {
    try {
      await _repo.signOut();
    } finally {
      state = AppAuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: reason,
      );
    }
  }

  bool _isDisabledAccountError(AuthException e) {
    final msg = e.message.toLowerCase();
    return msg.contains('user is disabled') || msg.contains('suspended');
  }

  /// Maps Cognito [AuthException] subclasses into clear, non-technical error messages.
  String _mapAuthError(AuthException e) {
    if (e is InvalidPasswordException) {
      return 'Password does not meet complexity rules (12+ chars, upper, lower, number, symbol).';
    }
    if (e is UserNotFoundException || e is NotAuthorizedServiceException) {
      return 'Incorrect email or password.';
    }
    if (e is NetworkException) {
      return 'Network unavailable. Check your internet connection and retry.';
    }
    if (e is LimitExceededException) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    return e.message;
  }
}

/// Riverpod provider for [AuthController].
final authControllerProvider =
    StateNotifierProvider<AuthController, AppAuthState>(
      (ref) => AuthController(ref.watch(authRepositoryProvider)),
    );
