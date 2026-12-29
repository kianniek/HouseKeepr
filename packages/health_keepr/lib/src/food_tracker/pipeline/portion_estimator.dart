import 'package:flutter/foundation.dart';

import '../models/food_recognition_result.dart';
import '../models/nutrition_food.dart';
import 'vision_provider.dart';

/// Optional depth-map payload for future ARCore Depth API integration.
@immutable
class DepthMapData {
  const DepthMapData({
    required this.width,
    required this.height,
    required this.depthMeters,
  });

  final int width;
  final int height;
  final List<double> depthMeters;
}

/// Estimated portion mass and confidence for a detected food item.
@immutable
class PortionEstimate {
  const PortionEstimate({
    required this.estimatedMassG,
    required this.portionUnit,
    required this.confidenceScore,
    this.flags = const <String>[],
  });

  final double estimatedMassG;
  final String portionUnit;
  final double confidenceScore;
  final List<String> flags;
}

/// Stage-2 contract for estimating portion weight from a detected region
/// (2D RGB heuristics today; extensible to optional [DepthMapData] later).
abstract class PortionEstimator {
  Future<PortionEstimate> estimatePortion({
    required DetectedFoodRegion region,
    required NutritionFood matchedFood,
    DepthMapData? depthMap,
  });
}

/// Heuristic 2D RGB portion estimator using bounding-box area ratio,
/// calibrated [plateDiameterCm], and vessel type (plate vs. shallow/deep bowl vs. cup).
class HeuristicPortionEstimator implements PortionEstimator {
  const HeuristicPortionEstimator({this.plateDiameterCm = 26.0});

  final double plateDiameterCm;

  double get _plateAreaScale {
    final safe = (plateDiameterCm.isFinite && plateDiameterCm > 0)
        ? plateDiameterCm.clamp(15.0, 40.0)
        : 26.0;
    final ratio = safe / 26.0;
    return (ratio * ratio).clamp(0.35, 2.4);
  }

  @override
  Future<PortionEstimate> estimatePortion({
    required DetectedFoodRegion region,
    required NutritionFood matchedFood,
    DepthMapData? depthMap,
  }) async {
    final flags = <String>[];

    // If a VLM/detector provided an explicit gram hint, trust it with moderate confidence.
    if (region.estimatedGramsHint != null &&
        region.estimatedGramsHint!.isFinite &&
        region.estimatedGramsHint! > 0) {
      final vessel = _resolveVessel(region, matchedFood);
      if (vessel == FoodVesselType.deepBowl) {
        flags.add('deep_bowl_depth');
      }
      return PortionEstimate(
        estimatedMassG: region.estimatedGramsHint!.clamp(10.0, 2500.0),
        portionUnit: '${region.estimatedGramsHint!.round()}g',
        confidenceScore: depthMap != null ? 0.85 : 0.72,
        flags: flags,
      );
    }

    final baseGrams = matchedFood.defaultServingGrams > 0
        ? matchedFood.defaultServingGrams
        : 150.0;
    final vessel = _resolveVessel(region, matchedFood);

    var scale = 1.0;
    var confidence = 0.65;

    final box = region.boundingBox;
    if (box != null) {
      final area = box.areaFraction;
      if (area > 0.0) {
        // Assume a single main item fills ~0.35 of a standard 26cm plate frame.
        scale = (area / 0.35).clamp(0.45, 1.85) * _plateAreaScale;
        confidence = 0.68;
      }
    } else if (vessel == FoodVesselType.plate ||
        vessel == FoodVesselType.shallowBowl ||
        vessel == FoodVesselType.deepBowl) {
      scale = _plateAreaScale;
    }

    switch (vessel) {
      case FoodVesselType.deepBowl:
        scale *= 1.15;
        confidence -= 0.14;
        flags.add('deep_bowl_depth');
      case FoodVesselType.shallowBowl:
        scale *= 1.0;
        confidence -= 0.06;
      case FoodVesselType.cup:
        scale *= 1.0;
        confidence += 0.02;
      case FoodVesselType.plate:
      case FoodVesselType.unknown:
        break;
    }

    // Future ARCore Depth API hook: higher confidence when depth map is provided.
    if (depthMap != null && depthMap.depthMeters.isNotEmpty) {
      confidence += 0.18;
    }

    final estimated = (baseGrams * scale).clamp(15.0, 2000.0);
    final label = _portionUnitFor(estimated, matchedFood, vessel);

    return PortionEstimate(
      estimatedMassG: estimated,
      portionUnit: label,
      confidenceScore: confidence.clamp(0.15, 0.95),
      flags: List<String>.unmodifiable(flags),
    );
  }

  static FoodVesselType _resolveVessel(
    DetectedFoodRegion region,
    NutritionFood matchedFood,
  ) {
    if (region.vesselType != FoodVesselType.unknown) {
      return region.vesselType;
    }
    final text = '${region.label} ${matchedFood.name} ${matchedFood.category}'
        .toLowerCase();
    if (RegExp(
      r'\b(soup|ramen|pho|stew|chowder|chili|curry|broth|oatmeal|porridge)\b',
    ).hasMatch(text)) {
      return FoodVesselType.deepBowl;
    }
    if (RegExp(r'\b(salad|slaw|poke|bowl)\b').hasMatch(text)) {
      return FoodVesselType.shallowBowl;
    }
    if (RegExp(
      r'\b(coffee|tea|latte|smoothie|juice|shake|beverage|drink)\b',
    ).hasMatch(text)) {
      return FoodVesselType.cup;
    }
    return FoodVesselType.plate;
  }

