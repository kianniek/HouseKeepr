import 'package:flutter/foundation.dart';

import 'meal_log.dart';
import 'nutrition_targets.dart';

/// Aggregated nutrition totals for a single calendar day in a trends range.
@immutable
class DailyTrendPoint {
  const DailyTrendPoint({
    required this.date,
    required this.kcal,
    required this.proteinGrams,
    required this.carbsGrams,
    required this.fatGrams,
    required this.hasLogs,
    required this.inZone,
  });

  final DateTime date;
  final double kcal;
  final double proteinGrams;
  final double carbsGrams;
  final double fatGrams;
  final bool hasLogs;
  final bool inZone;
}

/// Multi-day calorie/macro trends, weekly averages, streak, and adherence summary.
@immutable
class NutritionTrendsSummary {
  const NutritionTrendsSummary({
    required this.days,
    required this.dailyPoints,
    required this.loggedDaysCount,
    required this.averageKcal,
    required this.averageProteinGrams,
    required this.averageCarbsGrams,
    required this.averageFatGrams,
    required this.loggingStreakDays,
    required this.zoneAdherencePercent,
    required this.targets,
  });

  factory NutritionTrendsSummary.compute({
    required List<MealLog> logs,
    required NutritionTargets targets,
    required int days,
    DateTime? endDate,
  }) {
    final safeDays = days < 1 ? 1 : days;
    final endLocal = (endDate ?? DateTime.now()).toLocal();
    final normalizedEnd = DateTime(endLocal.year, endLocal.month, endLocal.day);

    final byDay = <DateTime, ({double kcal, double p, double c, double f})>{};
    for (final log in logs) {
      final dt = log.loggedAtLocal;
      if (dt == null) continue;
      final key = DateTime(dt.year, dt.month, dt.day);
      final prev = byDay[key] ?? (kcal: 0.0, p: 0.0, c: 0.0, f: 0.0);
      byDay[key] = (
        kcal: prev.kcal + log.kcal,
        p: prev.p + log.proteinGrams,
        c: prev.c + log.carbsGrams,
        f: prev.f + log.fatGrams,
      );
    }

    final points = <DailyTrendPoint>[];
    var totalKcal = 0.0;
    var totalP = 0.0;
    var totalC = 0.0;
    var totalF = 0.0;
    var loggedDays = 0;
    var inZoneDays = 0;

    for (var i = safeDays - 1; i >= 0; i--) {
      final day = normalizedEnd.subtract(Duration(days: i));
      final entry = byDay[day];
      final hasLogs = entry != null;
      final kcal = entry?.kcal ?? 0.0;
      final inZone =
          hasLogs && kcal >= targets.kcalZoneMin && kcal <= targets.kcalZoneMax;
      if (hasLogs) {
        loggedDays++;
        totalKcal += kcal;
        totalP += entry.p;
        totalC += entry.c;
        totalF += entry.f;
        if (inZone) inZoneDays++;
      }
      points.add(
        DailyTrendPoint(
          date: day,
          kcal: kcal,
          proteinGrams: entry?.p ?? 0.0,
          carbsGrams: entry?.c ?? 0.0,
          fatGrams: entry?.f ?? 0.0,
          hasLogs: hasLogs,
          inZone: inZone,
        ),
      );
    }

    // Consecutive logging streak ending on normalizedEnd (or yesterday if today is empty).
    var streak = 0;
    var cursor = normalizedEnd;
    if (!byDay.containsKey(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (byDay.containsKey(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final divisor = loggedDays > 0 ? loggedDays : 1;
    final adherence = loggedDays > 0 ? (inZoneDays / loggedDays) * 100.0 : 0.0;

    return NutritionTrendsSummary(
      days: safeDays,
      dailyPoints: List<DailyTrendPoint>.unmodifiable(points),
      loggedDaysCount: loggedDays,
      averageKcal: loggedDays > 0 ? totalKcal / divisor : 0.0,
      averageProteinGrams: loggedDays > 0 ? totalP / divisor : 0.0,
      averageCarbsGrams: loggedDays > 0 ? totalC / divisor : 0.0,
      averageFatGrams: loggedDays > 0 ? totalF / divisor : 0.0,
      loggingStreakDays: streak,
      zoneAdherencePercent: adherence,
      targets: targets,
    );
  }

  final int days;
  final List<DailyTrendPoint> dailyPoints;
  final int loggedDaysCount;
  final double averageKcal;
  final double averageProteinGrams;
  final double averageCarbsGrams;
  final double averageFatGrams;
  final int loggingStreakDays;
  final double zoneAdherencePercent;
  final NutritionTargets targets;
}
