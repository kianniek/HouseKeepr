import 'package:flutter/foundation.dart';

import '../../contracts/health_record_metadata.dart';
import 'meal_type.dart';
import 'nutrition_food.dart';

/// Persisted meal entry stored locally under `moduleId = 'food_tracker'`.
@immutable
class MealLog with HealthRecordMetadata {
  const MealLog({
    required this.id,
    required this.foodName,
    this.foodId,
    required this.mealType,
    required this.servingGrams,
    required this.kcal,
    required this.proteinGrams,
    required this.carbsGrams,
    required this.fatGrams,
    this.fiberGrams,
    this.sugarGrams,
    this.sodiumMg,
    this.canonicalDbId,
    this.confidenceScore,
    this.hiddenIngredientFlags = const <String>[],
    required this.loggedAt,
    this.healthConnectId,
    this.sourcePackage,
    this.rawNoteText,
    this.estimationSource,
    required this.updatedAt,
    required this.isSynced,
  });

  /// Creates a new [MealLog] with generated UUID v4 [id] and UTC timestamps.
  factory MealLog.create({
    required String foodName,
    String? foodId,
    required MealType mealType,
    required double servingGrams,
    required double kcal,
    required double proteinGrams,
    required double carbsGrams,
    required double fatGrams,
    double? fiberGrams,
    double? sugarGrams,
    double? sodiumMg,
    String? canonicalDbId,
    double? confidenceScore,
    List<String> hiddenIngredientFlags = const <String>[],
    DateTime? loggedAt,
    String? healthConnectId,
    String? sourcePackage,
    String? rawNoteText,
    String? estimationSource,
  }) {
    final nowIso = HealthRecordMetadata.nowUtcIso();
    final loggedIso = (loggedAt ?? DateTime.now()).toUtc().toIso8601String();
    return MealLog(
      id: HealthRecordMetadata.generateId(),
      foodName: foodName.trim(),
      foodId: foodId,
      mealType: mealType,
      servingGrams: _sanitizeNonNegativeFinite(servingGrams),
      kcal: _sanitizeNonNegativeFinite(kcal),
      proteinGrams: _sanitizeNonNegativeFinite(proteinGrams),
      carbsGrams: _sanitizeNonNegativeFinite(carbsGrams),
      fatGrams: _sanitizeNonNegativeFinite(fatGrams),
      fiberGrams: fiberGrams != null
          ? _sanitizeNonNegativeFinite(fiberGrams)
          : null,
      sugarGrams: sugarGrams != null
          ? _sanitizeNonNegativeFinite(sugarGrams)
          : null,
      sodiumMg: sodiumMg != null ? _sanitizeNonNegativeFinite(sodiumMg) : null,
      canonicalDbId: canonicalDbId != null && canonicalDbId.trim().isNotEmpty
          ? canonicalDbId.trim()
          : null,
      confidenceScore: confidenceScore != null && confidenceScore.isFinite
          ? confidenceScore.clamp(0.0, 1.0)
          : null,
      hiddenIngredientFlags: hiddenIngredientFlags.isEmpty
          ? const <String>[]
          : List<String>.unmodifiable(hiddenIngredientFlags),
      loggedAt: loggedIso,
      healthConnectId: healthConnectId,
      sourcePackage: sourcePackage,
      rawNoteText: rawNoteText,
      estimationSource: estimationSource,
      updatedAt: nowIso,
      isSynced: false,
    );
  }

  /// Creates a [MealLog] scaled from a [NutritionFood] profile.
  factory MealLog.fromNutritionFood({
    required NutritionFood food,
    required MealType mealType,
    double? servingGrams,
    DateTime? loggedAt,
    String? healthConnectId,
  }) {
    final grams =
        (servingGrams != null && servingGrams.isFinite && servingGrams > 0)
        ? servingGrams
        : food.defaultServingGrams;
    final macros = food.macrosForGrams(grams);
    return MealLog.create(
      foodName: food.name,
      foodId: food.id.isEmpty ? null : food.id,
      mealType: mealType,
      servingGrams: _sanitizeNonNegativeFinite(macros.servingGrams),
      kcal: _sanitizeNonNegativeFinite(macros.kcal),
      proteinGrams: _sanitizeNonNegativeFinite(macros.proteinGrams),
      carbsGrams: _sanitizeNonNegativeFinite(macros.carbsGrams),
      fatGrams: _sanitizeNonNegativeFinite(macros.fatGrams),
      fiberGrams: macros.fiberGrams > 0 ? macros.fiberGrams : null,
      sugarGrams: macros.sugarGrams > 0 ? macros.sugarGrams : null,
      sodiumMg: macros.sodiumMg > 0 ? macros.sodiumMg : null,
      canonicalDbId: food.canonicalDbId,
      loggedAt: loggedAt,
      healthConnectId: healthConnectId,
    );
  }

