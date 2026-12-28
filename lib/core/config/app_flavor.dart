// File: lib/core/config/app_flavor.dart
// Purpose: Build flavor configuration (dev / demo / prod) and release-only gate
// `kAllowDevTools` so dev tools/seeders are stripped from release builds.
// Used by: lib/main.dart, app_router.dart, and flavor tests.
// Security note: Holds no secrets; flavor is selected at compile time via --dart-define.

import 'package:flutter/foundation.dart';

/// Supported deployment flavors matching Android/Web/Desktop build targets.
enum AppFlavor {
  dev('dev', 'VEAYOS Derma (Dev)'),
  demo('demo', 'VEAYOS Derma (Demo)'),
  prod('prod', 'VEAYOS Derma ClinicalOS');

  const AppFlavor(this.nameKey, this.appTitle);
  final String nameKey;
  final String appTitle;

  static AppFlavor fromString(String? raw) {
    for (final f in AppFlavor.values) {
      if (f.nameKey == raw?.toLowerCase()) return f;
    }
    return AppFlavor.dev;
  }
}

/// True ONLY in debug builds when `--dart-define=SHOW_DEV_TOOLS=true` is passed.
/// Guaranteed false in release builds (`kReleaseMode`).
const bool kAllowDevTools =
    kDebugMode && bool.fromEnvironment('SHOW_DEV_TOOLS', defaultValue: false);

/// Compile-time active flavor (`--dart-define=APP_FLAVOR=dev|demo|prod`).
const String _rawFlavor = String.fromEnvironment(
  'APP_FLAVOR',
  defaultValue: 'dev',
);

/// Global immutable flavor configuration.
class AppConfig {
  AppConfig._();

  static final AppFlavor flavor = AppFlavor.fromString(_rawFlavor);
  static bool get isProd => flavor == AppFlavor.prod;
  static bool get allowDevTools => kAllowDevTools && !isProd;
}
