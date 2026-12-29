import 'package:flutter/foundation.dart';

import 'nutrition_food.dart';

/// Input pipeline route selected by `FoodInputRouter`.
enum FoodScanInputType {
  platedMeal('plated_meal'),
  nutritionLabel('nutrition_label'),
  barcode('barcode'),
  recipe('recipe'),
  text('text');

  const FoodScanInputType(this.wireValue);
  final String wireValue;

  static FoodScanInputType fromWireValue(String? raw) {
    for (final value in FoodScanInputType.values) {
      if (value.wireValue == raw || value.name == raw) return value;
    }
    return FoodScanInputType.platedMeal;
  }
}

/// Complete macro + micronutrient payload matching the pipeline output contract.
@immutable
class NutritionMacrosProfile {
  const NutritionMacrosProfile({
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.fiberG = 0.0,
    this.sugarG = 0.0,
    this.sodiumMg = 0.0,
  });

  static const NutritionMacrosProfile zero = NutritionMacrosProfile(
    calories: 0.0,
    proteinG: 0.0,
    carbsG: 0.0,
    fatG: 0.0,
  );

  factory NutritionMacrosProfile.fromNutritionMacros(NutritionMacros macros) {
    return NutritionMacrosProfile(
      calories: _sanitize(macros.kcal),
      proteinG: _sanitize(macros.proteinGrams),
      carbsG: _sanitize(macros.carbsGrams),
      fatG: _sanitize(macros.fatGrams),
      fiberG: _sanitize(macros.fiberGrams),
      sugarG: _sanitize(macros.sugarGrams),
      sodiumMg: _sanitize(macros.sodiumMg),
    );
  }

  factory NutritionMacrosProfile.fromJson(Map<String, dynamic> json) {
    return NutritionMacrosProfile(
      calories: _readDouble(json['calories'] ?? json['kcal']),
      proteinG: _readDouble(json['protein_g'] ?? json['proteinGrams']),
      carbsG: _readDouble(json['carbs_g'] ?? json['carbsGrams']),
      fatG: _readDouble(json['fat_g'] ?? json['fatGrams']),
      fiberG: _readDouble(json['fiber_g'] ?? json['fiberGrams']),
      sugarG: _readDouble(json['sugar_g'] ?? json['sugarGrams']),
      sodiumMg: _readDouble(json['sodium_mg'] ?? json['sodiumMg']),
    );
  }

  final double calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;
  final double sugarG;
  final double sodiumMg;

  NutritionMacrosProfile operator +(NutritionMacrosProfile other) {
    return NutritionMacrosProfile(
      calories: _sanitize(calories + other.calories),
      proteinG: _sanitize(proteinG + other.proteinG),
      carbsG: _sanitize(carbsG + other.carbsG),
      fatG: _sanitize(fatG + other.fatG),
      fiberG: _sanitize(fiberG + other.fiberG),
      sugarG: _sanitize(sugarG + other.sugarG),
      sodiumMg: _sanitize(sodiumMg + other.sodiumMg),
    );
  }

  NutritionMacrosProfile scale(double factor) {
    if (!factor.isFinite || factor <= 0) return zero;
    return NutritionMacrosProfile(
      calories: _sanitize(calories * factor),
      proteinG: _sanitize(proteinG * factor),
      carbsG: _sanitize(carbsG * factor),
      fatG: _sanitize(fatG * factor),
      fiberG: _sanitize(fiberG * factor),
      sugarG: _sanitize(sugarG * factor),
      sodiumMg: _sanitize(sodiumMg * factor),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'calories': calories,
    'protein_g': proteinG,
    'carbs_g': carbsG,
    'fat_g': fatG,
    'fiber_g': fiberG,
    'sugar_g': sugarG,
    'sodium_mg': sodiumMg,
  };

  static double _sanitize(double v) => (!v.isFinite || v < 0) ? 0.0 : v;

  static double _readDouble(Object? raw) {
    if (raw is num) return _sanitize(raw.toDouble());
    if (raw is String) {
      final parsed = double.tryParse(raw.trim().replaceAll(',', '.'));
      if (parsed != null) return _sanitize(parsed);
    }
    return 0.0;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NutritionMacrosProfile &&
        other.calories == calories &&
        other.proteinG == proteinG &&
        other.carbsG == carbsG &&
        other.fatG == fatG &&
        other.fiberG == fiberG &&
        other.sugarG == sugarG &&
        other.sodiumMg == sodiumMg;
  }

  @override
  int get hashCode =>
      Object.hash(calories, proteinG, carbsG, fatG, fiberG, sugarG, sodiumMg);
}

/// Optional quick-tap modifier surfaced in `FoodConfirmationSheet`.
@immutable
class SuggestedAdjustment {
  const SuggestedAdjustment({
    required this.id,
    required this.label,
    required this.deltaMacros,
    this.deltaGrams = 0.0,
    this.flag,
    this.defaultApplied = false,
  });

