// File: lib/features/consultation/presentation/atlas_body_painters.dart
// Purpose: Realistic anatomical CustomPainters for Adult Front/Back body, Face,
// and Child Body atlas drawings with 3D lighting, subsurface scattering, creases,
// pores, freckles, and fine body hair.
// Used by: atlas_painters.dart.
// Security note: Pure presentation painters; no PHI or network access.

import 'package:flutter/material.dart';
import 'atlas_skin_realism.dart';

/// Draws the Adult Front or Back body silhouette with anatomical shading and creases.
void paintAdultBody(Canvas canvas, Size size, String side, Color skinColor) {
  paintClinicalEnvironment(canvas, size);
  final stroke = Paint()
    ..color = const Color(0xFF542D1C).withValues(alpha: 0.72)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.1;
  final hair = Paint()..color = const Color(0xFF261710);

  canvas.save();
  canvas.scale(size.width / 130, size.height / 384);
  canvas.translate(-35, 0);

  // Soft floor contact shadow for weight
  canvas.drawOval(
    Rect.fromCenter(center: const Offset(100, 381), width: 64, height: 8),
    Paint()..color = Colors.black.withValues(alpha: 0.20),
  );

  final bodyPath = Path()
    ..moveTo(100, 5)
    ..cubicTo(86, 5, 80, 17, 81, 31)
    ..cubicTo(81, 45, 87, 53, 91, 58)
    ..lineTo(90, 70)
    ..cubicTo(82, 76, 70, 75, 62, 82)
    ..cubicTo(54, 90, 54, 106, 52, 124)
    ..cubicTo(50, 142, 45, 160, 46, 188)
    ..cubicTo(42, 196, 38, 207, 42, 214)
    ..lineTo(47, 219)
    ..lineTo(58, 218)
    ..cubicTo(63, 210, 62, 198, 61, 190)
    ..cubicTo(66, 172, 68, 150, 70, 134)
    ..lineTo(74, 116)
    ..cubicTo(78, 134, 80, 148, 79, 160)
    ..cubicTo(76, 172, 72, 182, 73, 196)
    ..cubicTo(70, 230, 76, 262, 80, 288)
    ..cubicTo(76, 310, 78, 334, 84, 362)
    ..cubicTo(82, 370, 72, 377, 76, 380)
    ..lineTo(94, 380)
    ..cubicTo(96, 374, 93, 368, 94, 360)
    ..cubicTo(98, 334, 98, 310, 95, 290)
    ..cubicTo(98, 262, 99, 236, 100, 212)
    ..cubicTo(101, 236, 102, 262, 105, 290)
    ..cubicTo(102, 310, 102, 334, 106, 360)
    ..cubicTo(107, 368, 104, 374, 106, 380)
    ..lineTo(124, 380)
    ..cubicTo(128, 377, 118, 370, 116, 362)
    ..cubicTo(122, 334, 124, 310, 120, 288)
    ..cubicTo(124, 262, 130, 230, 127, 196)
    ..cubicTo(128, 182, 124, 172, 121, 160)
    ..cubicTo(120, 148, 122, 134, 126, 116)
    ..lineTo(130, 134)
    ..cubicTo(132, 150, 134, 172, 139, 190)
    ..cubicTo(138, 198, 137, 210, 142, 218)
    ..lineTo(153, 219)
    ..lineTo(158, 214)
    ..cubicTo(162, 207, 158, 196, 154, 188)
    ..cubicTo(155, 160, 150, 142, 148, 124)
    ..cubicTo(146, 106, 146, 90, 138, 82)
    ..cubicTo(130, 75, 118, 76, 110, 70)
    ..lineTo(109, 58)
    ..cubicTo(113, 53, 119, 45, 119, 31)
    ..cubicTo(120, 17, 114, 5, 100, 5)
    ..close();

  final bounds = bodyPath.getBounds();
  canvas.drawPath(bodyPath, createSubsurfaceSkinPaint(bounds, skinColor));
  paintSkinMicroDetails(
    canvas,
    bodyPath,
    bounds,
    skinColor,
    seed: side == 'back' ? 7 : 3,
  );
  canvas.drawPath(bodyPath, stroke);

  if (side == 'back') {
    canvas.drawPath(
      Path()
        ..moveTo(100, 4)
        ..cubicTo(82, 4, 78, 22, 83, 44)
        ..quadraticBezierTo(100, 56, 117, 44)
        ..cubicTo(122, 22, 118, 4, 100, 4)
        ..close(),
      hair,
    );
    // Spinal groove, scapulae, posterior knee creases
    drawSkinCrease(canvas, const Offset(100, 76), const Offset(100, 186));
    drawSkinCrease(
      canvas,
      const Offset(82, 92),
      const Offset(92, 112),
      curve: -4,
    );
    drawSkinCrease(
      canvas,
      const Offset(118, 92),
      const Offset(108, 112),
      curve: -4,
    );
    drawSkinCrease(
      canvas,
      const Offset(79, 286),
      const Offset(94, 286),
      curve: 2,
    );
    drawSkinCrease(
      canvas,
      const Offset(106, 286),
      const Offset(121, 286),
      curve: 2,
    );
  } else {
    canvas.drawPath(
      Path()
        ..moveTo(83, 24)
        ..quadraticBezierTo(84, 5, 100, 5)
        ..quadraticBezierTo(117, 6, 117, 25)
        ..quadraticBezierTo(108, 12, 83, 24)
        ..close(),
      hair,
    );
    // Clavicles, pectoral contours, navel, elbow/knee creases
    drawSkinCrease(
      canvas,
      const Offset(88, 74),
      const Offset(72, 78),
      curve: 2,
    );
    drawSkinCrease(
      canvas,
      const Offset(112, 74),
      const Offset(128, 78),
      curve: 2,
    );
    drawSkinCrease(
      canvas,
      const Offset(78, 110),
      const Offset(97, 114),
      curve: 5,
    );
    drawSkinCrease(
      canvas,
      const Offset(122, 110),
      const Offset(103, 114),
      curve: 5,
    );
    canvas.drawCircle(
      const Offset(100, 166),
      1.4,
      Paint()..color = const Color(0xFF4A2516).withValues(alpha: 0.4),
    );
    drawSkinCrease(
      canvas,
      const Offset(54, 134),
      const Offset(66, 136),
      curve: 2,
    );
    drawSkinCrease(
      canvas,
      const Offset(134, 136),
      const Offset(146, 134),
      curve: 2,
    );
    drawSkinCrease(
      canvas,
      const Offset(80, 288),
      const Offset(94, 288),
      curve: 3,
    );
    drawSkinCrease(
      canvas,
      const Offset(106, 288),
      const Offset(120, 288),
      curve: 3,
    );
  }
  canvas.restore();
}

