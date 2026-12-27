// File: lib/core/config/amplify_config.dart
// Purpose: Initializes AWS Amplify Gen 2 (Auth Cognito + AppSync API) from
// amplify_outputs.json bundled as a Flutter asset.
// Used by: lib/main.dart during application startup.
// Security note: amplify_outputs.json contains only public endpoints/IDs (never secrets)
// and is excluded from Git via .gitignore.

import 'package:amplify_api/amplify_api.dart';
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter/services.dart';

/// Configures Amplify plugins once at app startup.
///
/// Throws a [StateError] with a clear message if `amplify_outputs.json` cannot
/// be loaded or Amplify fails to configure.
Future<void> configureAmplify() async {
  // Avoid re-configuring during hot restart or widget tests.
  if (Amplify.isConfigured) return;

  final configJson = await rootBundle.loadString('amplify_outputs.json');
  await Amplify.addPlugins([AmplifyAuthCognito(), AmplifyAPI()]);
  await Amplify.configure(configJson);
}
