// File: lib/features/consultation/presentation/body_map_widget.dart
// Purpose: Interactive Front, Back, and Face skin atlas converted from the SVG
// shapes and Fitzpatrick skin tones in design/reference.html. Supports pinch zoom,
// button zoom (1x, 1.5x, 2.5x), tap-to-drop pin, and tap-to-edit existing pins.
// Used by: consultation_page.dart (Step 2: Body pins).
// Security note: UI-only widget; normalized 0..1 coordinates are validated on server.

import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/consultation_models.dart';

/// Fitzpatrick skin tone palette from design/reference.html.
const Map<String, Color> _fitzpatrickTones = {
  'I': Color(0xFFF6D7C3),
  'II': Color(0xFFEEC1A2),
  'III': Color(0xFFDCA882),
  'IV': Color(0xFFBD8560),
  'V': Color(0xFF8D5A3B),
  'VI': Color(0xFF5C3826),
};

/// Interactive skin atlas with pinch/button zoom and size-independent 0..1 pins.
class BodyMapWidget extends StatefulWidget {
  const BodyMapWidget({
    super.key,
    required this.side,
    required this.skinType,
    required this.pins,
    required this.selectedPinIndex,
    required this.draftX,
    required this.draftY,
    required this.onTapSkin,
    required this.onSelectPin,
  });

  final String side; // 'front', 'back', or 'face'
  final String skinType;
  final List<LesionPin> pins;
  final int? selectedPinIndex;
  final double? draftX;
  final double? draftY;
  final void Function(double x, double y, String zoneCode) onTapSkin;
  final ValueChanged<int> onSelectPin;

  @override
  State<BodyMapWidget> createState() => _BodyMapWidgetState();
}

class _BodyMapWidgetState extends State<BodyMapWidget> {
  final _transformCtrl = TransformationController();
  double _zoom = 1.0;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _setZoom(double z) {
    setState(() => _zoom = z);
    _transformCtrl.value = Matrix4.identity()..scale(z);
  }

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

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Wrap(
          spacing: 6,
          children: [1.0, 1.5, 2.5]
              .map(
                (z) => ChoiceChip(
                  label: Text('Zoom ${z == 1.0 ? '1' : z}×'),
                  selected: _zoom == z,
                  onSelected: (_) => _setZoom(z),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth.clamp(180.0, 300.0);
            final aspect = widget.side == 'face' ? 250 / 200 : 384 / 130;
            final canvasW = widget.side == 'face'
                ? maxW
                : (maxW * 0.78).clamp(160.0, 240.0);
            final canvasH = (canvasW * aspect).clamp(240.0, 400.0);

            return Container(
              height: canvasH,
              width: maxW,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
              clipBehavior: Clip.antiAlias,
              child: InteractiveViewer(
                transformationController: _transformCtrl,
                minScale: 1.0,
                maxScale: 4.0,
                child: Center(
                  child: GestureDetector(
                    onTapUp: (details) {
                      final local = details.localPosition;
                      // Check if user tapped an existing pin first.
                      final hit = PinCoordinates.hitTestPin(
                        pins: widget.pins,
                        side: widget.side,
                        tapX: local.dx,
                        tapY: local.dy,
                        width: canvasW,
                        height: canvasH,
                      );
                      if (hit >= 0) {
                        widget.onSelectPin(hit);
                        return;
                      }
                      final norm = PinCoordinates.pixelToNormalized(
                        local.dx,
                        local.dy,
                        canvasW,
                        canvasH,
                      );
                      widget.onTapSkin(
                        norm.x,
                        norm.y,
                        PinCoordinates.zoneForPoint(
                          widget.side,
                          norm.x,
                          norm.y,
                        ),
                      );
                    },
                    child: SizedBox(
                      width: canvasW,
                      height: canvasH,
                      child: Stack(
                        children: [
                          CustomPaint(
                            size: Size(canvasW, canvasH),
                            painter: _ReferenceAtlasPainter(
                              side: widget.side,
                              skinColor:
                                  _fitzpatrickTones[widget.skinType] ??
                                  _fitzpatrickTones['III']!,
                            ),
                          ),
                          for (int i = 0; i < widget.pins.length; i++)
                            if (widget.pins[i].side == widget.side)
                              _buildPinMarker(
                                index: i,
                                pin: widget.pins[i],
                                width: canvasW,
                                height: canvasH,
                              ),
                          if (widget.draftX != null && widget.draftY != null)
                            Positioned(
                              left:
                                  PinCoordinates.normalizedToPixel(
                                    widget.draftX!,
                                    widget.draftY!,
                                    canvasW,
                                    canvasH,
                                  ).px -
                                  10,
                              top:
                                  PinCoordinates.normalizedToPixel(
                                    widget.draftX!,
                                    widget.draftY!,
                                    canvasW,
                                    canvasH,
                                  ).py -
                                  10,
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
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildPinMarker({
    required int index,
    required LesionPin pin,
    required double width,
    required double height,
  }) {
    final pos = PinCoordinates.normalizedToPixel(pin.x, pin.y, width, height);
    final selected = widget.selectedPinIndex == index;
    return Positioned(
      left: pos.px - 11,
      top: pos.py - 11,
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _severityColor(pin.severity),
          border: Border.all(
            color: selected ? VeayosColors.kpiCyan : Colors.white,
            width: selected ? 2.5 : 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          '${index + 1}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

/// Paints the anatomical Front/Back body or Face contours from design/reference.html.
class _ReferenceAtlasPainter extends CustomPainter {
  _ReferenceAtlasPainter({required this.side, required this.skinColor});
  final String side;
  final Color skinColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = skinColor;
    final stroke = Paint()
      ..color = const Color(0xFF6B3F28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final hair = Paint()..color = const Color(0xFF2B1B14);

    if (side == 'face') {
      // Scale from design/reference.html viewBox="0 0 200 250".
      canvas.save();
      canvas.scale(size.width / 200, size.height / 250);
      // Neck + Ears
      canvas.drawPath(
        Path()
          ..moveTo(76, 180)
          ..lineTo(72, 236)
          ..quadraticBezierTo(100, 250, 128, 236)
          ..lineTo(124, 180)
          ..close(),
        fill,
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(33, 112), width: 18, height: 36),
        fill,
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(167, 112), width: 18, height: 36),
        fill,
      );
      // Head contour
      final facePath = Path()
        ..moveTo(100, 18)
        ..cubicTo(55, 18, 36, 50, 37, 100)
        ..cubicTo(38, 150, 60, 188, 84, 204)
        ..quadraticBezierTo(100, 214, 116, 204)
        ..cubicTo(140, 188, 162, 150, 163, 100)
        ..cubicTo(164, 50, 145, 18, 100, 18)
        ..close();
      canvas.drawPath(facePath, fill);
      canvas.drawPath(facePath, stroke);
      // Hair + Eyes + Nose + Lips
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
      for (final x in [72.0, 128.0]) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, 95.5), width: 22, height: 12),
          Paint()..color = Colors.white,
        );
        canvas.drawCircle(
          Offset(x, 95.5),
          4.5,
          Paint()..color = const Color(0xFF4A2C1A),
        );
      }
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
      return;
    }

    // Scale from design/reference.html BODY viewBox="35 0 130 384".
    canvas.save();
    canvas.scale(size.width / 130, size.height / 384);
    canvas.translate(-35, 0);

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

    canvas.drawPath(bodyPath, fill);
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
      canvas.drawLine(const Offset(100, 78), const Offset(100, 186), stroke);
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
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ReferenceAtlasPainter oldDelegate) =>
      oldDelegate.side != side || oldDelegate.skinColor != skinColor;
}
