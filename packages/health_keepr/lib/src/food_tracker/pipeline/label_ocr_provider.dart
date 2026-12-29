import 'dart:typed_data';

import '../ai/food_ocr_parser.dart';
import '../ai/nutrition_estimator.dart';
import '../ml/food_text_recognizer.dart';

/// Contract for extracting structured EN/NL nutrition labels or recipes from an image.
abstract class LabelOCRProvider {
  /// Returns raw OCR text (if any) from [imageBytes].
  Future<String?> extractRawText(Uint8List imageBytes);

  /// Parses [imageBytes] into a [FoodOcrResult], or `null` if not a label/recipe.
  Future<FoodOcrResult?> parseImageBytes(
    Uint8List imageBytes, {
    required NutritionEstimator estimator,
  });

  /// Parses already-extracted [rawText] into a [FoodOcrResult].
  Future<FoodOcrResult?> parseText(
    String rawText, {
    required NutritionEstimator estimator,
  });
}

/// Default [LabelOCRProvider] adapting [FoodTextRecognizer] and [FoodOcrParser].
class DefaultLabelOCRProvider implements LabelOCRProvider {
  DefaultLabelOCRProvider({FoodTextRecognizer? textRecognizer})
    : _textRecognizer = textRecognizer ?? MethodChannelFoodTextRecognizer();

  final FoodTextRecognizer _textRecognizer;

  @override
  Future<String?> extractRawText(Uint8List imageBytes) {
    return _textRecognizer.extractText(imageBytes);
  }

  @override
  Future<FoodOcrResult?> parseImageBytes(
    Uint8List imageBytes, {
    required NutritionEstimator estimator,
  }) async {
    final text = await extractRawText(imageBytes);
    if (text == null || text.trim().isEmpty) return null;
    return parseText(text, estimator: estimator);
  }

  @override
  Future<FoodOcrResult?> parseText(
    String rawText, {
    required NutritionEstimator estimator,
  }) {
    return FoodOcrParser.parse(rawText, estimator: estimator);
  }
}
