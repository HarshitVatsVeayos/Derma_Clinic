// File: lib/features/consultation/presentation/atlas_skin_realism.dart
// Purpose: Realistic clinical skin rendering helpers — 3D directional lighting,
// warm subsurface scattering gradients, visible pores, fine body hair, freckles,
// subtle blemishes, natural flexion creases, and goosebumps clipped to skin paths.
// Used by: atlas_body_painters.dart and atlas_painters.dart.
// Security note: Pure deterministic rendering; no PHI or network calls.

import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Paints a soft clinical studio backdrop and subtle ambient shadow.
void paintClinicalEnvironment(Canvas canvas, Size size) {
  final bgRect = Offset.zero & size;
  final bg = Paint()
    ..shader = RadialGradient(
      center: const Alignment(0, -0.2),
      radius: 0.95,
      colors: [
        const Color(0xFF94A3B8).withValues(alpha: 0.10),
        Colors.transparent,
      ],
    ).createShader(bgRect);
  canvas.drawRect(bgRect, bg);
}

/// Builds a 3D studio-lit skin shader with warm subsurface scattering at shadow edges.
Paint createSubsurfaceSkinPaint(Rect bounds, Color base) {
  final highlight = Color.lerp(base, Colors.white, 0.24)!;
  final sssMid = Color.lerp(base, const Color(0xFFD9644A), 0.14)!;
  final shadow = Color.lerp(base, const Color(0xFF3E1E14), 0.34)!;

  return Paint()
    ..shader = RadialGradient(
      center: const Alignment(-0.32, -0.42),
      radius: 1.05,
      colors: [highlight, base, sssMid, shadow],
      stops: const [0.0, 0.45, 0.78, 1.0],
    ).createShader(bounds);
}

/// Paints deterministic micro-skin details (pores, freckles, blemishes, fine hair,
/// and goosebumps) clipped strictly inside [clipPath].
void paintSkinMicroDetails(
  Canvas canvas,
  Path clipPath,
  Rect bounds,
  Color baseSkin, {
  int seed = 42,
  bool pores = true,
  bool freckles = true,
  bool hair = true,
  bool goosebumps = true,
}) {
  canvas.save();
  canvas.clipPath(clipPath);
  final rng = math.Random(seed);

  // 1. Visible skin pores (micro-follicular stippling)
  if (pores) {
    final porePaint = Paint()
      ..color = Color.lerp(
        baseSkin,
        const Color(0xFF2B160E),
        0.26,
      )!.withValues(alpha: 0.22);
    for (int i = 0; i < 160; i++) {
      final x = bounds.left + rng.nextDouble() * bounds.width;
      final y = bounds.top + rng.nextDouble() * bounds.height;
      canvas.drawCircle(
        Offset(x, y),
        0.45 + rng.nextDouble() * 0.45,
        porePaint,
      );
    }
  }

  // 2. Subtle freckles & natural skin blemishes
  if (freckles) {
    final frecklePaint = Paint()
      ..color = Color.lerp(
        baseSkin,
        const Color(0xFF5A2C18),
        0.48,
      )!.withValues(alpha: 0.28);
    for (int i = 0; i < 28; i++) {
      final x = bounds.left + rng.nextDouble() * bounds.width;
      final y = bounds.top + rng.nextDouble() * bounds.height;
      canvas.drawCircle(
        Offset(x, y),
        0.7 + rng.nextDouble() * 1.1,
        frecklePaint,
      );
    }
  }

  // 3. Subtle goosebumps (micro-highlight + tiny shadow arc)
  if (goosebumps) {
    final bumpHi = Paint()..color = Colors.white.withValues(alpha: 0.16);
    final bumpSh = Paint()
      ..color = const Color(0xFF3E1E14).withValues(alpha: 0.14);
    for (int i = 0; i < 45; i++) {
      final x = bounds.left + rng.nextDouble() * bounds.width;
      final y = bounds.top + rng.nextDouble() * bounds.height;
      canvas.drawCircle(Offset(x + 0.3, y + 0.4), 0.65, bumpSh);
      canvas.drawCircle(Offset(x, y), 0.55, bumpHi);
    }
  }

  // 4. Fine vellus/body hair strokes
  if (hair) {
    final hairPaint = Paint()
      ..color = const Color(0xFF2B1B14).withValues(alpha: 0.20)
      ..strokeWidth = 0.55
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (int i = 0; i < 55; i++) {
      final x = bounds.left + rng.nextDouble() * bounds.width;
      final y = bounds.top + rng.nextDouble() * bounds.height;
      final dx = (rng.nextDouble() - 0.5) * 2.2;
      final dy = 2.0 + rng.nextDouble() * 2.4;
      canvas.drawLine(Offset(x, y), Offset(x + dx, y + dy), hairPaint);
    }
  }

  canvas.restore();
}

/// Draws a soft anatomical skin crease (e.g. elbow, knee, neck, palm).
void drawSkinCrease(Canvas canvas, Offset a, Offset b, {double curve = 0}) {
  final creasePaint = Paint()
    ..color = const Color(0xFF4A2516).withValues(alpha: 0.28)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.9
    ..strokeCap = StrokeCap.round;
  final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + curve);
  final path = Path()
    ..moveTo(a.dx, a.dy)
    ..quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);
  canvas.drawPath(path, creasePaint);
}
