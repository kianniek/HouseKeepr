import 'package:flutter/foundation.dart';

import 'meal_log.dart';
import 'meal_type.dart';
import 'nutrition_targets.dart';

/// Aggregated daily calorie, macro, and meal-type summary for a local day.
@immutable
class DailyNutritionSummary {
  const DailyNutritionSummary({
    required this.date,
    required this.dailyKcalGoal,
    NutritionTargets? targets,
    required this.totalKcal,
    required this.totalProteinGrams,
    required this.totalCarbsGrams,
    required this.totalFatGrams,
    this.totalFiberGrams = 0.0,
    this.totalSugarGrams = 0.0,
    this.totalSodiumMg = 0.0,
    required this.mealsByType,
    required this.kcalByMealType,
    this.activeBurnedKcal = 0.0,
    this.adjustGoalWithActiveCalories = false,
  }) : _targets = targets;

  /// Aggregates [logs] matching [date]'s local calendar day into all 4 [MealType] buckets.
  factory DailyNutritionSummary.fromMealLogs({
    required DateTime date,
    required List<MealLog> logs,
    double dailyKcalGoal = 2000.0,
    NutritionTargets? targets,
    double activeBurnedKcal = 0.0,
    bool adjustGoalWithActiveCalories = false,
  }) {
    final localDate = date.toLocal();
    final normalizedDay = DateTime(
      localDate.year,
      localDate.month,
      localDate.day,
    );

    final buckets = <MealType, List<MealLog>>{
      for (final type in MealType.values) type: <MealLog>[],
    };
    final kcalTotals = <MealType, double>{
      for (final type in MealType.values) type: 0.0,
    };

    var totalKcal = 0.0;
    var totalProtein = 0.0;
    var totalCarbs = 0.0;
    var totalFat = 0.0;
    var totalFiber = 0.0;
    var totalSugar = 0.0;
    var totalSodium = 0.0;

    for (final log in logs) {
      if (!log.isOnLocalDate(normalizedDay)) continue;
      buckets[log.mealType]!.add(log);
      kcalTotals[log.mealType] = (kcalTotals[log.mealType] ?? 0.0) + log.kcal;
      totalKcal += log.kcal;
      totalProtein += log.proteinGrams;
      totalCarbs += log.carbsGrams;
      totalFat += log.fatGrams;
      totalFiber += log.fiberGrams ?? 0.0;
      totalSugar += log.sugarGrams ?? 0.0;
      totalSodium += log.sodiumMg ?? 0.0;
    }

    for (final type in MealType.values) {
      buckets[type]!.sort((a, b) {
        final aTime = a.loggedAtLocal;
        final bTime = b.loggedAtLocal;
        if (aTime != null && bTime != null) {
          return aTime.compareTo(bTime);
        }
        if (aTime != null) return -1;
        if (bTime != null) return 1;
        return a.loggedAt.compareTo(b.loggedAt);
      });
    }

    final sanitizedGoal = (targets?.dailyKcalGoal ?? dailyKcalGoal);
    final effectiveGoal = (sanitizedGoal.isFinite && sanitizedGoal > 0)
        ? sanitizedGoal
        : 0.0;
    final effectiveTargets =
        targets ??
        NutritionTargets(
          dailyKcalGoal: effectiveGoal > 0
              ? effectiveGoal
              : NutritionTargets.defaultDailyKcalGoal,
        );

    final sanitizedBurned = (activeBurnedKcal.isFinite && activeBurnedKcal > 0)
        ? activeBurnedKcal
        : 0.0;

    return DailyNutritionSummary(
      date: normalizedDay,
      dailyKcalGoal: effectiveGoal,
      targets: effectiveTargets,
      totalKcal: totalKcal,
      totalProteinGrams: totalProtein,
      totalCarbsGrams: totalCarbs,
      totalFatGrams: totalFat,
      totalFiberGrams: totalFiber,
      totalSugarGrams: totalSugar,
      totalSodiumMg: totalSodium,
      mealsByType:
          Map<MealType, List<MealLog>>.unmodifiable(<MealType, List<MealLog>>{
            for (final type in MealType.values)
              type: List<MealLog>.unmodifiable(buckets[type]!),
          }),
      kcalByMealType: Map<MealType, double>.unmodifiable(kcalTotals),
      activeBurnedKcal: sanitizedBurned,
      adjustGoalWithActiveCalories: adjustGoalWithActiveCalories,
    );
  }

