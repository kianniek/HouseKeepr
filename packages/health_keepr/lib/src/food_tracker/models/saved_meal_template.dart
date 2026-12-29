import 'package:flutter/foundation.dart';

import '../../contracts/health_record_metadata.dart';
import 'meal_log.dart';
import 'meal_type.dart';

/// A single food line inside a [SavedMealTemplate].
@immutable
class SavedMealTemplateItem {
  const SavedMealTemplateItem({
    required this.foodName,
    this.foodId,
    required this.servingGrams,
    required this.kcal,
    required this.proteinGrams,
    required this.carbsGrams,
    required this.fatGrams,
    this.fiberGrams,
    this.sugarGrams,
    this.sodiumMg,
    this.canonicalDbId,
  });

  factory SavedMealTemplateItem.fromMealLog(MealLog log) {
    return SavedMealTemplateItem(
      foodName: log.foodName,
      foodId: log.foodId,
      servingGrams: log.servingGrams,
      kcal: log.kcal,
      proteinGrams: log.proteinGrams,
      carbsGrams: log.carbsGrams,
      fatGrams: log.fatGrams,
      fiberGrams: log.fiberGrams,
      sugarGrams: log.sugarGrams,
      sodiumMg: log.sodiumMg,
      canonicalDbId: log.canonicalDbId,
    );
  }

  factory SavedMealTemplateItem.fromJson(Map<String, dynamic> json) {
    return SavedMealTemplateItem(
      foodName: (json['foodName'] ?? '').toString().trim(),
      foodId: json['foodId'] is String ? json['foodId'] as String : null,
      servingGrams: _readNonNegative(json['servingGrams']),
      kcal: _readNonNegative(json['kcal']),
      proteinGrams: _readNonNegative(json['proteinGrams']),
      carbsGrams: _readNonNegative(json['carbsGrams']),
      fatGrams: _readNonNegative(json['fatGrams']),
      fiberGrams: _readOptionalNonNegative(json['fiberGrams']),
      sugarGrams: _readOptionalNonNegative(json['sugarGrams']),
      sodiumMg: _readOptionalNonNegative(json['sodiumMg']),
      canonicalDbId: json['canonicalDbId'] is String
          ? json['canonicalDbId'] as String
          : null,
    );
  }

  final String foodName;
  final String? foodId;
  final double servingGrams;
  final double kcal;
  final double proteinGrams;
  final double carbsGrams;
  final double fatGrams;
  final double? fiberGrams;
  final double? sugarGrams;
  final double? sodiumMg;
  final String? canonicalDbId;

  MealLog toMealLog({required MealType mealType, DateTime? loggedAt}) {
    return MealLog.create(
      foodName: foodName,
      foodId: foodId,
      mealType: mealType,
      servingGrams: servingGrams,
      kcal: kcal,
      proteinGrams: proteinGrams,
      carbsGrams: carbsGrams,
      fatGrams: fatGrams,
      fiberGrams: fiberGrams,
      sugarGrams: sugarGrams,
      sodiumMg: sodiumMg,
      canonicalDbId: canonicalDbId,
      loggedAt: loggedAt,
      estimationSource: 'template',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'foodName': foodName,
    if (foodId != null) 'foodId': foodId,
    'servingGrams': servingGrams,
    'kcal': kcal,
    'proteinGrams': proteinGrams,
    'carbsGrams': carbsGrams,
    'fatGrams': fatGrams,
    if (fiberGrams != null) 'fiberGrams': fiberGrams,
    if (sugarGrams != null) 'sugarGrams': sugarGrams,
    if (sodiumMg != null) 'sodiumMg': sodiumMg,
    if (canonicalDbId != null) 'canonicalDbId': canonicalDbId,
  };

  static double _readNonNegative(Object? raw) {
    if (raw is num && raw.isFinite && raw > 0) return raw.toDouble();
    return 0.0;
  }

  static double? _readOptionalNonNegative(Object? raw) {
    if (raw == null) return null;
    if (raw is num && raw.isFinite && raw >= 0) return raw.toDouble();
    return null;
  }
}

/// Reusable multi-item meal template stored locally in `saved_meal_templates`.
@immutable
class SavedMealTemplate with HealthRecordMetadata {
  const SavedMealTemplate({
    required this.id,
    required this.name,
    required this.defaultMealType,
    required this.items,
    required this.updatedAt,
    required this.isSynced,
  });

  factory SavedMealTemplate.create({
    required String name,
    required MealType defaultMealType,
    required List<SavedMealTemplateItem> items,
  }) {
    return SavedMealTemplate(
      id: HealthRecordMetadata.generateId(),
      name: name.trim(),
      defaultMealType: defaultMealType,
      items: List<SavedMealTemplateItem>.unmodifiable(items),
      updatedAt: HealthRecordMetadata.nowUtcIso(),
      isSynced: false,
    );
  }

  factory SavedMealTemplate.fromMealLogs({
    required String name,
    required MealType mealType,
    required List<MealLog> logs,
  }) {
    return SavedMealTemplate.create(
      name: name,
      defaultMealType: mealType,
      items: logs.map(SavedMealTemplateItem.fromMealLog).toList(),
    );
  }

  factory SavedMealTemplate.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawUpdatedAt = json['updatedAt'];
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map(
                (e) => SavedMealTemplateItem.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList(growable: false)
        : const <SavedMealTemplateItem>[];
    return SavedMealTemplate(
      id: rawId is String && rawId.isNotEmpty
          ? rawId
          : HealthRecordMetadata.generateId(),
      name: (json['name'] ?? '').toString().trim(),
      defaultMealType: MealType.fromString(json['defaultMealType']?.toString()),
      items: List<SavedMealTemplateItem>.unmodifiable(items),
      updatedAt: rawUpdatedAt is String && rawUpdatedAt.isNotEmpty
          ? rawUpdatedAt
          : HealthRecordMetadata.nowUtcIso(),
      isSynced: json['isSynced'] == true,
    );
  }

  @override
  final String id;
  final String name;
  final MealType defaultMealType;
  final List<SavedMealTemplateItem> items;
  @override
  final String updatedAt;
  @override
  final bool isSynced;

  double get totalKcal => items.fold<double>(0.0, (s, i) => s + i.kcal);
  double get totalProteinGrams =>
      items.fold<double>(0.0, (s, i) => s + i.proteinGrams);
  double get totalCarbsGrams =>
      items.fold<double>(0.0, (s, i) => s + i.carbsGrams);
  double get totalFatGrams => items.fold<double>(0.0, (s, i) => s + i.fatGrams);

  List<MealLog> toMealLogs({MealType? mealType, DateTime? loggedAt}) {
    final resolvedType = mealType ?? defaultMealType;
    return items
        .map(
          (item) => item.toMealLog(mealType: resolvedType, loggedAt: loggedAt),
        )
        .toList(growable: false);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    'name': name,
    'defaultMealType': defaultMealType.name,
    'items': items.map((i) => i.toJson()).toList(growable: false),
  };
}
