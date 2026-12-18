import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Offline on-device OCR contract for extracting text from food labels and recipes.
abstract class FoodTextRecognizer {
  Future<String?> extractText(Uint8List imageBytes);
}

/// Default [FoodTextRecognizer] backed by `housekeepr/food_ocr` on Android.
///
/// Degrades gracefully when no native OCR plugin/recognizer is available.
class MethodChannelFoodTextRecognizer implements FoodTextRecognizer {
  MethodChannelFoodTextRecognizer({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel('housekeepr/food_ocr');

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
}
