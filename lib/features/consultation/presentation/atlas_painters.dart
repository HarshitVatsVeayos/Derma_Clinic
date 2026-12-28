// File: lib/features/consultation/presentation/atlas_painters.dart
// Purpose: Realistic CustomPainters for Scalp, Palms & Soles, and Nails
// dermatology atlas modes, plus unified ReferenceAtlasPainter for all 7 modes.
// Used by: body_map_widget.dart and atlas preview/tests.
// Security note: Pure presentation painters; no PHI or network access.

import 'package:flutter/material.dart';
import '../domain/lesion_pin_controller.dart';
import 'atlas_body_painters.dart';
import 'atlas_skin_realism.dart';

/// Unified painter supporting all 8 realistic dermatology atlas modes.
class ReferenceAtlasPainter extends CustomPainter {
  ReferenceAtlasPainter({required this.mode, required this.skinColor});

  final AtlasMode mode;
  final Color skinColor;

  @override
  void paint(Canvas canvas, Size size) {
    switch (mode) {
      case AtlasMode.front:
        paintAdultBody(canvas, size, 'front', skinColor);
      case AtlasMode.back:
        paintAdultBody(canvas, size, 'back', skinColor);
      case AtlasMode.face:
        paintFace(canvas, size, skinColor);
      case AtlasMode.childBody:
        paintChildBody(canvas, size, skinColor, side: 'front');
      case AtlasMode.childBack:
        paintChildBody(canvas, size, skinColor, side: 'back');
      case AtlasMode.scalp:
        _paintScalp(canvas, size);
      case AtlasMode.palmsSoles:
        _paintPalmsAndSoles(canvas, size);
      case AtlasMode.nails:
        _paintNails(canvas, size);
    }
  }

