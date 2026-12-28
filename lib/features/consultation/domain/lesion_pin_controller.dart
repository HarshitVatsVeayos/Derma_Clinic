// File: lib/features/consultation/domain/lesion_pin_controller.dart
// Purpose: Single source of truth LesionPinController shared across all 7
// dermatology atlas modes (front, back, face, scalp, palmsSoles, nails, childBody).
// Preserves every pin's id, lesionCode, and normalized 0..1 position across mode,
// zoom, and screen-size changes.
// Used by: body_map_widget.dart, consultation_page.dart, and atlas tests.
// Security note: In-memory UI controller; validated on server via ConsultationRepository.

import 'package:flutter/foundation.dart';
import 'consultation_models.dart';

/// All 8 supported dermatology 2D atlas modes (3D comes later).
enum AtlasMode {
  front('front', 'Front'),
  back('back', 'Back'),
  face('face', 'Face'),
  scalp('scalp', 'Scalp'),
  palmsSoles('palms_soles', 'Palms & Soles'),
  nails('nails', 'Nails'),
  childBody('child_body', 'Child Front'),
  childBack('child_back', 'Child Back');

  const AtlasMode(this.key, this.label);
  final String key;
  final String label;

  /// Parses a stored mode key, falling back to [AtlasMode.front].
  static AtlasMode fromKey(String? key) {
    for (final m in AtlasMode.values) {
      if (m.key == key) return m;
    }
    return AtlasMode.front;
  }
}

/// Shared controller holding pins, active mode, zoom, and clinic defaults.
class LesionPinController extends ChangeNotifier {
  LesionPinController({
    AtlasMode initialMode = AtlasMode.front,
    this.adultDefaultMode = AtlasMode.front,
    this.childDefaultMode = AtlasMode.childBody,
    List<LesionPin> initialPins = const [],
  }) : _activeMode = initialMode,
       _pins = List<LesionPin>.from(initialPins);

  AtlasMode _activeMode;
  AtlasMode adultDefaultMode;
  AtlasMode childDefaultMode;
  List<LesionPin> _pins;
  int? _selectedPinIndex;
  double? _draftX;
  double? _draftY;
  double _zoom = 1.0;

  AtlasMode get activeMode => _activeMode;
  List<LesionPin> get pins => List.unmodifiable(_pins);
  int? get selectedPinIndex => _selectedPinIndex;
  double? get draftX => _draftX;
  double? get draftY => _draftY;
  double get zoom => _zoom;

  /// Selects the clinic default atlas mode based on patient age (< 12 yrs -> child).
  void applyDefaultForAge(int? ageYears) {
    final target = (ageYears != null && ageYears < 12)
        ? childDefaultMode
        : adultDefaultMode;
    setMode(target);
  }

  /// Switches the active drawing mode without modifying any existing pins.
  void setMode(AtlasMode mode) {
    if (_activeMode == mode) return;
    _activeMode = mode;
    _draftX = null;
    _draftY = null;
    notifyListeners();
  }

  /// Updates zoom level (1.0, 1.5, 2.5) without altering normalized pin coordinates.
  void setZoom(double z) {
    _zoom = z.clamp(1.0, 4.0);
    notifyListeners();
  }

  /// Replaces the pin list (e.g. when loading a visit) while preserving ids and positions.
  void setPins(List<LesionPin> nextPins) {
    _pins = List<LesionPin>.from(nextPins);
    _selectedPinIndex = null;
    notifyListeners();
  }

  /// Adds or updates a pin in-place, preserving its id and normalized 0..1 coordinates.
  void upsertPin(LesionPin pin) {
    final idx = _pins.indexWhere((p) => p.id == pin.id);
    if (idx >= 0) {
      _pins[idx] = pin;
    } else {
      _pins.add(pin);
    }
    _draftX = null;
    _draftY = null;
    notifyListeners();
  }

  /// Removes a pin by [pinId].
  void removePin(String pinId) {
    _pins.removeWhere((p) => p.id == pinId);
    _selectedPinIndex = null;
    notifyListeners();
  }

  /// Selects an existing pin by index.
  void selectPin(int? index) {
    _selectedPinIndex = index;
    _draftX = null;
    _draftY = null;
    notifyListeners();
  }

  /// Sets a pending normalized tap location on the active mode.
  void setDraftPoint(double x, double y) {
    _draftX = x.clamp(0.0, 1.0);
    _draftY = y.clamp(0.0, 1.0);
    _selectedPinIndex = null;
    notifyListeners();
  }
}
