// File: lib/core/theme/app_theme.dart
// Purpose: Defines VEAYOS Derma ClinicalOS light and dark themes matching
// design/dental/ and design/reference.html, with System/Light/Dark persistence
// and WCAG AA (>=4.5:1) contrast tokens.
// Used by: lib/main.dart, lib/core/widgets/*.dart, and feature screens.
// Security note: Stores only UI theme preference ('system', 'light', 'dark'); no PHI.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Brand and status color tokens from design/dental/ and design/reference.html.
class VeayosColors {
  VeayosColors._();

  static const Color headerBlue = Color(0xFF0A66C2);
  static const Color headerBlueDeep = Color(0xFF074C94);
  static const Color sidebarBlue = Color(0xFF0B68B8);
  static const Color sidebarNavy = Color(0xFF0A2E52);
  static const Color brandTeal = Color(0xFF0E9F8E);
  static const Color brandTealBright = Color(0xFF2DD4BF);
  static const Color brandTealDeep = Color(0xFF0B6E62);

  static const Color kpiGreen = Color(0xFF2A6927);
  static const Color kpiGreenDark = Color(0xFF4DB848);
  static const Color kpiCyan = Color(0xFF0B607D);
  static const Color kpiCyanDark = Color(0xFF1BB3E6);
  static const Color kpiPurple = Color(0xFF783FD6);
  static const Color kpiCoral = Color(0xFFDF4B59);

  static const Color lightCanvas = Color(0xFFF1F5F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceMuted = Color(0xFFF8FAFC);
  static const Color lightText = Color(0xFF0F2744);
  static const Color lightTextMuted = Color(0xFF475569);
  static const Color lightBorder = Color(0xFFE2E8F0);

  static const Color darkCanvas = Color(0xFF081220);
  static const Color darkSurface = Color(0xFF0F1D32);
  static const Color darkSidebar = Color(0xFF0B172A);
  static const Color darkSurfaceMuted = Color(0xFF162742);
  static const Color darkText = Color(0xFFEDF4FC);
  static const Color darkTextMuted = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0xFF1F3554);
  static const Color darkShimmerHighlight = Color(0xFF243B5E);

  /// Returns high-contrast teal for small text / eyebrows on the current brightness.
  static Color accentText(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? brandTealBright
        : brandTealDeep;
  }

  /// Computes WCAG 2.1 contrast ratio between [fg] and [bg] (for unit tests).
  static double contrastRatio(Color fg, Color bg) {
    double linearize(double c) => c <= 0.03928
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    double lum(Color col) =>
        0.2126 * linearize(col.r) +
        0.7152 * linearize(col.g) +
        0.0722 * linearize(col.b);
    final l1 = lum(fg);
    final l2 = lum(bg);
    return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
  }
}

/// Builds the light or dark Material 3 [ThemeData] matching design/dental/.
ThemeData buildVeayosTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final primaryBtnBg = isDark
      ? VeayosColors.brandTealBright
      : VeayosColors.headerBlue;
  final primaryBtnFg = isDark ? VeayosColors.darkCanvas : Colors.white;
  final surface = isDark ? VeayosColors.darkSurface : VeayosColors.lightSurface;
  final text = isDark ? VeayosColors.darkText : VeayosColors.lightText;
  final muted = isDark
      ? VeayosColors.darkTextMuted
      : VeayosColors.lightTextMuted;
  final border = isDark ? VeayosColors.darkBorder : VeayosColors.lightBorder;

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: primaryBtnBg,
    onPrimary: primaryBtnFg,
    secondary: isDark
        ? VeayosColors.brandTealBright
        : VeayosColors.brandTealDeep,
    onSecondary: isDark ? VeayosColors.darkCanvas : Colors.white,
    error: VeayosColors.kpiCoral,
    onError: Colors.white,
    surface: surface,
    onSurface: text,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: isDark
        ? VeayosColors.darkCanvas
        : VeayosColors.lightCanvas,
    textTheme: ThemeData(
      brightness: brightness,
    ).textTheme.apply(bodyColor: text, displayColor: text),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      labelStyle: TextStyle(color: muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: border),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: primaryBtnFg,
        minimumSize: const Size(0, 42),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        side: BorderSide(color: border),
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: isDark
            ? VeayosColors.brandTealBright
            : VeayosColors.headerBlue,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
  );
}

/// Manages the persisted [ThemeMode] (System / Light / Dark) across restarts.
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  static const _prefKey = 'veayos-color-scheme';

  /// Creates the notifier and immediately loads the saved theme preference.
  ThemeModeNotifier() : super(ThemeMode.system) {
    _loadSaved();
  }

  /// Loads the saved theme ('system', 'light', or 'dark') from [SharedPreferences].
  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved == 'light') {
      state = ThemeMode.light;
    } else if (saved == 'dark') {
      state = ThemeMode.dark;
    } else if (saved == 'system') {
      state = ThemeMode.system;
    }
  }

  /// Sets [mode] explicitly and persists it to [SharedPreferences].
  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    final label = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_prefKey, label);
  }

  /// Cycles System -> Light -> Dark -> System and persists the choice.
  Future<void> toggle() async {
    final next = switch (state) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    await setMode(next);
  }
}

/// Riverpod provider exposing the current [ThemeMode] and toggle action.
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(),
);