  void _paintScalp(Canvas canvas, Size size) {
    paintClinicalEnvironment(canvas, size);
    final stroke = Paint()
      ..color = const Color(0xFF542D1C).withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final guide = Paint()
      ..color = const Color(0xFF542D1C).withValues(alpha: 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    canvas.save();
    canvas.scale(size.width / 200, size.height / 240);
    canvas.drawPath(
      Path()
        ..moveTo(92, 22)
        ..lineTo(100, 10)
        ..lineTo(108, 22),
      stroke,
    );
    for (final cx in [24.0, 176.0]) {
      final ear = Rect.fromCenter(
        center: Offset(cx, 120),
        width: 16,
        height: 34,
      );
      canvas.drawOval(ear, createSubsurfaceSkinPaint(ear, skinColor));
      canvas.drawOval(ear, stroke);
    }
    final cranial = Rect.fromCenter(
      center: const Offset(100, 120),
      width: 140,
      height: 184,
    );
    final cranialPath = Path()..addOval(cranial);
    canvas.drawPath(cranialPath, createSubsurfaceSkinPaint(cranial, skinColor));
    paintSkinMicroDetails(
      canvas,
      cranialPath,
      cranial,
      skinColor,
      seed: 53,
      freckles: false,
      hair: true,
    );
    canvas.drawPath(cranialPath, stroke);
    canvas.drawLine(const Offset(100, 28), const Offset(100, 212), guide);
    canvas.drawLine(const Offset(30, 120), const Offset(170, 120), guide);
    canvas.drawCircle(const Offset(100, 115), 26, guide);
    canvas.restore();
  }

  void _paintPalmsAndSoles(Canvas canvas, Size size) {
    paintClinicalEnvironment(canvas, size);
    final stroke = Paint()
      ..color = const Color(0xFF542D1C).withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.save();
    canvas.scale(size.width / 240, size.height / 260);
    for (final cx in [65.0, 175.0]) {
      final isRight = cx > 120;
      final dir = isRight ? -1.0 : 1.0;
      final palmRect = Rect.fromCenter(
        center: Offset(cx, 82),
        width: 52,
        height: 58,
      );
      final palmPath = Path()
        ..addRRect(
          RRect.fromRectAndRadius(palmRect, const Radius.circular(18)),
        );
      canvas.drawPath(palmPath, createSubsurfaceSkinPaint(palmRect, skinColor));
      paintSkinMicroDetails(
        canvas,
        palmPath,
        palmRect,
        skinColor,
        seed: cx.toInt(),
        hair: false,
        goosebumps: false,
      );
      canvas.drawPath(palmPath, stroke);
      // Palmar flexion creases
      drawSkinCrease(
        canvas,
        Offset(cx - 18, 72),
        Offset(cx + 16, 76),
        curve: 4,
      );
      drawSkinCrease(
        canvas,
        Offset(cx - 14, 84),
        Offset(cx + 18, 90),
        curve: 3,
      );
      drawSkinCrease(
        canvas,
        Offset(cx + 6 * dir, 72),
        Offset(cx + 12 * dir, 102),
        curve: -5 * dir,
      );

      for (int f = 0; f < 4; f++) {
        final fx = cx - 18 + f * 12.0;
        final fh = f == 1 || f == 2 ? 34.0 : 27.0;
        final fRect = Rect.fromLTWH(fx - 4, 54 - fh, 8.5, fh + 6);
        final finger = Path()
          ..addRRect(RRect.fromRectAndRadius(fRect, const Radius.circular(4)));
        canvas.drawPath(finger, createSubsurfaceSkinPaint(fRect, skinColor));
        canvas.drawPath(finger, stroke);
        drawSkinCrease(
          canvas,
          Offset(fx - 3, 44 - fh * 0.4),
          Offset(fx + 3, 44 - fh * 0.4),
        );
      }
      final tRect = Rect.fromCenter(
        center: Offset(cx + 30 * dir, 86),
        width: 14,
        height: 28,
      );
      final thumb = Path()
        ..addRRect(RRect.fromRectAndRadius(tRect, const Radius.circular(6)));
      canvas.drawPath(thumb, createSubsurfaceSkinPaint(tRect, skinColor));
      canvas.drawPath(thumb, stroke);
    }

    for (final cx in [65.0, 175.0]) {
      final sole = Path()
        ..moveTo(cx - 22, 165)
        ..cubicTo(cx - 26, 138, cx + 26, 138, cx + 22, 165)
        ..cubicTo(cx + 20, 198, cx + 16, 224, cx + 12, 240)
        ..quadraticBezierTo(cx, 248, cx - 12, 240)
        ..cubicTo(cx - 16, 224, cx - 20, 198, cx - 22, 165)
        ..close();
      final sBounds = sole.getBounds();
      canvas.drawPath(sole, createSubsurfaceSkinPaint(sBounds, skinColor));
      paintSkinMicroDetails(
        canvas,
        sole,
        sBounds,
        skinColor,
        seed: cx.toInt() + 100,
        hair: false,
        goosebumps: false,
      );
      canvas.drawPath(sole, stroke);
      drawSkinCrease(
        canvas,
        Offset(cx - 14, 176),
        Offset(cx + 14, 176),
        curve: 4,
      );
      for (int t = 0; t < 5; t++) {
        final tx = cx - 16 + t * 8.0;
        final r = t == 0 || t == 4 ? 5.0 : 3.6;
        final tRect = Rect.fromCircle(center: Offset(tx, 142), radius: r);
        canvas.drawCircle(
          Offset(tx, 142),
          r,
          createSubsurfaceSkinPaint(tRect, skinColor),
        );
        canvas.drawCircle(Offset(tx, 142), r, stroke);
      }
    }
    canvas.restore();
  }

  void _paintNails(Canvas canvas, Size size) {
    paintClinicalEnvironment(canvas, size);
    final stroke = Paint()
      ..color = const Color(0xFF542D1C).withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.save();
    canvas.scale(size.width / 240, size.height / 240);
    for (int row = 0; row < 2; row++) {
      final cy = row == 0 ? 64.0 : 176.0;
      for (int i = 0; i < 5; i++) {
        final cx = 28.0 + i * 46.0;
        final digitW = row == 1 && i == 0 ? 34.0 : 28.0;
        final digitH = row == 0 ? 78.0 : 62.0;
        final dRect = Rect.fromCenter(
          center: Offset(cx, cy),
          width: digitW,
          height: digitH,
        );
        final digit = Path()
          ..addRRect(RRect.fromRectAndRadius(dRect, const Radius.circular(14)));
        canvas.drawPath(digit, createSubsurfaceSkinPaint(dRect, skinColor));
        paintSkinMicroDetails(
          canvas,
          digit,
          dRect,
          skinColor,
          seed: row * 10 + i,
          freckles: false,
        );
        canvas.drawPath(digit, stroke);

        final nailRect = Rect.fromCenter(
          center: Offset(cx, cy - digitH * 0.14),
          width: digitW * 0.68,
          height: digitH * 0.44,
        );
        final nail = RRect.fromRectAndRadius(
          nailRect,
          const Radius.circular(7),
        );
        final nailShader = Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFECEA), Color(0xFFF3C3BE), Color(0xFFE4A7A0)],
          ).createShader(nailRect);
        canvas.drawRRect(nail, nailShader);
        canvas.drawRRect(nail, stroke);
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(cx, cy + digitH * 0.04),
            width: digitW * 0.46,
            height: 12,
          ),
          3.14,
          3.14,
          true,
          Paint()..color = Colors.white.withValues(alpha: 0.78),
        );
        // Specular nail sheen
        canvas.drawLine(
          Offset(cx - digitW * 0.15, cy - digitH * 0.28),
          Offset(cx - digitW * 0.15, cy - digitH * 0.05),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.45)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round,
        );
        // Proximal & distal interphalangeal skin creases
        drawSkinCrease(
          canvas,
          Offset(cx - digitW * 0.34, cy + digitH * 0.24),
          Offset(cx + digitW * 0.34, cy + digitH * 0.24),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ReferenceAtlasPainter oldDelegate) =>
      oldDelegate.mode != mode || oldDelegate.skinColor != skinColor;
}