  factory SuggestedAdjustment.fromJson(Map<String, dynamic> json) {
    final rawMacros = json['delta_macros'];
    final macros = rawMacros is Map<String, dynamic>
        ? NutritionMacrosProfile.fromJson(rawMacros)
        : rawMacros is Map
        ? NutritionMacrosProfile.fromJson(Map<String, dynamic>.from(rawMacros))
        : NutritionMacrosProfile.zero;
    final rawDeltaGrams = json['delta_grams'];
    return SuggestedAdjustment(
      id: (json['id'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
      deltaGrams: rawDeltaGrams is num ? rawDeltaGrams.toDouble() : 0.0,
      deltaMacros: macros,
      flag: json['flag'] is String ? json['flag'] as String : null,
      defaultApplied: json['default_applied'] == true,
    );
  }

  final String id;
  final String label;
  final double deltaGrams;
  final NutritionMacrosProfile deltaMacros;
  final String? flag;
  final bool defaultApplied;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'label': label,
    'delta_grams': deltaGrams,
    'delta_macros': deltaMacros.toJson(),
    if (flag != null) 'flag': flag,
    if (defaultApplied) 'default_applied': defaultApplied,
  };
}

/// Single food item recognized by any pipeline path.
@immutable
class RecognizedFoodItem {
  const RecognizedFoodItem({
    required this.name,
    required this.canonicalDbId,
    required this.estimatedMassG,
    required this.portionUnit,
    required this.confidenceScore,
    required this.macros,
    this.hiddenIngredientFlags = const <String>[],
    this.suggestedAdjustments = const <SuggestedAdjustment>[],
    this.matchedFood,
  });

  factory RecognizedFoodItem.fromJson(Map<String, dynamic> json) {
    final rawMacros = json['macros'];
    final macros = rawMacros is Map<String, dynamic>
        ? NutritionMacrosProfile.fromJson(rawMacros)
        : rawMacros is Map
        ? NutritionMacrosProfile.fromJson(Map<String, dynamic>.from(rawMacros))
        : NutritionMacrosProfile.zero;
    final rawFlags = json['hidden_ingredient_flags'];
    final rawAdjustments = json['suggested_adjustments'];
    final rawFood = json['matched_food'];

    return RecognizedFoodItem(
      name: (json['name'] ?? '').toString().trim(),
      canonicalDbId: (json['canonical_db_id'] ?? 'catalog:unknown').toString(),
      estimatedMassG: json['estimated_mass_g'] is num
          ? (json['estimated_mass_g'] as num).toDouble().clamp(0.0, 10000.0)
          : 100.0,
      portionUnit: (json['portion_unit'] ?? '100g').toString(),
      confidenceScore: json['confidence_score'] is num
          ? (json['confidence_score'] as num).toDouble().clamp(0.0, 1.0)
          : 0.0,
      macros: macros,
      hiddenIngredientFlags: rawFlags is List
          ? List<String>.unmodifiable(rawFlags.map((e) => e.toString()))
          : const <String>[],
      suggestedAdjustments: rawAdjustments is List
          ? List<SuggestedAdjustment>.unmodifiable(
              rawAdjustments.whereType<Map>().map(
                (e) =>
                    SuggestedAdjustment.fromJson(Map<String, dynamic>.from(e)),
              ),
            )
          : const <SuggestedAdjustment>[],
      matchedFood: rawFood is Map
          ? NutritionFood.fromJson(Map<String, dynamic>.from(rawFood))
          : null,
    );
  }

  final String name;
  final String canonicalDbId;
  final double estimatedMassG;
  final String portionUnit;
  final double confidenceScore;
  final NutritionMacrosProfile macros;
  final List<String> hiddenIngredientFlags;
  final List<SuggestedAdjustment> suggestedAdjustments;
  final NutritionFood? matchedFood;

