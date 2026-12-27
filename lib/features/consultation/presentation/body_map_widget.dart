// File: lib/features/consultation/presentation/body_map_widget.dart
// Purpose: Interactive Front/Back Body & Face skin atlas that captures normalized
// 0..1 tap coordinates and renders severity-colored lesion pins.
// Used by: consultation_page.dart (Step 2: Body pins).
// Security note: UI-only widget; coordinates are validated on the server.

import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/consultation_models.dart';

/// Interactive body/face pin-placement canvas.
class BodyMapWidget extends StatelessWidget {
  const BodyMapWidget({
    super.key,
    required this.side,
    required this.pins,
    required this.draftX,
    required this.draftY,
    required this.onTapNormalized,
  });

  final String side; // 'front', 'back', or 'face'
  final List<LesionPin> pins;
  final double? draftX;
  final double? draftY;
  final void Function(double x, double y, String zoneCode) onTapNormalized;

  Color _severityColor(String severity) {
    switch (severity) {
      case 'Severe':
        return VeayosColors.kpiCoral;
      case 'Moderate':
        return Colors.orange;
      default:
        return Colors.amber;
    }
  }

  /// Maps normalized (x, y) to an approximate anatomical zone code matching design/reference.html.
  String _zoneForPoint(String side, double x, double y) {
    if (side == 'face') {
      if (y < 0.32) return 'FH';
      if (y > 0.72) return 'CH';
      if (x < 0.38) return 'RK';
      if (x > 0.62) return 'LK';
      return y > 0.58 ? 'LI' : 'NS';
    }
    if (y < 0.16) return side == 'front' ? 'H2' : 'H3';
    if (y < 0.22) return side == 'front' ? 'N1' : 'N2';
    if (y < 0.52) {
      if (x < 0.32) return side == 'front' ? 'RA' : 'LB';
      if (x > 0.68) return side == 'front' ? 'LA' : 'RB';
      return side == 'front'
          ? (y < 0.36 ? 'C1' : 'A1')
          : (y < 0.36 ? 'B1' : 'B2');
    }
    return x < 0.5
        ? (side == 'front' ? 'RL' : 'LC')
        : (side == 'front' ? 'LL' : 'RC');
  }

  @override
  Widget build(BuildContext context) {
    const double width = 220;
    const double height = 340;
    final visiblePins = pins.where((p) => p.side == side).toList();

    return Center(
      child: GestureDetector(
        onTapDown: (details) {
          final dx = (details.localPosition.dx / width).clamp(0.0, 1.0);
          final dy = (details.localPosition.dy / height).clamp(0.0, 1.0);
          onTapNormalized(dx, dy, _zoneForPoint(side, dx, dy));
        },
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Theme.of(context).dividerColor),
            color: Theme.of(context).scaffoldBackgroundColor,
          ),
          child: Stack(
            children: [
              CustomPaint(
                size: const Size(width, height),
                painter: _SilhouettePainter(side: side),
              ),
              for (int i = 0; i < visiblePins.length; i++)
                Positioned(
                  left: visiblePins[i].x * width - 10,
                  top: visiblePins[i].y * height - 10,
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: _severityColor(visiblePins[i].severity),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              if (draftX != null && draftY != null)
                Positioned(
                  left: draftX! * width - 10,
                  top: draftY! * height - 10,
                  child: const CircleAvatar(
                    radius: 10,
                    backgroundColor: VeayosColors.headerBlue,
                    child: Text(
                      '+',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SilhouettePainter extends CustomPainter {
  _SilhouettePainter({required this.side});
  final String side;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()
      ..color = const Color(0xFFDCA882).withValues(alpha: 0.45);
    final stroke = Paint()
      ..color = const Color(0xFF6B3F28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    if (side == 'face') {
      final oval = Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2),
        width: size.width * 0.65,
        height: size.height * 0.72,
      );
      canvas.drawOval(oval, fill);
      canvas.drawOval(oval, stroke);
      return;
    }

    // Simple anatomical head + torso + limbs silhouette.
    final head = Rect.fromCircle(
      center: Offset(size.width / 2, size.height * 0.1),
      radius: 22,
    );
    final torso = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.32,
        size.height * 0.19,
        size.width * 0.36,
        size.height * 0.34,
      ),
      const Radius.circular(14),
    );
    final leftArm = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.16,
        size.height * 0.21,
        size.width * 0.12,
        size.height * 0.3,
      ),
      const Radius.circular(8),
    );
    final rightArm = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.72,
        size.height * 0.21,
        size.width * 0.12,
        size.height * 0.3,
      ),
      const Radius.circular(8),
    );
    final leftLeg = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.33,
        size.height * 0.55,
        size.width * 0.14,
        size.height * 0.38,
      ),
      const Radius.circular(8),
    );
    final rightLeg = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.53,
        size.height * 0.55,
        size.width * 0.14,
        size.height * 0.38,
      ),
      const Radius.circular(8),
    );

    for (final r in [torso, leftArm, rightArm, leftLeg, rightLeg]) {
      canvas.drawRRect(r, fill);
      canvas.drawRRect(r, stroke);
    }
    canvas.drawOval(head, fill);
    canvas.drawOval(head, stroke);
  }

  @override
  bool shouldRepaint(covariant _SilhouettePainter oldDelegate) =>
      oldDelegate.side != side;
}