/// Draws the close-up Face silhouette with pores, freckles, cheekbones, and natural creases.
void paintFace(Canvas canvas, Size size, Color skinColor) {
  paintClinicalEnvironment(canvas, size);
  final stroke = Paint()
    ..color = const Color(0xFF542D1C).withValues(alpha: 0.72)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;
  final hair = Paint()..color = const Color(0xFF261710);

  canvas.save();
  canvas.scale(size.width / 200, size.height / 250);

  final neck = Path()
    ..moveTo(76, 180)
    ..lineTo(72, 236)
    ..quadraticBezierTo(100, 250, 128, 236)
    ..lineTo(124, 180)
    ..close();
  canvas.drawPath(neck, createSubsurfaceSkinPaint(neck.getBounds(), skinColor));
  for (final cx in [33.0, 167.0]) {
    final ear = Rect.fromCenter(center: Offset(cx, 112), width: 18, height: 36);
    canvas.drawOval(ear, createSubsurfaceSkinPaint(ear, skinColor));
    canvas.drawOval(ear, stroke);
  }

  final facePath = Path()
    ..moveTo(100, 18)
    ..cubicTo(55, 18, 36, 50, 37, 100)
    ..cubicTo(38, 150, 60, 188, 84, 204)
    ..quadraticBezierTo(100, 214, 116, 204)
    ..cubicTo(140, 188, 162, 150, 163, 100)
    ..cubicTo(164, 50, 145, 18, 100, 18)
    ..close();
  final fBounds = facePath.getBounds();
  canvas.drawPath(facePath, createSubsurfaceSkinPaint(fBounds, skinColor));
  paintSkinMicroDetails(
    canvas,
    facePath,
    fBounds,
    skinColor,
    seed: 19,
    hair: false,
  );
  canvas.drawPath(facePath, stroke);

  // Subtle cheek subsurface blush
  for (final cx in [66.0, 134.0]) {
    canvas.drawCircle(
      Offset(cx, 124),
      18,
      Paint()..color = const Color(0xFFD95B4A).withValues(alpha: 0.10),
    );
  }

  // Hair & eyebrows
  canvas.drawPath(
    Path()
      ..moveTo(36, 100)
      ..cubicTo(24, 30, 62, 6, 100, 7)
      ..cubicTo(142, 6, 176, 32, 164, 100)
      ..cubicTo(158, 62, 148, 42, 128, 34)
      ..quadraticBezierTo(90, 52, 52, 44)
      ..quadraticBezierTo(40, 62, 36, 100)
      ..close(),
    hair,
  );
  drawSkinCrease(
    canvas,
    const Offset(62, 62),
    const Offset(138, 62),
    curve: -2,
  );
  for (final x in [72.0, 128.0]) {
    canvas.drawPath(
      Path()
        ..moveTo(x - 14, 83)
        ..quadraticBezierTo(x, 78, x + 14, 84),
      Paint()
        ..color = const Color(0xFF261710)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, 95.5), width: 22, height: 12),
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      Offset(x, 95.5),
      4.6,
      Paint()..color = const Color(0xFF4A2C1A),
    );
    canvas.drawCircle(
      Offset(x - 1.5, 94.0),
      1.3,
      Paint()..color = Colors.white,
    );
  }
  // Nasolabial creases & nose
  drawSkinCrease(
    canvas,
    const Offset(86, 134),
    const Offset(74, 160),
    curve: -2,
  );
  drawSkinCrease(
    canvas,
    const Offset(114, 134),
    const Offset(126, 160),
    curve: -2,
  );
  canvas.drawPath(
    Path()
      ..moveTo(95, 94)
      ..quadraticBezierTo(95, 120, 89, 134)
      ..quadraticBezierTo(93, 141, 100, 138)
      ..quadraticBezierTo(107, 141, 111, 134)
      ..quadraticBezierTo(105, 120, 105, 94),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(80, 160)
      ..quadraticBezierTo(91, 151, 100, 156)
      ..quadraticBezierTo(109, 151, 120, 160)
      ..quadraticBezierTo(100, 176, 80, 160)
      ..close(),
    Paint()..color = const Color(0xFFA8504C),
  );
  canvas.restore();
}

