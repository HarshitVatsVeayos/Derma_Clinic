// File: lib/core/widgets/white_paper_preview.dart
// Purpose: Forces printable prescriptions and bills to render on crisp white A4
// paper with dark ink typography even when the app is in Dark Mode.
// Used by: print_rx_page.dart and printable document previews.
// Security note: Pure presentation container; no PHI logging.

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// White-paper A4 preview container that stays light in both Light and Dark Mode.
class WhitePaperPreview extends StatelessWidget {
  const WhitePaperPreview({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final light = buildVeayosTheme(Brightness.light);
    return Theme(
      data: light,
      child: Material(
        color: Colors.white,
        elevation: 2,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: VeayosColors.lightBorder),
          ),
          padding: const EdgeInsets.all(20),
          child: DefaultTextStyle(
            style: light.textTheme.bodyMedium!.copyWith(
              color: VeayosColors.lightText,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
