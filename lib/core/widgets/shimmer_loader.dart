// File: lib/core/widgets/shimmer_loader.dart
// Purpose: Animated skeleton shimmer placeholders (ShimmerBox, ShimmerList, ShimmerCard)
// used ONLY during first-time loading, respecting MediaQuery.disableAnimationsOf.
// Used by: state_views.dart and feature pages.
// Security note: Pure UI placeholder; contains no data.

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// A rectangular shimmer placeholder box. Falls back to static fill under reduced motion.
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.borderRadius = 8,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      _ctrl?.dispose();
      _ctrl = null;
    } else {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1200),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark
        ? VeayosColors.darkSurfaceMuted
        : VeayosColors.lightBorder.withValues(alpha: 0.65);
    final highlight = isDark
        ? VeayosColors.darkShimmerHighlight
        : VeayosColors.lightSurface;

    if (_ctrl == null) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _ctrl!,
      builder: (_, __) {
        final t = _ctrl!.value * 2 - 1; // -1 to +1 sweep
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment(t - 0.6, 0),
              end: Alignment(t + 0.6, 0),
              colors: [base, highlight, base],
            ),
          ),
        );
      },
    );
  }
}

/// Skeleton card placeholder for first-time card loads.
class ShimmerCard extends StatelessWidget {
  const ShimmerCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShimmerBox(width: 120, height: 12),
            SizedBox(height: 10),
            ShimmerBox(width: 220, height: 18),
            SizedBox(height: 14),
            ShimmerBox(height: 14),
            SizedBox(height: 8),
            ShimmerBox(width: 180, height: 14),
          ],
        ),
      ),
    );
  }
}

/// Skeleton list placeholder for first-time list loads.
class ShimmerList extends StatelessWidget {
  const ShimmerList({super.key, this.itemCount = 4});
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (int i = 0; i < itemCount; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          const ShimmerCard(),
        ],
      ],
    );
  }
}
