// File: lib/features/auth/domain/auth_user.dart
// Purpose: Defines StaffRole enum, AuthUser domain entity, and AppAuthState
// representing the Cognito-authenticated clinic staff member.
// Used by: auth_repository.dart, auth_controller.dart, app_router.dart, and VeayosShell.
// Security note: Role and clinicId come exclusively from Cognito JWT claims.

/// Staff roles enforced by Cognito groups and server resolvers.
enum StaffRole {
  doctor('Doctor'),
  reception('Reception'),
  assistant('Assistant'),
  billing('Billing'),
  admin('Admin');

  const StaffRole(this.label);

  /// Human-readable role name matching Cognito group names.
  final String label;

  /// Parses a Cognito group string into a [StaffRole], or returns null if unknown.
  static StaffRole? fromGroup(String group) {
    for (final role in StaffRole.values) {
      if (role.label == group) return role;
    }
    return null;
  }
}

/// Authenticated staff identity extracted from the Cognito session.
class AuthUser {
  const AuthUser({
    required this.sub,
    required this.clinicId,
    required this.role,
    required this.email,
    this.displayName = '',
  });

  final String sub;
  final String clinicId;
  final StaffRole role;
  final String email;
  final String displayName;

  /// Human-readable staff name (never exposes raw Cognito UUID).
  String get readableName {
    if (displayName.trim().isNotEmpty) return displayName.trim();
    if (email.contains('@')) return email.split('@').first;
    return role.label;
  }
}

/// Authentication state machine for the app.
enum AuthStatus {
  initial,
  unauthenticated,
  loading,
  newPasswordRequired,
  authenticated,
  suspended,
  notRegistered,
  error,
}

/// Immutable state held by [AuthController].
class AppAuthState {
  const AppAuthState({required this.status, this.user, this.errorMessage});

  final AuthStatus status;
  final AuthUser? user;
  final String? errorMessage;

  /// Convenience copy helper for state transitions.
  AppAuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AppAuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