  factory MealLog.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = (rawId is String && rawId.isNotEmpty)
        ? rawId
        : HealthRecordMetadata.generateId();
    final rawUpdatedAt = json['updatedAt'];
    final updatedAt = (rawUpdatedAt is String && rawUpdatedAt.isNotEmpty)
        ? rawUpdatedAt
        : HealthRecordMetadata.nowUtcIso();
    final rawLoggedAt = json['loggedAt'];
    final loggedAt = (rawLoggedAt is String && rawLoggedAt.isNotEmpty)
        ? rawLoggedAt
        : updatedAt;
    final rawFoodName = json['foodName'];
    final rawFoodId = json['foodId'];
    final rawMealType = json['mealType'];
    final rawHealthConnectId = json['healthConnectId'];
    final rawSourcePackage = json['sourcePackage'];
    final rawNoteText = json['rawNoteText'];
    final rawEstimationSource = json['estimationSource'];
    final rawCanonicalDbId = json['canonicalDbId'];
    final rawConfidenceScore = json['confidenceScore'];
    final rawHiddenFlags = json['hiddenIngredientFlags'];
    final rawIsSynced = json['isSynced'];

    return MealLog(
      id: id,
      foodName: (rawFoodName is String ? rawFoodName : '').trim(),
      foodId: rawFoodId is String ? rawFoodId : null,
      mealType: MealType.fromString(rawMealType is String ? rawMealType : null),
      servingGrams: _readDouble(json['servingGrams']),
      kcal: _readDouble(json['kcal']),
      proteinGrams: _readDouble(json['proteinGrams']),
      carbsGrams: _readDouble(json['carbsGrams']),
      fatGrams: _readDouble(json['fatGrams']),
      fiberGrams: json.containsKey('fiberGrams')
          ? _readOptionalDouble(json['fiberGrams'])
          : null,
      sugarGrams: json.containsKey('sugarGrams')
          ? _readOptionalDouble(json['sugarGrams'])
          : null,
      sodiumMg: json.containsKey('sodiumMg')
          ? _readOptionalDouble(json['sodiumMg'])
          : null,
      canonicalDbId:
          rawCanonicalDbId is String && rawCanonicalDbId.trim().isNotEmpty
          ? rawCanonicalDbId.trim()
          : null,
      confidenceScore: rawConfidenceScore is num && rawConfidenceScore.isFinite
          ? rawConfidenceScore.toDouble().clamp(0.0, 1.0)
          : null,
      hiddenIngredientFlags: rawHiddenFlags is List
          ? List<String>.unmodifiable(
              rawHiddenFlags
                  .map((e) => e.toString().trim())
                  .where((e) => e.isNotEmpty),
            )
          : const <String>[],
      loggedAt: loggedAt,
      healthConnectId: rawHealthConnectId is String ? rawHealthConnectId : null,
      sourcePackage: rawSourcePackage is String && rawSourcePackage.isNotEmpty
          ? rawSourcePackage
          : null,
      rawNoteText: rawNoteText is String ? rawNoteText : null,
      estimationSource: rawEstimationSource is String
          ? rawEstimationSource
          : null,
      updatedAt: updatedAt,
      isSynced: rawIsSynced is bool ? rawIsSynced : false,
    );
  }

  @override
  final String id;
  final String foodName;
  final String? foodId;
  final MealType mealType;
  final double servingGrams;
  final double kcal;
  final double proteinGrams;
  final double carbsGrams;
  final double fatGrams;
  final double? fiberGrams;
  final double? sugarGrams;
  final double? sodiumMg;
  final String? canonicalDbId;
  final double? confidenceScore;
  final List<String> hiddenIngredientFlags;
  final String loggedAt;
  final String? healthConnectId;
  final String? sourcePackage;
  final String? rawNoteText;
  final String? estimationSource;
  @override
  final String updatedAt;
  @override
  final bool isSynced;

  /// Parses [loggedAt] in local time, or `null` if invalid.
  DateTime? get loggedAtLocal => DateTime.tryParse(loggedAt)?.toLocal();

  /// Whether this meal was imported from an external Health Connect app.
  bool get isExternal => sourcePackage != null && sourcePackage!.isNotEmpty;

  /// Returns `true` if [loggedAt] falls on the same local calendar day as [date].
  bool isOnLocalDate(DateTime date) {
    final local = loggedAtLocal;
    if (local == null) return false;
    final target = date.toLocal();
    return local.year == target.year &&
        local.month == target.month &&
        local.day == target.day;
  }

  /// Returns an updated copy with [updatedAt] refreshed by default.
  MealLog copyWith({
    String? id,
    String? foodName,
    String? foodId,
    bool clearFoodId = false,
    MealType? mealType,
    double? servingGrams,
    double? kcal,
    double? proteinGrams,
    double? carbsGrams,
    double? fatGrams,
    double? fiberGrams,
    double? sugarGrams,
    double? sodiumMg,
    String? canonicalDbId,
    bool clearCanonicalDbId = false,
    double? confidenceScore,
    bool clearConfidenceScore = false,
    List<String>? hiddenIngredientFlags,
    String? loggedAt,
    String? healthConnectId,
    bool clearHealthConnectId = false,
    String? sourcePackage,
    bool clearSourcePackage = false,
    String? rawNoteText,
    bool clearRawNoteText = false,
    String? estimationSource,
    bool clearEstimationSource = false,
    String? updatedAt,
    bool? isSynced,
  }) {
    final String resolvedUpdatedAt;
    if (updatedAt != null) {
      resolvedUpdatedAt = updatedAt;
    } else {
      final now = DateTime.now().toUtc();
      final previous = DateTime.tryParse(this.updatedAt)?.toUtc();
      if (previous != null && !now.isAfter(previous)) {
        resolvedUpdatedAt = previous
            .add(const Duration(microseconds: 1))
            .toIso8601String();
      } else {
        resolvedUpdatedAt = now.toIso8601String();
      }
    }

    return MealLog(
      id: id ?? this.id,
      foodName: foodName ?? this.foodName,
      foodId: clearFoodId ? null : (foodId ?? this.foodId),
      mealType: mealType ?? this.mealType,
      servingGrams: servingGrams != null
          ? _sanitizeNonNegativeFinite(servingGrams)
          : this.servingGrams,
      kcal: kcal != null ? _sanitizeNonNegativeFinite(kcal) : this.kcal,
      proteinGrams: proteinGrams != null
          ? _sanitizeNonNegativeFinite(proteinGrams)
          : this.proteinGrams,
      carbsGrams: carbsGrams != null
          ? _sanitizeNonNegativeFinite(carbsGrams)
          : this.carbsGrams,
      fatGrams: fatGrams != null
          ? _sanitizeNonNegativeFinite(fatGrams)
          : this.fatGrams,
      fiberGrams: fiberGrams != null
          ? _sanitizeNonNegativeFinite(fiberGrams)
          : this.fiberGrams,
      sugarGrams: sugarGrams != null
          ? _sanitizeNonNegativeFinite(sugarGrams)
          : this.sugarGrams,
      sodiumMg: sodiumMg != null
          ? _sanitizeNonNegativeFinite(sodiumMg)
          : this.sodiumMg,
      canonicalDbId: clearCanonicalDbId
          ? null
          : (canonicalDbId ?? this.canonicalDbId),
      confidenceScore: clearConfidenceScore
          ? null
          : (confidenceScore != null && confidenceScore.isFinite
                ? confidenceScore.clamp(0.0, 1.0)
                : this.confidenceScore),
      hiddenIngredientFlags: hiddenIngredientFlags != null
          ? List<String>.unmodifiable(hiddenIngredientFlags)
          : this.hiddenIngredientFlags,
      loggedAt: loggedAt ?? this.loggedAt,
      healthConnectId: clearHealthConnectId
          ? null
          : (healthConnectId ?? this.healthConnectId),
      sourcePackage: clearSourcePackage
          ? null
          : (sourcePackage ?? this.sourcePackage),
      rawNoteText: clearRawNoteText ? null : (rawNoteText ?? this.rawNoteText),
      estimationSource: clearEstimationSource
          ? null
          : (estimationSource ?? this.estimationSource),
      updatedAt: resolvedUpdatedAt,
      isSynced: isSynced ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    'foodName': foodName,
    if (foodId != null) 'foodId': foodId,
    'mealType': mealType.name,
    'servingGrams': servingGrams,
    'kcal': kcal,
    'proteinGrams': proteinGrams,
    'carbsGrams': carbsGrams,
    'fatGrams': fatGrams,
    if (fiberGrams != null) 'fiberGrams': fiberGrams,
    if (sugarGrams != null) 'sugarGrams': sugarGrams,
    if (sodiumMg != null) 'sodiumMg': sodiumMg,
    if (canonicalDbId != null) 'canonicalDbId': canonicalDbId,
    if (confidenceScore != null) 'confidenceScore': confidenceScore,
    if (hiddenIngredientFlags.isNotEmpty)
      'hiddenIngredientFlags': hiddenIngredientFlags,
    'loggedAt': loggedAt,
    if (healthConnectId != null) 'healthConnectId': healthConnectId,
    if (sourcePackage != null) 'sourcePackage': sourcePackage,
    if (rawNoteText != null) 'rawNoteText': rawNoteText,
    if (estimationSource != null) 'estimationSource': estimationSource,
  };

  static double _sanitizeNonNegativeFinite(double value) {
    if (value.isNaN || value <= 0) return 0.0;
    return value.isFinite ? value : double.maxFinite;
  }

  static double _readDouble(Object? raw) {
    if (raw is num) {
      final value = raw.toDouble();
      return (value.isFinite && value > 0) ? value : 0.0;
    }
    if (raw is String) {
      final parsed = double.tryParse(raw.trim());
      if (parsed != null && parsed.isFinite && parsed > 0) return parsed;
    }
    return 0.0;
  }

  static double? _readOptionalDouble(Object? raw) {
    if (raw == null) return null;
    if (raw is num) {
      final value = raw.toDouble();
      return (value.isFinite && value >= 0) ? value : null;
    }
    if (raw is String) {
      final parsed = double.tryParse(raw.trim());
      if (parsed != null && parsed.isFinite && parsed >= 0) return parsed;
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MealLog &&
        other.id == id &&
        other.foodName == foodName &&
        other.foodId == foodId &&
        other.mealType == mealType &&
        other.servingGrams == servingGrams &&
        other.kcal == kcal &&
        other.proteinGrams == proteinGrams &&
        other.carbsGrams == carbsGrams &&
        other.fatGrams == fatGrams &&
        other.fiberGrams == fiberGrams &&
        other.sugarGrams == sugarGrams &&
        other.sodiumMg == sodiumMg &&
        other.canonicalDbId == canonicalDbId &&
        other.confidenceScore == confidenceScore &&
        listEquals(other.hiddenIngredientFlags, hiddenIngredientFlags) &&
        other.loggedAt == loggedAt &&
        other.healthConnectId == healthConnectId &&
        other.sourcePackage == sourcePackage &&
        other.rawNoteText == rawNoteText &&
        other.estimationSource == estimationSource &&
        other.updatedAt == updatedAt &&
        other.isSynced == isSynced;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    foodName,
    foodId,
    mealType,
    servingGrams,
    kcal,
    proteinGrams,
    carbsGrams,
    fatGrams,
    fiberGrams,
    sugarGrams,
    sodiumMg,
    canonicalDbId,
    confidenceScore,
    Object.hashAll(hiddenIngredientFlags),
    loggedAt,
    healthConnectId,
    sourcePackage,
    rawNoteText,
    estimationSource,
    updatedAt,
    isSynced,
  ]);
}
