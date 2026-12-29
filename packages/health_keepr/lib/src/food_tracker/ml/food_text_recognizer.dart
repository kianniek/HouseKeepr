import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Normalized bounding box and guidance returned by `detectLabelBounds`.
@immutable
class LabelBoundsDetection {
  const LabelBoundsDetection({
    required this.found,
    this.left = 0.0,
    this.top = 0.0,
    this.width = 1.0,
    this.height = 1.0,
    this.guidance = '',
  });

  factory LabelBoundsDetection.fromMap(Map<dynamic, dynamic> map) {
    final found = map['found'] == true;
    return LabelBoundsDetection(
      found: found,
      left: _clampUnit(map['left']),
      top: _clampUnit(map['top']),
      width: _clampUnit(map['width'], fallback: 1.0),
      height: _clampUnit(map['height'], fallback: 1.0),
      guidance: (map['guidance'] ?? '').toString(),
    );
  }

  final bool found;
  final double left;
  final double top;
  final double width;
  final double height;
  final String guidance;

  static double _clampUnit(Object? raw, {double fallback = 0.0}) {
    if (raw is num && raw.isFinite) {
      return raw.toDouble().clamp(0.0, 1.0);
    }
    return fallback;
  }
}

/// Offline on-device OCR contract for extracting text from food labels and recipes.
abstract class FoodTextRecognizer {
  Future<String?> extractText(Uint8List imageBytes);

  /// Optional label auto-crop detection returning normalized nutrition table bounds.
  Future<LabelBoundsDetection?> detectLabelBounds(Uint8List imageBytes) async =>
      null;
}

/// Default [FoodTextRecognizer] backed by `housekeepr/food_ocr` on Android.
///
/// Degrades gracefully when no native OCR plugin/recognizer is available.
class MethodChannelFoodTextRecognizer implements FoodTextRecognizer {
  MethodChannelFoodTextRecognizer({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('housekeepr/food_ocr');

  final MethodChannel _channel;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<String?> extractText(Uint8List imageBytes) async {
    if (!_isAndroid || imageBytes.isEmpty) return null;
    try {
      final raw = await _channel.invokeMethod<String>(
        'recognizeText',
        <String, dynamic>{'imageBytes': imageBytes},
      );
      final trimmed = raw?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<LabelBoundsDetection?> detectLabelBounds(Uint8List imageBytes) async {
    if (!_isAndroid || imageBytes.isEmpty) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'detectLabelBounds',
        <String, dynamic>{'imageBytes': imageBytes},
      );
      if (raw == null) return null;
      return LabelBoundsDetection.fromMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
