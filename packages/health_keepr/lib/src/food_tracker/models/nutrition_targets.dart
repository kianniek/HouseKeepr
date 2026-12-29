import 'package:flutter/foundation.dart';

/// Daily calorie target, on-target calorie zone, macronutrient, and micronutrient goals.
@immutable
class NutritionTargets {
  const NutritionTargets({
    this.dailyKcalGoal = defaultDailyKcalGoal,
    double? kcalZoneMin,
    double? kcalZoneMax,
    this.carbsGoalGrams = defaultCarbsGoalGrams,
    this.fatGoalGrams = defaultFatGoalGrams,
    this.proteinGoalGrams = defaultProteinGoalGrams,
    this.fiberGoalGrams = defaultFiberGoalGrams,
    this.sugarLimitGrams = defaultSugarLimitGrams,
    this.sodiumLimitMg = defaultSodiumLimitMg,
  }) : kcalZoneMin =
           kcalZoneMin ??
           (dailyKcalGoal > 100.0 ? dailyKcalGoal - 100.0 : dailyKcalGoal),
       kcalZoneMax = kcalZoneMax ?? (dailyKcalGoal + 100.0);

  static const double defaultDailyKcalGoal = 2000.0;
  static const double defaultCarbsGoalGrams = 225.0;
  static const double defaultFatGoalGrams = 80.0;
  static const double defaultProteinGoalGrams = 160.0;
  static const double defaultFiberGoalGrams = 28.0;
  static const double defaultSugarLimitGrams = 50.0;
  static const double defaultSodiumLimitMg = 2300.0;

  final double dailyKcalGoal;
  final double kcalZoneMin;
  final double kcalZoneMax;
  final double carbsGoalGrams;
  final double fatGoalGrams;
  final double proteinGoalGrams;
  final double fiberGoalGrams;
  final double sugarLimitGrams;
  final double sodiumLimitMg;

  NutritionTargets copyWith({
    double? dailyKcalGoal,
    double? kcalZoneMin,
    double? kcalZoneMax,
    double? carbsGoalGrams,
    double? fatGoalGrams,
    double? proteinGoalGrams,
    double? fiberGoalGrams,
    double? sugarLimitGrams,
    double? sodiumLimitMg,
  }) {
    return NutritionTargets(
      dailyKcalGoal: dailyKcalGoal ?? this.dailyKcalGoal,
      kcalZoneMin: kcalZoneMin ?? this.kcalZoneMin,
      kcalZoneMax: kcalZoneMax ?? this.kcalZoneMax,
      carbsGoalGrams: carbsGoalGrams ?? this.carbsGoalGrams,
      fatGoalGrams: fatGoalGrams ?? this.fatGoalGrams,
      proteinGoalGrams: proteinGoalGrams ?? this.proteinGoalGrams,
      fiberGoalGrams: fiberGoalGrams ?? this.fiberGoalGrams,
      sugarLimitGrams: sugarLimitGrams ?? this.sugarLimitGrams,
      sodiumLimitMg: sodiumLimitMg ?? this.sodiumLimitMg,
    );
  }

  factory NutritionTargets.fromJson(Map<String, dynamic> json) {
    final goal = _readPositive(json['dailyKcalGoal']) ?? defaultDailyKcalGoal;
    final defaultMin = goal > 100.0 ? goal - 100.0 : goal;
    final defaultMax = goal + 100.0;
    final rawMin = _readPositive(json['kcalZoneMin']) ?? defaultMin;
    final rawMax = _readPositive(json['kcalZoneMax']) ?? defaultMax;
    final zoneMin = rawMin <= rawMax ? rawMin : rawMax;
    final zoneMax = rawMax >= rawMin ? rawMax : rawMin;
    return NutritionTargets(
      dailyKcalGoal: goal,
      kcalZoneMin: zoneMin,
      kcalZoneMax: zoneMax,
      carbsGoalGrams:
          _readPositive(json['carbsGoalGrams']) ?? defaultCarbsGoalGrams,
      fatGoalGrams: _readPositive(json['fatGoalGrams']) ?? defaultFatGoalGrams,
      proteinGoalGrams:
          _readPositive(json['proteinGoalGrams']) ?? defaultProteinGoalGrams,
      fiberGoalGrams:
          _readPositive(json['fiberGoalGrams']) ?? defaultFiberGoalGrams,
      sugarLimitGrams:
          _readPositive(json['sugarLimitGrams']) ?? defaultSugarLimitGrams,
      sodiumLimitMg:
          _readPositive(json['sodiumLimitMg']) ?? defaultSodiumLimitMg,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'dailyKcalGoal': dailyKcalGoal,
      'kcalZoneMin': kcalZoneMin,
      'kcalZoneMax': kcalZoneMax,
      'carbsGoalGrams': carbsGoalGrams,
      'fatGoalGrams': fatGoalGrams,
      'proteinGoalGrams': proteinGoalGrams,
      'fiberGoalGrams': fiberGoalGrams,
      'sugarLimitGrams': sugarLimitGrams,
      'sodiumLimitMg': sodiumLimitMg,
    };
  }

  static double? _readPositive(dynamic raw) {
    if (raw is! num) return null;
    final value = raw.toDouble();
    if (!value.isFinite || value <= 0) return null;
    return value;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NutritionTargets &&
        other.dailyKcalGoal == dailyKcalGoal &&
        other.kcalZoneMin == kcalZoneMin &&
        other.kcalZoneMax == kcalZoneMax &&
        other.carbsGoalGrams == carbsGoalGrams &&
        other.fatGoalGrams == fatGoalGrams &&
        other.proteinGoalGrams == proteinGoalGrams &&
        other.fiberGoalGrams == fiberGoalGrams &&
        other.sugarLimitGrams == sugarLimitGrams &&
        other.sodiumLimitMg == sodiumLimitMg;
  }

  @override
  int get hashCode => Object.hash(
    dailyKcalGoal,
    kcalZoneMin,
    kcalZoneMax,
    carbsGoalGrams,
    fatGoalGrams,
    proteinGoalGrams,
    fiberGoalGrams,
    sugarLimitGrams,
    sodiumLimitMg,
  );
}