  RecognizedFoodItem copyWith({
    String? name,
    String? canonicalDbId,
    double? estimatedMassG,
    String? portionUnit,
    double? confidenceScore,
    NutritionMacrosProfile? macros,
    List<String>? hiddenIngredientFlags,
    List<SuggestedAdjustment>? suggestedAdjustments,
    NutritionFood? matchedFood,
  }) {
    return RecognizedFoodItem(
      name: name ?? this.name,
      canonicalDbId: canonicalDbId ?? this.canonicalDbId,
      estimatedMassG: estimatedMassG ?? this.estimatedMassG,
      portionUnit: portionUnit ?? this.portionUnit,
      confidenceScore: confidenceScore ?? this.confidenceScore,
      macros: macros ?? this.macros,
      hiddenIngredientFlags:
          hiddenIngredientFlags ?? this.hiddenIngredientFlags,
      suggestedAdjustments: suggestedAdjustments ?? this.suggestedAdjustments,
      matchedFood: matchedFood ?? this.matchedFood,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'canonical_db_id': canonicalDbId,
    'estimated_mass_g': estimatedMassG,
    'portion_unit': portionUnit,
    'confidence_score': confidenceScore,
    'macros': macros.toJson(),
    'hidden_ingredient_flags': hiddenIngredientFlags,
    'suggested_adjustments': suggestedAdjustments
        .map((a) => a.toJson())
        .toList(growable: false),
    if (matchedFood != null) 'matched_food': matchedFood!.toJson(),
  };
}

/// Strict immutable output contract produced by `FoodInputRouter`.
@immutable
class FoodRecognitionResult {
  const FoodRecognitionResult({
    required this.inputType,
    required this.items,
    required this.needsUserConfirmation,
    this.confirmationReasons = const <String>[],
    this.rawOcrText,
    this.servingsCount = 1,
    this.barcode,
  });

  factory FoodRecognitionResult.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final rawReasons = json['confirmation_reasons'];
    return FoodRecognitionResult(
      inputType: FoodScanInputType.fromWireValue(
        json['input_type']?.toString(),
      ),
      items: rawItems is List
          ? List<RecognizedFoodItem>.unmodifiable(
              rawItems.whereType<Map>().map(
                (e) =>
                    RecognizedFoodItem.fromJson(Map<String, dynamic>.from(e)),
              ),
            )
          : const <RecognizedFoodItem>[],
      needsUserConfirmation: json['needs_user_confirmation'] == true,
      confirmationReasons: rawReasons is List
          ? List<String>.unmodifiable(rawReasons.map((e) => e.toString()))
          : const <String>[],
      rawOcrText: json['raw_ocr_text'] is String
          ? json['raw_ocr_text'] as String
          : null,
      servingsCount: json['servings_count'] is num
          ? (json['servings_count'] as num).toInt().clamp(1, 50)
          : 1,
      barcode: json['barcode'] is String ? json['barcode'] as String : null,
    );
  }

  final FoodScanInputType inputType;
  final List<RecognizedFoodItem> items;
  final bool needsUserConfirmation;
  final List<String> confirmationReasons;
  final String? rawOcrText;
  final int servingsCount;
  final String? barcode;

  /// Summed macros across all recognized items.
  NutritionMacrosProfile get totalMacros =>
      items.fold(NutritionMacrosProfile.zero, (sum, item) => sum + item.macros);

  /// Average confidence score across all recognized items (`0.0` if empty).
  double get averageConfidence {
    if (items.isEmpty) return 0.0;
    final total = items.fold<double>(
      0.0,
      (sum, item) => sum + item.confidenceScore,
    );
    return (total / items.length).clamp(0.0, 1.0);
  }

  /// Union of all hidden ingredient flags across recognized items.
  List<String> get allHiddenIngredientFlags {
    final seen = <String>{};
    for (final item in items) {
      seen.addAll(item.hiddenIngredientFlags);
    }
    return List<String>.unmodifiable(seen);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'input_type': inputType.wireValue,
    'items': items.map((i) => i.toJson()).toList(growable: false),
    'needs_user_confirmation': needsUserConfirmation,
    if (confirmationReasons.isNotEmpty)
      'confirmation_reasons': confirmationReasons,
    if (rawOcrText != null) 'raw_ocr_text': rawOcrText,
    'servings_count': servingsCount,
    if (barcode != null) 'barcode': barcode,
  };
}
