// File: lib/core/widgets/veayos_chip.dart
// Purpose: High-contrast status/section pill widget matching design/dental/.
// Used by: Feature screens and consultation section chips.
// Security note: Pure UI widget.

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Pill-shaped status or section chip with WCAG AA readable text on both themes.
class VeayosChip extends StatelessWidget {
  const VeayosChip({
    super.key,
    required this.label,
    this.checked = false,
    this.isError = false,
    this.onTap,
  });

  final String label;
  final bool checked;
  final bool isError;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isError
        ? VeayosColors.kpiCoral
        : (isDark ? VeayosColors.brandTealBright : VeayosColors.brandTealDeep);
    final bg = checked || isError
        ? accent.withValues(alpha: 0.14)
        : (isDark
              ? VeayosColors.darkSurfaceMuted
              : VeayosColors.lightSurfaceMuted);
    final border = checked || isError
        ? accent.withValues(alpha: 0.45)
        : (isDark ? VeayosColors.darkBorder : VeayosColors.lightBorder);
    final textColor = isError
        ? (isDark ? VeayosColors.kpiCoral : const Color(0xFFA61D2A))
        : (checked
              ? accent
              : (isDark ? VeayosColors.darkText : VeayosColors.lightText));

    final content = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 160),
      curve: Curves.easeInOut,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (checked) ...[
            Icon(Icons.check_circle, size: 15, color: accent),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: content,
    );
  }
}
