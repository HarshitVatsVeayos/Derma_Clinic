// File: lib/features/auth/data/auth_repository.dart
// Purpose: Wraps AWS Amplify Auth (Cognito) for email/password sign-in,
// forced first-login password change, session/role extraction, and sign-out.
// Used by: lib/features/auth/presentation/auth_controller.dart.
// Security note:
// - Never hashes or stores passwords locally; Cognito handles all credentials.
// - Never logs emails, passwords, or JWT tokens.
// - Reads role (cognito:groups) and custom:clinicId strictly from the verified ID token.

import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import '../domain/auth_user.dart' as domain;

/// Result of a sign-in or password-change attempt.
enum SignInOutcome { signedIn, newPasswordRequired }

/// Repository isolating all Cognito authentication calls from UI code.
class AuthRepository {
  /// Checks if a valid Cognito session already exists and returns the [AuthUser],
  /// or null if the user is signed out.
  Future<domain.AuthUser?> getCurrentUser() async {
    try {
      final session = await Amplify.Auth.fetchAuthSession();
      if (!session.isSignedIn) return null;
      return _extractUserFromSession(session as CognitoAuthSession);
    } on AuthException {
      return null;
    }
  }

  /// Signs in with [email] and [password] via Cognito.
  ///
  /// Returns [SignInOutcome.newPasswordRequired] if Cognito challenges for a
  /// forced first-login password change.
  Future<SignInOutcome> signIn({
    required String email,
    required String password,
  }) async {
    final result = await Amplify.Auth.signIn(
      username: email.trim().toLowerCase(),
      password: password,
    );

    if (result.isSignedIn) {
      return SignInOutcome.signedIn;
    }

    if (result.nextStep.signInStep ==
        AuthSignInStep.confirmSignInWithNewPassword) {
      return SignInOutcome.newPasswordRequired;
    }

    throw const UnknownException(
      'Additional verification step is required. Contact your clinic administrator.',
    );
  }

  /// Completes Cognito's forced first-login password change challenge.
  Future<void> confirmNewPassword(String newPassword) async {
    final result = await Amplify.Auth.confirmSignIn(
      confirmationValue: newPassword,
    );
    if (!result.isSignedIn) {
      throw const UnknownException('Could not complete password change.');
    }
  }

  /// Signs the current user out of Cognito and clears local session tokens.
  Future<void> signOut() async {
    await Amplify.Auth.signOut();
  }

  /// Parses Cognito ID token claims to extract sub, role group, clinicId, and email.
  domain.AuthUser _extractUserFromSession(CognitoAuthSession session) {
    final tokens = session.userPoolTokensResult.value;
    final idClaims = tokens.idToken.claims;
    final claimsMap = idClaims.toJson();

    final sub = idClaims.subject ?? '';
    final email = (claimsMap['email'] as String?) ?? '';
    final displayName = (claimsMap['name'] as String?) ?? '';
    final rawGroups = (claimsMap['cognito:groups'] as List?) ?? const [];
    final groups = rawGroups.map((g) => g.toString()).toList();
    final clinicId = (claimsMap['custom:clinicId'] as String?) ?? '';

    domain.StaffRole? role;
    for (final g in groups) {
      role = domain.StaffRole.fromGroup(g);
      if (role != null) break;
    }

    if (sub.isEmpty || role == null) {
      throw const UnknownException(
        'Account has no valid clinic role assigned.',
      );
    }

    if (role != domain.StaffRole.admin && clinicId.isEmpty) {
      throw const UnknownException('Account is not assigned to any clinic.');
    }

    return domain.AuthUser(
      sub: sub,
      clinicId: clinicId.isEmpty ? 'PLATFORM' : clinicId,
      role: role,
      email: email,
      displayName: displayName,
    );
  }
}
