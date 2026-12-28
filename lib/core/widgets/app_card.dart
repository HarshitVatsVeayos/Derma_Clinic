// File: lib/core/widgets/app_card.dart
// Purpose: Dental-inspired surface card with optional uppercase eyebrow, title,
// trailing badge, and 1px border token.
// Used by: Feature screens and consultation sections.
// Security note: Pure UI container.

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Standard VEAYOS card with optional [eyebrow], [title], and [trailing] widget.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    this.eyebrow,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final String? eyebrow;
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (eyebrow != null || title != null || trailing != null) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (eyebrow != null)
                          Text(
                            eyebrow!.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: VeayosColors.accentText(context),
                            ),
                          ),
                        if (title != null)
                          Text(
                            title!,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 12),
            ],
            child,
          ],
        ),
      ),
    );
  }
}
