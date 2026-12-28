// File: lib/main.dart
// Purpose: Application entry point for VEAYOS Derma ClinicalOS. Configures Amplify
// Gen 2, Riverpod ProviderScope, 15-minute idle auto-logout, theme, and go_router.
// Used by: Flutter runtime on Android, iOS, Windows, and macOS.
// Security note: Never logs credentials or PHI; shows a clean startup error if
// amplify_outputs.json is missing.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/config/amplify_config.dart';
import 'core/config/app_flavor.dart';
import 'core/router/app_router.dart';
import 'core/session/idle_logout_wrapper.dart';
import 'core/theme/app_theme.dart';

/// App entry point. Initializes Amplify Gen 2 before launching the UI.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? startupError;
  try {
    await configureAmplify();
  } catch (e) {
    startupError = 'Could not initialize AWS Amplify backend configuration.';
  }
  runApp(ProviderScope(child: VeayosDermaApp(startupError: startupError)));
}

/// Root widget configuring light/dark theme, 15-min idle logout, and go_router.
class VeayosDermaApp extends ConsumerWidget {
  const VeayosDermaApp({super.key, this.startupError});
  final String? startupError;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final lightTheme = buildVeayosTheme(Brightness.light);
    final darkTheme = buildVeayosTheme(Brightness.dark);

    if (startupError != null) {
      return MaterialApp(
        title: AppConfig.flavor.appTitle,
        theme: lightTheme,
        darkTheme: darkTheme,
        themeMode: themeMode,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(startupError!, textAlign: TextAlign.center),
            ),
          ),
        ),
      );
    }

    final router = ref.watch(appRouterProvider);
    return IdleLogoutWrapper(
      child: MaterialApp.router(
        title: AppConfig.flavor.appTitle,
        debugShowCheckedModeBanner: false,
        theme: lightTheme,
        darkTheme: darkTheme,
        themeMode: themeMode,
        routerConfig: router,
      ),
    );
  }
}
