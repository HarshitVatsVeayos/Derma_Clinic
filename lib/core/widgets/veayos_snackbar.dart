// File: lib/core/widgets/veayos_snackbar.dart
// Purpose: Floating rounded snackbar matching design/dental/ with leading status
// icon (success, error, info) and high-contrast white text.
// Used by: Feature screens.
// Security note: Never pass PHI, tokens, or raw URLs to snackbars.

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Semantic type for [VeayosSnackBar].
enum SnackBarTone { info, success, error }

/// Displays a floating dental-styled snackbar with a leading status icon.
class VeayosSnackBar {
  VeayosSnackBar._();

  static void show(
    BuildContext context,
    String message, {
    SnackBarTone tone = SnackBarTone.info,
  }) {
    final (icon, color) = switch (tone) {
      SnackBarTone.success => (
        Icons.check_circle,
        VeayosColors.brandTealBright,
      ),
      SnackBarTone.error => (Icons.error_outline, VeayosColors.kpiCoral),
      SnackBarTone.info => (Icons.info_outline, VeayosColors.kpiCyanDark),
    };

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: VeayosColors.darkSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: VeayosColors.darkBorder),
          ),
          content: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: VeayosColors.darkText,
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