/// Draws the pediatric Child Front or Back silhouette with realistic lighting & creases.
void paintChildBody(
  Canvas canvas,
  Size size,
  Color skinColor, {
  String side = 'front',
}) {
  final isFront = side == 'front';
  paintClinicalEnvironment(canvas, size);
  final stroke = Paint()
    ..color = const Color(0xFF542D1C).withValues(alpha: 0.72)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.3;
  final hair = Paint()..color = const Color(0xFF261710);

  canvas.save();
  canvas.scale(size.width / 160, size.height / 300);

  canvas.drawOval(
    Rect.fromCenter(center: const Offset(80, 272), width: 76, height: 10),
    Paint()..color = Colors.black.withValues(alpha: 0.18),
  );

  final headRect = Rect.fromCenter(
    center: const Offset(80, 44),
    width: 56,
    height: 64,
  );
  final headPath = Path()..addOval(headRect);
  canvas.drawPath(headPath, createSubsurfaceSkinPaint(headRect, skinColor));
  paintSkinMicroDetails(
    canvas,
    headPath,
    headRect,
    skinColor,
    seed: isFront ? 31 : 41,
    hair: false,
  );
  canvas.drawPath(headPath, stroke);
  if (isFront) {
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(80, 36), width: 56, height: 50),
      3.14,
      3.14,
      false,
      hair,
    );
  } else {
    // Back of head covered with hair down to the nape.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(80, 40), width: 56, height: 58),
      hair,
    );
  }

  final body = Path()
    ..moveTo(70, 74)
    ..lineTo(70, 84)
    ..quadraticBezierTo(44, 88, 36, 106)
    ..lineTo(26, 152)
    ..quadraticBezierTo(25, 162, 34, 162)
    ..lineTo(44, 122)
    ..lineTo(50, 174)
    ..lineTo(48, 256)
    ..quadraticBezierTo(48, 270, 62, 270)
    ..lineTo(72, 200)
    ..lineTo(88, 200)
    ..lineTo(98, 270)
    ..quadraticBezierTo(112, 270, 112, 256)
    ..lineTo(110, 174)
    ..lineTo(116, 122)
    ..lineTo(126, 162)
    ..quadraticBezierTo(135, 162, 134, 152)
    ..lineTo(124, 106)
    ..quadraticBezierTo(116, 88, 90, 84)
    ..lineTo(90, 74)
    ..close();
  final bBounds = body.getBounds();
  canvas.drawPath(body, createSubsurfaceSkinPaint(bBounds, skinColor));
  paintSkinMicroDetails(
    canvas,
    body,
    bBounds,
    skinColor,
    seed: isFront ? 37 : 47,
    hair: false,
  );
  canvas.drawPath(body, stroke);
  if (isFront) {
    // Clavicles, navel, and anterior knee creases.
    drawSkinCrease(
      canvas,
      const Offset(62, 92),
      const Offset(76, 94),
      curve: 2,
    );
    drawSkinCrease(
      canvas,
      const Offset(98, 92),
      const Offset(84, 94),
      curve: 2,
    );
    canvas.drawCircle(
      const Offset(80, 162),
      1.6,
      Paint()..color = const Color(0xFF542D1C).withValues(alpha: 0.45),
    );
    drawSkinCrease(
      canvas,
      const Offset(54, 212),
      const Offset(68, 212),
      curve: 2,
    );
    drawSkinCrease(
      canvas,
      const Offset(92, 212),
      const Offset(106, 212),
      curve: 2,
    );
  } else {
    // Spine furrow, scapular, gluteal, and popliteal creases.
    drawSkinCrease(
      canvas,
      const Offset(80, 86),
      const Offset(80, 172),
      curve: 0,
    );
    drawSkinCrease(
      canvas,
      const Offset(56, 104),
      const Offset(72, 124),
      curve: 3,
    );
    drawSkinCrease(
      canvas,
      const Offset(104, 104),
      const Offset(88, 124),
      curve: -3,
    );
    drawSkinCrease(
      canvas,
      const Offset(52, 186),
      const Offset(76, 188),
      curve: 3,
    );
    drawSkinCrease(
      canvas,
      const Offset(84, 188),
      const Offset(108, 186),
      curve: 3,
    );
    drawSkinCrease(
      canvas,
      const Offset(54, 214),
      const Offset(68, 214),
      curve: -2,
    );
    drawSkinCrease(
      canvas,
      const Offset(92, 214),
      const Offset(106, 214),
      curve: -2,
    );
  }
  canvas.restore();
}
