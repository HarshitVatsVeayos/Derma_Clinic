// File: lib/core/widgets/veayos_snackbar.dart
// Purpose: Centralized themed snackbars (success, error, info) using VeayosColors
// tokens with WCAG-compliant contrast in both light and dark modes.
// Used by: Feature screens across lib/features/*/presentation/*.dart.
// Security note: Callers must pass user-safe messages without PHI or secrets.

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Displays consistent, high-contrast snackbars across all screens.
class VeayosSnackBar {
  VeayosSnackBar._();

  static void showSuccess(BuildContext context, String message) {
    _show(context, message, VeayosColors.kpiGreen, Icons.check_circle_outline);
  }

  static void showError(BuildContext context, String message) {
    _show(context, message, VeayosColors.kpiCoral, Icons.error_outline);
  }

  static void showInfo(BuildContext context, String message) {
    _show(context, message, VeayosColors.headerBlue, Icons.info_outline);
  }

  static void _show(
    BuildContext context,
    String message,
    Color bg,
    IconData icon,
  ) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: bg,
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
