import 'dart:typed_data';

import '../ai/food_ocr_parser.dart';
import '../ai/nutrition_estimator.dart';
import '../models/food_recognition_result.dart';
import 'depth_map_provider.dart';
import 'food_recognition_settings.dart';
import 'label_ocr_provider.dart';
import 'nutrition_database_client.dart';
import 'portion_estimator.dart';
import 'vision_provider.dart';

/// Optional contract for decoding an EAN/UPC barcode from an image buffer.
abstract class ImageBarcodeDetector {
  Future<String?> detectBarcode(Uint8List imageBytes);
}

/// Multi-path orchestrator routing incoming scans to the optimal pipeline:
/// 1. Barcode detected -> Open Food Facts (+ Hive cache)
/// 2. Nutrition facts label (EN/NL) -> Label OCR Pipeline
/// 3. Recipe screenshot / ingredient list -> Recipe OCR Pipeline
/// 4. Free-text meal description -> Compound parser + DB grounding
/// 5. Plated / prepared meal -> Two-stage Detection -> Portion -> DB Grounding
class FoodInputRouter {
  FoodInputRouter({
    required this.visionProvider,
    required this.portionEstimator,
    required this.labelOcrProvider,
    required this.databaseClient,
    required this.nutritionEstimator,
    this.barcodeDetector,
    this.depthMapProvider,
    this.settings = const FoodRecognitionSettings(),
  });

  final VisionProvider visionProvider;
  final PortionEstimator portionEstimator;
  final LabelOCRProvider labelOcrProvider;
  final NutritionDatabaseClient databaseClient;
  final NutritionEstimator nutritionEstimator;
  final ImageBarcodeDetector? barcodeDetector;
  final DepthMapProvider? depthMapProvider;
  final FoodRecognitionSettings settings;

  /// Routes an image scan (optionally with a pre-scanned [barcode] or [depthMap]).
  Future<FoodRecognitionResult> routeImage(
    Uint8List imageBytes, {
    String? barcode,
    DepthMapData? depthMap,
  }) async {
    // 1. Barcode path.
    final resolvedBarcode = (barcode != null && barcode.trim().isNotEmpty)
        ? barcode.trim()
        : await barcodeDetector?.detectBarcode(imageBytes);
    if (resolvedBarcode != null && resolvedBarcode.isNotEmpty) {
      final barcodeResult = await routeBarcode(resolvedBarcode);
      if (barcodeResult.items.isNotEmpty) {
        return barcodeResult;
      }
      // If product not found / offline, fall through to OCR / vision pipeline.
    }

    // 2 & 3. Label / Recipe OCR path.
    final ocrResult = await labelOcrProvider.parseImageBytes(
      imageBytes,
      estimator: nutritionEstimator,
    );
    if (ocrResult != null) {
      return _fromOcrResult(ocrResult);
    }

    // 5. Two-stage plated meal pipeline.
    final detections = await visionProvider.detectFoods(
      imageBytes,
      maxItems: 5,
    );
    if (detections.isEmpty) {
      return const FoodRecognitionResult(
        inputType: FoodScanInputType.platedMeal,
        items: <RecognizedFoodItem>[],
        needsUserConfirmation: true,
        confirmationReasons: <String>['no_food_detected'],
      );
    }

    final items = <RecognizedFoodItem>[];
    final confirmationReasons = <String>{};
    final effectiveDepthMap =
        depthMap ?? await depthMapProvider?.captureDepthMap();

    for (final region in detections) {
      final food = await databaseClient.lookupByQuery(
        region.label,
        allowNetwork: settings.cloudLookupEnabled,
      );
      final portion = await portionEstimator.estimatePortion(
        region: region,
        matchedFood: food,
        depthMap: effectiveDepthMap,
      );
      final hidden = HiddenIngredientDetector.analyze(
        name: food.name,
        category: food.category,
        existingFlags: portion.flags,
      );

      final scaledMacros = food.macrosForGrams(portion.estimatedMassG);
      final combinedConfidence =
          (region.confidence * 0.65 + portion.confidenceScore * 0.35).clamp(
            0.0,
            1.0,
          );

      if (combinedConfidence < settings.confirmationConfidenceThreshold) {
        confirmationReasons.add('low_confidence');
      }
      if (HiddenIngredientDetector.isHighVarianceDish(
        food.name,
        food.category,
      )) {
        confirmationReasons.add('high_variance_dish');
      }
      if (hidden.flags.contains('deep_bowl_depth')) {
        confirmationReasons.add('deep_bowl_depth');
      }

      items.add(
        RecognizedFoodItem(
          name: food.name,
          canonicalDbId: food.effectiveCanonicalDbId,
          estimatedMassG: portion.estimatedMassG,
          portionUnit: portion.portionUnit,
          confidenceScore: combinedConfidence,
          macros: NutritionMacrosProfile.fromNutritionMacros(scaledMacros),
          hiddenIngredientFlags: hidden.flags,
          suggestedAdjustments: hidden.adjustments,
          matchedFood: food,
        ),
      );
    }

    return FoodRecognitionResult(
      inputType: FoodScanInputType.platedMeal,
      items: List<RecognizedFoodItem>.unmodifiable(items),
      needsUserConfirmation: confirmationReasons.isNotEmpty,
      confirmationReasons: List<String>.unmodifiable(confirmationReasons),
    );
  }

