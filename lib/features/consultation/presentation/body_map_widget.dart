// File: lib/features/consultation/presentation/body_map_widget.dart
// Purpose: Interactive 7-mode dermatology skin atlas (front, back, face, scalp,
// palms_soles, nails, child_body) with pinch/button zoom and size-independent 0..1 pins.
// Used by: consultation_diagnosis_card.dart and atlas preview/tests.
// Security note: UI-only widget; normalized 0..1 coordinates are validated on server.

import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/consultation_models.dart';
import '../domain/lesion_pin_controller.dart';
import 'atlas_painters.dart';

/// Fitzpatrick skin tone palette from design/reference.html.
const Map<String, Color> fitzpatrickTones = {
  'I': Color(0xFFF6D7C3),
  'II': Color(0xFFEEC1A2),
  'III': Color(0xFFDCA882),
  'IV': Color(0xFFBD8560),
  'V': Color(0xFF8D5A3B),
  'VI': Color(0xFF5C3826),
};

/// Interactive skin atlas supporting all 7 [AtlasMode] drawings.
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
    this.controller,
  });

  final String side;
  final String skinType;
  final List<LesionPin> pins;
  final int? selectedPinIndex;
  final double? draftX;
  final double? draftY;
  final void Function(double x, double y, String zoneCode) onTapSkin;
  final ValueChanged<int> onSelectPin;
  final LesionPinController? controller;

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
    widget.controller?.setZoom(z);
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

  double _aspectForMode(AtlasMode mode) {
    return switch (mode) {
      AtlasMode.face => 250 / 200,
      AtlasMode.scalp => 240 / 200,
      AtlasMode.palmsSoles => 260 / 240,
      AtlasMode.nails => 1.0,
      AtlasMode.childBody || AtlasMode.childBack => 300 / 160,
      AtlasMode.front || AtlasMode.back => 384 / 130,
    };
  }

  @override
  Widget build(BuildContext context) {
    final mode = AtlasMode.fromKey(widget.side);
    final activePins = widget.controller?.pins ?? widget.pins;
    final activeSelected =
        widget.controller?.selectedPinIndex ?? widget.selectedPinIndex;
    final activeDraftX = widget.controller?.draftX ?? widget.draftX;
    final activeDraftY = widget.controller?.draftY ?? widget.draftY;

    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [1.0, 1.5, 2.5].map((z) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  label: Text('Zoom ${z == 1.0 ? '1' : z}×'),
                  selected: _zoom == z,
                  onSelected: (_) => _setZoom(z),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth.clamp(180.0, 300.0);
            final isTallBody =
                mode == AtlasMode.front || mode == AtlasMode.back;
            final canvasW = isTallBody
                ? (maxW * 0.78).clamp(160.0, 240.0)
                : maxW;
            final canvasH = (canvasW * _aspectForMode(mode)).clamp(
              220.0,
              400.0,
            );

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
                      final hit = PinCoordinates.hitTestPin(
                        pins: activePins,
                        side: mode.key,
                        tapX: local.dx,
                        tapY: local.dy,
                        width: canvasW,
                        height: canvasH,
                      );
                      if (hit >= 0) {
                        widget.controller?.selectPin(hit);
                        widget.onSelectPin(hit);
                        return;
                      }
                      final norm = PinCoordinates.pixelToNormalized(
                        local.dx,
                        local.dy,
                        canvasW,
                        canvasH,
                      );
                      widget.controller?.setDraftPoint(norm.x, norm.y);
                      widget.onTapSkin(
                        norm.x,
                        norm.y,
                        PinCoordinates.zoneForPoint(mode.key, norm.x, norm.y),
                      );
                    },
                    child: SizedBox(
                      width: canvasW,
                      height: canvasH,
                      child: Stack(
                        children: [
                          CustomPaint(
                            size: Size(canvasW, canvasH),
                            painter: ReferenceAtlasPainter(
                              mode: mode,
                              skinColor:
                                  fitzpatrickTones[widget.skinType] ??
                                  fitzpatrickTones['III']!,
                            ),
                          ),
                          for (int i = 0; i < activePins.length; i++)
                            if (activePins[i].side == mode.key)
                              _buildPinMarker(
                                index: i,
                                pin: activePins[i],
                                selected: activeSelected == i,
                                width: canvasW,
                                height: canvasH,
                              ),
                          if (activeDraftX != null && activeDraftY != null)
                            Positioned(
                              left:
                                  PinCoordinates.normalizedToPixel(
                                    activeDraftX,
                                    activeDraftY,
                                    canvasW,
                                    canvasH,
                                  ).px -
                                  10,
                              top:
                                  PinCoordinates.normalizedToPixel(
                                    activeDraftX,
                                    activeDraftY,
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
    required bool selected,
    required double width,
    required double height,
  }) {
    final pos = PinCoordinates.normalizedToPixel(pin.x, pin.y, width, height);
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
