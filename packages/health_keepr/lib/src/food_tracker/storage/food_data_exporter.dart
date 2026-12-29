import 'dart:convert';

import '../models/hydration_entry.dart';
import '../models/meal_log.dart';
import '../models/nutrition_food.dart';
import '../models/nutrition_targets.dart';
import '../models/saved_meal_template.dart';

/// Parsed full backup payload produced by [FoodDataExporter.importFullBackupJson].
class FoodTrackerBackupBundle {
  const FoodTrackerBackupBundle({
    required this.mealLogs,
    required this.customFoods,
    required this.templates,
    required this.hydrationEntries,
    this.targets,
  });

  final List<MealLog> mealLogs;
  final List<NutritionFood> customFoods;
  final List<SavedMealTemplate> templates;
  final List<HydrationEntry> hydrationEntries;
  final NutritionTargets? targets;
}

/// Pure-Dart CSV and JSON backup exporter/importer for Food Trackr.
class FoodDataExporter {
  FoodDataExporter._();

  static const int backupSchemaVersion = 1;

  /// Exports [logs] as RFC 4180 CSV including micronutrient and recognition metadata.
  static String exportMealLogsCsv(List<MealLog> logs) {
    final buffer = StringBuffer();
    buffer.writeln(
      'id,loggedAt,mealType,foodName,servingGrams,kcal,proteinGrams,carbsGrams,'
      'fatGrams,fiberGrams,sugarGrams,sodiumMg,canonicalDbId,confidenceScore,'
      'hiddenIngredientFlags,sourcePackage',
    );
    for (final log in logs) {
      final row = <String>[
        log.id,
        log.loggedAt,
        log.mealType.name,
        log.foodName,
        log.servingGrams.toStringAsFixed(1),
        log.kcal.toStringAsFixed(1),
        log.proteinGrams.toStringAsFixed(1),
        log.carbsGrams.toStringAsFixed(1),
        log.fatGrams.toStringAsFixed(1),
        log.fiberGrams?.toStringAsFixed(1) ?? '',
        log.sugarGrams?.toStringAsFixed(1) ?? '',
        log.sodiumMg?.toStringAsFixed(1) ?? '',
        log.canonicalDbId ?? '',
        log.confidenceScore?.toStringAsFixed(3) ?? '',
        log.hiddenIngredientFlags.join('|'),
        log.sourcePackage ?? '',
      ];
      buffer.writeln(row.map(_escapeCsv).join(','));
    }
    return buffer.toString();
  }

  /// Exports all Food Trackr user data into a formatted JSON backup string.
  static String exportFullBackupJson({
    required List<MealLog> logs,
    required List<NutritionFood> customFoods,
    required List<SavedMealTemplate> templates,
    required NutritionTargets targets,
    required List<HydrationEntry> hydration,
  }) {
    final payload = <String, dynamic>{
      'module': 'food_tracker',
      'schemaVersion': backupSchemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'targets': targets.toJson(),
      'mealLogs': logs.map((l) => l.toJson()).toList(growable: false),
      'customFoods': customFoods.map((f) => f.toJson()).toList(growable: false),
      'templates': templates.map((t) => t.toJson()).toList(growable: false),
      'hydrationEntries': hydration
          .map((h) => h.toJson())
          .toList(growable: false),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Validates and parses a JSON backup created by [exportFullBackupJson].
  static FoodTrackerBackupBundle importFullBackupJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('Backup JSON must be an object.');
    }
    final map = Map<String, dynamic>.from(decoded);
    final rawLogs = map['mealLogs'];
    final rawFoods = map['customFoods'];
    final rawTemplates = map['templates'];
    final rawHydration = map['hydrationEntries'];
    final rawTargets = map['targets'];

    return FoodTrackerBackupBundle(
      mealLogs: rawLogs is List
          ? rawLogs
                .whereType<Map>()
                .map((e) => MealLog.fromJson(Map<String, dynamic>.from(e)))
                .toList(growable: false)
          : const <MealLog>[],
      customFoods: rawFoods is List
          ? rawFoods
                .whereType<Map>()
                .map(
                  (e) => NutritionFood.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList(growable: false)
          : const <NutritionFood>[],
      templates: rawTemplates is List
          ? rawTemplates
                .whereType<Map>()
                .map(
                  (e) =>
                      SavedMealTemplate.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList(growable: false)
          : const <SavedMealTemplate>[],
      hydrationEntries: rawHydration is List
          ? rawHydration
                .whereType<Map>()
                .map(
                  (e) => HydrationEntry.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList(growable: false)
          : const <HydrationEntry>[],
      targets: rawTargets is Map
          ? NutritionTargets.fromJson(Map<String, dynamic>.from(rawTargets))
          : null,
    );
  }

  static String _escapeCsv(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