  final DateTime date;
  final double dailyKcalGoal;
  final NutritionTargets? _targets;
  final double totalKcal;
  final double totalProteinGrams;
  final double totalCarbsGrams;
  final double totalFatGrams;
  final double totalFiberGrams;
  final double totalSugarGrams;
  final double totalSodiumMg;
  final Map<MealType, List<MealLog>> mealsByType;
  final Map<MealType, double> kcalByMealType;
  final double activeBurnedKcal;
  final bool adjustGoalWithActiveCalories;

  /// Effective daily calorie goal, optionally including [activeBurnedKcal].
  double get effectiveDailyKcalGoal => adjustGoalWithActiveCalories
      ? dailyKcalGoal + activeBurnedKcal
      : dailyKcalGoal;

  /// Net calories for the day (`totalKcal - activeBurnedKcal`).
  double get netKcal => totalKcal - activeBurnedKcal;

  NutritionTargets get targets =>
      _targets ??
      NutritionTargets(
        dailyKcalGoal: dailyKcalGoal > 0
            ? dailyKcalGoal
            : NutritionTargets.defaultDailyKcalGoal,
      );

  double get kcalZoneMin => adjustGoalWithActiveCalories
      ? targets.kcalZoneMin + activeBurnedKcal
      : targets.kcalZoneMin;
  double get kcalZoneMax => adjustGoalWithActiveCalories
      ? targets.kcalZoneMax + activeBurnedKcal
      : targets.kcalZoneMax;
  double get carbsGoalGrams => targets.carbsGoalGrams;
  double get fatGoalGrams => targets.fatGoalGrams;
  double get proteinGoalGrams => targets.proteinGoalGrams;

  bool get isUnderTarget => totalKcal < kcalZoneMin;
  bool get isOnTarget => totalKcal >= kcalZoneMin && totalKcal <= kcalZoneMax;
  bool get isOverTarget => totalKcal > kcalZoneMax;

  double get carbsProgress => _macroProgress(totalCarbsGrams, carbsGoalGrams);
  double get fatProgress => _macroProgress(totalFatGrams, fatGoalGrams);
  double get proteinProgress =>
      _macroProgress(totalProteinGrams, proteinGoalGrams);

  static double _macroProgress(double total, double goal) {
    if (!goal.isFinite || goal <= 0 || !total.isFinite) return 0.0;
    return (total / goal).clamp(0.0, 1.0);
  }

  /// Remaining calories before reaching [effectiveDailyKcalGoal] (negative when over).
  double get remainingKcal => effectiveDailyKcalGoal - totalKcal;

  /// Calories above [effectiveDailyKcalGoal], or `0.0` if at or under goal.
  double get overageKcal => totalKcal > effectiveDailyKcalGoal
      ? totalKcal - effectiveDailyKcalGoal
      : 0.0;

  /// Clamped progress in `[0.0, 1.0]` toward [effectiveDailyKcalGoal].
  double get goalProgress {
    if (!effectiveDailyKcalGoal.isFinite ||
        effectiveDailyKcalGoal <= 0 ||
        !totalKcal.isFinite) {
      return 0.0;
    }
    final ratio = totalKcal / effectiveDailyKcalGoal;
    if (!ratio.isFinite) return totalKcal > 0 ? 1.0 : 0.0;
    return ratio.clamp(0.0, 1.0);
  }

  /// Whether [totalKcal] exceeds a positive [effectiveDailyKcalGoal].
  bool get isOverGoal =>
      effectiveDailyKcalGoal.isFinite &&
      effectiveDailyKcalGoal > 0 &&
      totalKcal.isFinite &&
      totalKcal > effectiveDailyKcalGoal;

  /// Total logged meals across all [MealType] buckets.
  int get mealCount =>
      mealsByType.values.fold<int>(0, (sum, bucket) => sum + bucket.length);

  /// All meals for [type] in chronological order.
  List<MealLog> logsForMealType(MealType type) =>
      mealsByType[type] ?? const <MealLog>[];

  /// Total kcal logged under [type].
  double kcalForMealType(MealType type) => kcalByMealType[type] ?? 0.0;
}