  static String _portionUnitFor(
    double grams,
    NutritionFood matchedFood,
    FoodVesselType vessel,
  ) {
    if (vessel == FoodVesselType.deepBowl) {
      return '1 deep bowl (${grams.round()}g)';
    }
    if (vessel == FoodVesselType.shallowBowl) {
      return '1 bowl (${grams.round()}g)';
    }
    if (vessel == FoodVesselType.cup) {
      return '1 cup (${grams.round()}g)';
    }
    if ((grams - matchedFood.defaultServingGrams).abs() < 10 &&
        matchedFood.servingLabel.isNotEmpty) {
      return matchedFood.servingLabel;
    }
    return '${grams.round()}g';
  }
}

/// Detects high-variance dishes and likely hidden high-calorie ingredients,
/// returning structured flags and quick-tap [SuggestedAdjustment]s.
class HiddenIngredientDetector {
  HiddenIngredientDetector._();

  static final RegExp _highVarianceDishPattern = RegExp(
    r'\b(soup|stew|curry|masala|korma|stir[\s-]?fry|salad|slaw|pasta|risotto|noodle|ramen|pho|poke|casserole|sauce|dressing)\b',
    caseSensitive: false,
  );

  static bool isHighVarianceDish(String name, String category) {
    return _highVarianceDishPattern.hasMatch('$name $category');
  }

  static ({List<String> flags, List<SuggestedAdjustment> adjustments}) analyze({
    required String name,
    required String category,
    List<String> existingFlags = const <String>[],
  }) {
    final lower = '$name $category'.toLowerCase();
    final flags = <String>{...existingFlags};
    final adjustments = <SuggestedAdjustment>[];

    if (RegExp(
      r'\b(stir[\s-]?fry|fried|saut[eé]ed|roast(?:ed)?|curry|masala|pasta|rice)\b',
    ).hasMatch(lower)) {
      flags.add('cooking_oil');
      adjustments.add(
        const SuggestedAdjustment(
          id: 'add_cooking_oil_1tbsp',
          label: '+1 tbsp cooking oil',
          deltaGrams: 14,
          deltaMacros: NutritionMacrosProfile(
            calories: 120,
            proteinG: 0,
            carbsG: 0,
            fatG: 14,
          ),
          flag: 'cooking_oil',
        ),
      );
    }

    if (RegExp(
      r'\b(steak|mash|potato|bread|toast|croissant|pancake|waffle|pasta|risotto)\b',
    ).hasMatch(lower)) {
      flags.add('butter');
      adjustments.add(
        const SuggestedAdjustment(
          id: 'add_butter_1tbsp',
          label: '+1 tbsp butter',
          deltaGrams: 14,
          deltaMacros: NutritionMacrosProfile(
            calories: 102,
            proteinG: 0.1,
            carbsG: 0,
            fatG: 11.5,
          ),
          flag: 'butter',
        ),
      );
    }

    if (RegExp(
      r'\b(curry|korma|masala|alfredo|carbonara|creamy|stroganoff|chowder)\b',
    ).hasMatch(lower)) {
      flags.add('creamy_sauce');
      adjustments.add(
        const SuggestedAdjustment(
          id: 'add_creamy_sauce',
          label: '+2 tbsp creamy sauce',
          deltaGrams: 30,
          deltaMacros: NutritionMacrosProfile(
            calories: 90,
            proteinG: 1.5,
            carbsG: 2.5,
            fatG: 8.5,
          ),
          flag: 'creamy_sauce',
        ),
      );
    }

    if (RegExp(r'\b(salad|slaw|caesar|greens)\b').hasMatch(lower)) {
      flags.add('dressing');
      adjustments.add(
        const SuggestedAdjustment(
          id: 'add_dressing_2tbsp',
          label: '+2 tbsp dressing',
          deltaGrams: 30,
          deltaMacros: NutritionMacrosProfile(
            calories: 130,
            proteinG: 0.5,
            carbsG: 2.0,
            fatG: 13.5,
          ),
          flag: 'dressing',
        ),
      );
    }

    if (RegExp(
      r'\b(coffee|latte|tea|smoothie|juice|oatmeal|yogurt|kwark|cereal)\b',
    ).hasMatch(lower)) {
      flags.add('added_sugar');
      adjustments.add(
        const SuggestedAdjustment(
          id: 'add_sugar_1tbsp',
          label: '+1 tbsp sugar / honey',
          deltaGrams: 12,
          deltaMacros: NutritionMacrosProfile(
            calories: 48,
            proteinG: 0,
            carbsG: 12,
            fatG: 0,
          ),
          flag: 'added_sugar',
        ),
      );
    }

    if (flags.contains('deep_bowl_depth')) {
      adjustments.add(
        const SuggestedAdjustment(
          id: 'deep_bowl_plus_100g',
          label: 'Deep bowl (+100g)',
          deltaGrams: 100,
          deltaMacros: NutritionMacrosProfile(
            calories: 110,
            proteinG: 5.0,
            carbsG: 12.0,
            fatG: 4.5,
          ),
          flag: 'deep_bowl_depth',
        ),
      );
    }

    return (
      flags: List<String>.unmodifiable(flags),
      adjustments: List<SuggestedAdjustment>.unmodifiable(adjustments),
    );
  }
}
