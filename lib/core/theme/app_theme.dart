// File: lib/core/theme/app_theme.dart
// Purpose: Defines VEAYOS Derma ClinicalOS light and dark themes matching
// design/reference.html, plus Riverpod state persisted in SharedPreferences.
// Used by: lib/main.dart, lib/core/widgets/state_views.dart, and login_page.dart.
// Security note: Stores only UI theme preference ('light' or 'dark'); no PHI or secrets.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Brand and status color tokens from design/reference.html.
class VeayosColors {
  VeayosColors._();

  static const Color headerBlue = Color(0xFF0A66C2);
  static const Color headerBlueDeep = Color(0xFF074C94);
  static const Color sidebarBlue = Color(0xFF0B68B8);
  static const Color sidebarNavy = Color(0xFF0A2E52);
  static const Color brandTeal = Color(0xFF0E9F8E);
  static const Color brandTealDeep = Color(0xFF0B6E62);

  static const Color kpiGreen = Color(0xFF4DB848);
  static const Color kpiCyan = Color(0xFF1BB3E6);
  static const Color kpiPurple = Color(0xFF783FD6);
  static const Color kpiCoral = Color(0xFFDF4B59);

  static const Color lightCanvas = Color(0xFFF1F5F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightText = Color(0xFF0F2744);
  static const Color lightBorder = Color(0xFFE2E8F0);

  static const Color darkCanvas = Color(0xFF081220);
  static const Color darkSurface = Color(0xFF0F1D32);
  static const Color darkText = Color(0xFFEDF4FC);
  static const Color darkBorder = Color(0xFF1F3554);
}

/// Builds the light or dark Material 3 [ThemeData] matching design/reference.html.
ThemeData buildVeayosTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: VeayosColors.headerBlue,
    onPrimary: Colors.white,
    secondary: VeayosColors.brandTeal,
    onSecondary: Colors.white,
    error: VeayosColors.kpiCoral,
    onError: Colors.white,
    surface: isDark ? VeayosColors.darkSurface : VeayosColors.lightSurface,
    onSurface: isDark ? VeayosColors.darkText : VeayosColors.lightText,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: isDark
        ? VeayosColors.darkCanvas
        : VeayosColors.lightCanvas,
    cardTheme: CardThemeData(
      color: isDark ? VeayosColors.darkSurface : VeayosColors.lightSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isDark ? VeayosColors.darkBorder : VeayosColors.lightBorder,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? VeayosColors.darkSurface : VeayosColors.lightSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: isDark ? VeayosColors.darkBorder : VeayosColors.lightBorder,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: VeayosColors.headerBlue,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 42),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}

/// Manages the persisted [ThemeMode] across app restarts.
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  static const _prefKey = 'veayos-color-scheme';

  /// Creates the notifier and immediately loads the saved theme preference.
  ThemeModeNotifier() : super(ThemeMode.dark) {
    _loadSaved();
  }

  /// Loads the saved theme ('light' or 'dark') from [SharedPreferences].
  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved == 'light') {
      state = ThemeMode.light;
    } else if (saved == 'dark') {
      state = ThemeMode.dark;
    }
  }

  /// Toggles between light and dark mode and persists the choice.
  Future<void> toggle() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, next == ThemeMode.dark ? 'dark' : 'light');
  }
}

/// Riverpod provider exposing the current [ThemeMode] and toggle action.
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(),
);