  /// Routes a scanned EAN/UPC [barcode] directly to Open Food Facts + Hive cache.
  Future<FoodRecognitionResult> routeBarcode(String barcode) async {
    final normalized = barcode.replaceAll(RegExp(r'\D'), '');
    if (normalized.isEmpty) {
      return const FoodRecognitionResult(
        inputType: FoodScanInputType.barcode,
        items: <RecognizedFoodItem>[],
        needsUserConfirmation: true,
        confirmationReasons: <String>['invalid_barcode'],
      );
    }

    final product = await databaseClient.lookupByBarcode(
      normalized,
      allowNetwork: settings.cloudLookupEnabled,
    );
    if (product == null) {
      return FoodRecognitionResult(
        inputType: FoodScanInputType.barcode,
        items: const <RecognizedFoodItem>[],
        needsUserConfirmation: true,
        confirmationReasons: const <String>['barcode_not_found'],
        barcode: normalized,
      );
    }

    final macros = product.defaultServingMacros;
    return FoodRecognitionResult(
      inputType: FoodScanInputType.barcode,
      barcode: normalized,
      items: <RecognizedFoodItem>[
        RecognizedFoodItem(
          name: product.name,
          canonicalDbId: product.effectiveCanonicalDbId,
          estimatedMassG: product.defaultServingGrams,
          portionUnit: product.servingLabel,
          confidenceScore: 0.96,
          macros: NutritionMacrosProfile.fromNutritionMacros(macros),
          matchedFood: product,
        ),
      ],
      needsUserConfirmation: false,
    );
  }

  /// Routes a free-text meal description (e.g. `"200g chicken and rice"`).
  Future<FoodRecognitionResult> routeText(
    String description, {
    double? servingGrams,
  }) async {
    final trimmed = description.trim();
    if (trimmed.isEmpty) {
      return const FoodRecognitionResult(
        inputType: FoodScanInputType.text,
        items: <RecognizedFoodItem>[],
        needsUserConfirmation: true,
        confirmationReasons: <String>['empty_text'],
      );
    }

    final estimate = await nutritionEstimator.estimate(
      foodName: trimmed,
      servingGrams: servingGrams,
    );
    if (estimate == null) {
      return const FoodRecognitionResult(
        inputType: FoodScanInputType.text,
        items: <RecognizedFoodItem>[],
        needsUserConfirmation: true,
        confirmationReasons: <String>['unrecognized_text'],
      );
    }

    final food =
        estimate.matchedFood ??
        await databaseClient.lookupByQuery(
          estimate.cleanedTitle ?? trimmed,
          allowNetwork: settings.cloudLookupEnabled,
        );
    final hidden = HiddenIngredientDetector.analyze(
      name: estimate.cleanedTitle ?? food.name,
      category: food.category,
    );
    final isHighVariance = HiddenIngredientDetector.isHighVarianceDish(
      estimate.cleanedTitle ?? food.name,
      food.category,
    );
    final confidence = estimate.source == NutritionEstimateSource.onDeviceLlm
        ? 0.78
        : 0.74;
    final reasons = <String>[
      if (confidence < settings.confirmationConfidenceThreshold)
        'low_confidence',
      if (isHighVariance) 'high_variance_dish',
    ];

    return FoodRecognitionResult(
      inputType: FoodScanInputType.text,
      items: <RecognizedFoodItem>[
        RecognizedFoodItem(
          name: estimate.cleanedTitle ?? food.name,
          canonicalDbId: food.effectiveCanonicalDbId,
          estimatedMassG: estimate.servingGrams,
          portionUnit: '${estimate.servingGrams.round()}g',
          confidenceScore: confidence,
          macros: NutritionMacrosProfile(
            calories: estimate.kcal,
            proteinG: estimate.proteinGrams,
            carbsG: estimate.carbsGrams,
            fatG: estimate.fatGrams,
          ),
          hiddenIngredientFlags: hidden.flags,
          suggestedAdjustments: hidden.adjustments,
          matchedFood: food,
        ),
      ],
      needsUserConfirmation: reasons.isNotEmpty,
      confirmationReasons: List<String>.unmodifiable(reasons),
    );
  }

  FoodRecognitionResult _fromOcrResult(FoodOcrResult ocr) {
    final inputType = ocr.type == FoodOcrResultType.recipe
        ? FoodScanInputType.recipe
        : FoodScanInputType.nutritionLabel;
    final reasons = <String>[
      if (!ocr.isComplete) 'incomplete_ocr',
      if (ocr.overallConfidence < settings.confirmationConfidenceThreshold)
        'low_confidence',
    ];

    return FoodRecognitionResult(
      inputType: inputType,
      rawOcrText: ocr.rawText,
      servingsCount: ocr.servingsCount,
      items: <RecognizedFoodItem>[
        RecognizedFoodItem(
          name: ocr.title,
          canonicalDbId: 'ocr:${ocr.type.name}',
          estimatedMassG: ocr.servingGrams,
          portionUnit: ocr.isPer100g ? '100g' : '${ocr.servingGrams.round()}g',
          confidenceScore: ocr.overallConfidence,
          macros: NutritionMacrosProfile(
            calories: ocr.kcal,
            proteinG: ocr.proteinGrams,
            carbsG: ocr.carbsGrams,
            fatG: ocr.fatGrams,
            fiberG: ocr.fiberGrams ?? 0.0,
            sugarG: ocr.sugarGrams ?? 0.0,
            sodiumMg: ocr.sodiumMg ?? 0.0,
          ),
        ),
      ],
      needsUserConfirmation: reasons.isNotEmpty,
      confirmationReasons: List<String>.unmodifiable(reasons),
    );
  }
}
