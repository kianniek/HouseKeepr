import 'dart:math' as math;

import '../models/exercise.dart';
import '../models/workout_log.dart';
import 'personal_record_service.dart';

/// Supported structural balance ratio systems.
enum StructuralBalanceSystem { poliquin, thibaudeau, atg }

/// Fatigue and recovery status for a single muscle group.
class MuscleFatigueStatus {
  const MuscleFatigueStatus({
    required this.muscle,
    required this.fatiguePercent,
    required this.readinessPercent,
    required this.readyIn,
  });

  final String muscle;
  final double fatiguePercent;
  final double readinessPercent;
  final Duration readyIn;

  bool get isReady => readyIn == Duration.zero;

  String get readyLabel {
    if (isReady) return 'READY';
    final hours = readyIn.inHours;
    if (hours < 24) return 'READY AGAIN in ${hours}h';
    final days = hours ~/ 24;
    final remHours = hours % 24;
    return remHours > 0
        ? 'READY AGAIN in ${days}d ${remHours}h'
        : 'READY AGAIN in ${days}d';
  }
}

/// A single lift comparison inside a structural balance report.
class StructuralBalanceItem {
  const StructuralBalanceItem({
    required this.liftName,
    required this.targetRatio,
    required this.target1RM,
    this.actual1RM,
    this.actualRatio,
    required this.status,
  });

  final String liftName;
  final double targetRatio;
  final double target1RM;
  final double? actual1RM;
  final double? actualRatio;
  final String status; // 'balanced', 'lagging', 'dominant', 'untested'
}

/// Pure Dart analytics and strength calculators for OpenGym.
class OpenGymAnalyticsService {
  const OpenGymAnalyticsService();

  static const List<double> defaultPlatesKg = <double>[
    25,
    20,
    15,
    10,
    5,
    2.5,
    1.25,
  ];

  /// Calculates the plates needed **per side** of a barbell to reach [targetWeight].
  Map<double, int> calculatePlatesPerSide({
    required double targetWeight,
    double barWeight = 20.0,
    List<double> availablePlates = defaultPlatesKg,
  }) {
    final result = <double, int>{};
    if (targetWeight <= barWeight) return result;
    double remainingPerSide = (targetWeight - barWeight) / 2.0;
    final sorted = List<double>.from(availablePlates)
      ..sort((a, b) => b.compareTo(a));

    for (final plate in sorted) {
      if (plate <= 0) continue;
      final count = (remainingPerSide + 1e-6) ~/ plate;
      if (count > 0) {
        result[plate] = count;
        remainingPerSide -= count * plate;
      }
    }
    return result;
  }

  /// Generates a 3-step progressive warm-up ramp for a working weight.
  List<({double weight, int reps})> generateWarmupRamp({
    required double workingWeight,
    double barWeight = 20.0,
  }) {
    if (workingWeight <= barWeight) {
      return <({double weight, int reps})>[(weight: workingWeight, reps: 8)];
    }
    double roundTo25(double v) => (v / 2.5).round() * 2.5;
    return <({double weight, int reps})>[
      (
        weight: roundTo25(workingWeight * 0.45).clamp(barWeight, workingWeight),
        reps: 8,
      ),
      (
        weight: roundTo25(workingWeight * 0.65).clamp(barWeight, workingWeight),
        reps: 5,
      ),
      (
        weight: roundTo25(workingWeight * 0.85).clamp(barWeight, workingWeight),
        reps: 2,
      ),
    ];
  }

  /// Returns the start of the week containing [dt] in local time,
  /// aligned to [weekStartsOn] (`1` = Monday, `6` = Saturday, `7` = Sunday).
  static DateTime startOfWeek(DateTime dt, {int weekStartsOn = 1}) {
    final local = dt.toLocal();
    final utcDate = DateTime.utc(local.year, local.month, local.day);
    final normalizedStart = weekStartsOn.clamp(1, 7);
    final diff = (utcDate.weekday - normalizedStart + 7) % 7;
    return utcDate.subtract(Duration(days: diff));
  }

  static String weekKeyFor(DateTime dt, {int weekStartsOn = 1}) {
    final start = startOfWeek(dt, weekStartsOn: weekStartsOn);
    return '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';
  }

  /// Computes completed working sets per body part over the last [days] days
  /// (or aligned to the current week when [alignToWeek] is true).
  Map<String, int> weeklySetsByBodyPart(
    List<WorkoutLog> history, {
    int days = 7,
    int weekStartsOn = 1,
    bool alignToWeek = false,
    DateTime? now,
    bool countWarmups = false,
  }) {
    final ref = now ?? DateTime.now().toUtc();
    final cutoff = alignToWeek
        ? startOfWeek(ref, weekStartsOn: weekStartsOn)
        : ref.subtract(Duration(days: days));
    final counts = <String, int>{};

    for (final log in history) {
      final dt = DateTime.tryParse(log.startedAt)?.toUtc();
      if (dt == null || dt.isBefore(cutoff)) continue;
      for (final entry in log.entries) {
        final completed = entry.sets
            .where((s) => s.isCompleted && (countWarmups || !s.isWarmup))
            .length;
        if (completed > 0) {
          counts[entry.bodyPart] = (counts[entry.bodyPart] ?? 0) + completed;
        }
      }
    }
    return counts;
  }

  /// Resolves per-muscle credit weights for [entry] using [exercise] metadata:
  /// - Explicit `muscleWeights` (including explicit `0` overrides) take precedence.
  /// - Otherwise primary `target` (or `entry.bodyPart`) gets `1.0`,
  ///   and each muscle in `secondaryMuscles` gets `0.4`.
  Map<String, double> muscleWeightsForEntry(
    WorkoutEntry entry, {
    Exercise? exercise,
  }) {
    if (exercise != null && exercise.muscleWeights.isNotEmpty) {
      return Map<String, double>.from(exercise.muscleWeights);
    }
    final weights = <String, double>{};
    final primary = (exercise != null && exercise.target.isNotEmpty)
        ? exercise.target
        : entry.bodyPart;
    if (primary.isNotEmpty) {
      weights[primary.toLowerCase()] = 1.0;
    }
    if (exercise != null) {
      for (final sec in exercise.secondaryMuscles) {
        final key = sec.toLowerCase();
        if (key.isEmpty || weights.containsKey(key)) continue;
        weights[key] = 0.4;
      }
    }
    return weights;
  }

  /// Computes fractional muscle set credit (`1.0` primary, `0.4` secondary,
  /// `0` explicit) over the current week or rolling [days] window.
  Map<String, double> weeklyMuscleCredit(
    List<WorkoutLog> history, {
    List<Exercise> exercises = const <Exercise>[],
    int days = 7,
    int weekStartsOn = 1,
    bool alignToWeek = true,
    DateTime? now,
    bool countWarmups = false,
  }) {
    final ref = now ?? DateTime.now().toUtc();
    final cutoff = alignToWeek
        ? startOfWeek(ref, weekStartsOn: weekStartsOn)
        : ref.subtract(Duration(days: days));
    final byId = <String, Exercise>{for (final e in exercises) e.id: e};
    final credits = <String, double>{};

    for (final log in history) {
      final dt = DateTime.tryParse(log.startedAt)?.toUtc();
      if (dt == null || dt.isBefore(cutoff)) continue;
      for (final entry in log.entries) {
        final completedCount = entry.sets
            .where((s) => s.isCompleted && (countWarmups || !s.isWarmup))
            .length;
        if (completedCount == 0) continue;
        final weights = muscleWeightsForEntry(
          entry,
          exercise: byId[entry.exerciseId],
        );
        for (final w in weights.entries) {
          if (w.value <= 0) continue;
          credits[w.key] = (credits[w.key] ?? 0) + completedCount * w.value;
        }
      }
    }
    return credits;
  }

  /// Computes exponential muscle fatigue decay & `READY AGAIN` countdowns.
  Map<String, MuscleFatigueStatus> muscleFatigueAndReadiness(
    List<WorkoutLog> history, {
    List<Exercise> exercises = const <Exercise>[],
    DateTime? now,
    double readyThreshold = 20.0,
    double halfLifeHours = 24.0,
  }) {
    final ref = (now ?? DateTime.now().toUtc()).toUtc();
    final byId = <String, Exercise>{for (final e in exercises) e.id: e};
    final rawFatigue = <String, double>{};
    final decayRate = math.ln2 / math.max(1.0, halfLifeHours);

    for (final log in history) {
      final dt = DateTime.tryParse(log.startedAt)?.toUtc();
      if (dt == null || dt.isAfter(ref)) continue;
      final hoursSince = ref.difference(dt).inMinutes / 60.0;
      if (hoursSince > halfLifeHours * 7) continue;
      final decay = math.exp(-decayRate * hoursSince);

      for (final entry in log.entries) {
        final workSets = entry.sets
            .where((s) => s.isCompleted && !s.isWarmup)
            .length;
        if (workSets == 0) continue;
        final weights = muscleWeightsForEntry(
          entry,
          exercise: byId[entry.exerciseId],
        );
        // Each working set adds ~15% acute fatigue before decay.
        for (final w in weights.entries) {
          if (w.value <= 0) continue;
          final load = workSets * 15.0 * w.value * decay;
          rawFatigue[w.key] = (rawFatigue[w.key] ?? 0) + load;
        }
      }
    }

    final result = <String, MuscleFatigueStatus>{};
    for (final entry in rawFatigue.entries) {
      final fatigue = entry.value.clamp(0.0, 100.0);
      final readiness = (100.0 - fatigue).clamp(0.0, 100.0);
      Duration readyIn = Duration.zero;
      if (fatigue > readyThreshold && readyThreshold > 0) {
        final hoursNeeded = math.log(fatigue / readyThreshold) / decayRate;
        readyIn = Duration(minutes: (hoursNeeded * 60).ceil());
      }
      result[entry.key] = MuscleFatigueStatus(
        muscle: entry.key,
        fatiguePercent: fatigue,
        readinessPercent: readiness,
        readyIn: readyIn,
      );
    }
    return result;
  }

  /// Strength retention multiplier (`1.0` -> `0.5` floor) based on inactivity.
  double strengthDecayFactor(
    int daysSinceLastTrained, {
    int graceDays = 7,
    double halfLifeDays = 30.0,
  }) {
    if (daysSinceLastTrained <= graceDays) return 1.0;
    final overdue = daysSinceLastTrained - graceDays;
    final decay = 0.5 + 0.5 * math.exp(-math.ln2 * overdue / halfLifeDays);
    return decay.clamp(0.5, 1.0);
  }

  /// Computes per-exercise strength retention (`1.0` -> `0.5` floor) from [history].
  Map<String, double> exerciseStrengthRetention(
    List<WorkoutLog> history, {
    DateTime? now,
    int graceDays = 7,
    double halfLifeDays = 30.0,
  }) {
    final ref = (now ?? DateTime.now().toUtc()).toUtc();
    final lastTrained = <String, DateTime>{};
    for (final log in history) {
      final dt = DateTime.tryParse(log.startedAt)?.toUtc();
      if (dt == null || dt.isAfter(ref)) continue;
      for (final entry in log.entries) {
        final hasCompleted = entry.sets.any(
          (s) => s.isCompleted && !s.isWarmup,
        );
        if (!hasCompleted) continue;
        final prev = lastTrained[entry.exerciseId];
        if (prev == null || dt.isAfter(prev)) {
          lastTrained[entry.exerciseId] = dt;
        }
      }
    }
    return <String, double>{
      for (final e in lastTrained.entries)
        e.key: strengthDecayFactor(
          ref.difference(e.value).inDays,
          graceDays: graceDays,
          halfLifeDays: halfLifeDays,
        ),
    };
  }

  /// Calculates Structural Balance (`Poliquin`, `Thibaudeau`, `ATG`) ratios
  /// anchored to the user's Back Squat (or estimated from Squat/Bench).
  List<StructuralBalanceItem> calculateStructuralBalance(
    List<WorkoutLog> history, {
    StructuralBalanceSystem system = StructuralBalanceSystem.poliquin,
    String oneRmFormula = 'epley',
  }) {
    final bestByName = <String, double>{};
    for (final log in history) {
      for (final entry in log.entries) {
        final key = entry.exerciseName.toLowerCase();
        for (final set in entry.sets) {
          if (!set.isCompleted || set.isWarmup) continue;
          final e1rm = OneRmEstimator.estimate(
            set.weight,
            set.totalReps,
            formula: oneRmFormula,
          );
          if (e1rm != null && e1rm > (bestByName[key] ?? 0)) {
            bestByName[key] = e1rm;
          }
        }
      }
    }

    double? findBest(List<String> keywords) {
      double? best;
      for (final entry in bestByName.entries) {
        if (keywords.any((kw) => entry.key.contains(kw))) {
          if (best == null || entry.value > best) best = entry.value;
        }
      }
      return best;
    }

    final squat1rm =
        findBest(const <String>['back squat', 'barbell squat', 'squat']) ??
        ((findBest(const <String>['bench press']) ?? 0) / 0.75);
    if (squat1rm <= 0) return const <StructuralBalanceItem>[];

    final specs = switch (system) {
      StructuralBalanceSystem.poliquin =>
        <({String name, double ratio, List<String> keywords})>[
          (
            name: 'Back Squat',
            ratio: 1.0,
            keywords: <String>['back squat', 'barbell squat'],
          ),
          (name: 'Front Squat', ratio: 0.85, keywords: <String>['front squat']),
          (
            name: 'Barbell Bench Press',
            ratio: 0.75,
            keywords: <String>['bench press'],
          ),
          (
            name: 'Incline Bench Press',
            ratio: 0.63,
            keywords: <String>['incline'],
          ),
          (
            name: 'Overhead Press',
            ratio: 0.45,
            keywords: <String>['overhead press', 'military press'],
          ),
          (
            name: 'Barbell Row',
            ratio: 0.60,
            keywords: <String>['bent-over row', 'barbell row'],
          ),
          (
            name: 'Barbell Curl',
            ratio: 0.33,
            keywords: <String>['barbell curl'],
          ),
        ],
      StructuralBalanceSystem.thibaudeau =>
        <({String name, double ratio, List<String> keywords})>[
          (
            name: 'Back Squat',
            ratio: 1.0,
            keywords: <String>['back squat', 'barbell squat'],
          ),
          (name: 'Front Squat', ratio: 0.85, keywords: <String>['front squat']),
          (
            name: 'Deadlift',
            ratio: 1.20,
            keywords: <String>['barbell deadlift', 'deadlift'],
          ),
          (
            name: 'Barbell Bench Press',
            ratio: 0.75,
            keywords: <String>['bench press'],
          ),
          (
            name: 'Overhead Press',
            ratio: 0.50,
            keywords: <String>['overhead press'],
          ),
          (
            name: 'Barbell Row',
            ratio: 0.68,
            keywords: <String>['bent-over row', 'barbell row'],
          ),
        ],
      StructuralBalanceSystem.atg =>
        <({String name, double ratio, List<String> keywords})>[
          (
            name: 'Back Squat',
            ratio: 1.0,
            keywords: <String>['back squat', 'barbell squat'],
          ),
          (
            name: 'ATG Split Squat',
            ratio: 0.50,
            keywords: <String>['split squat', 'lunge'],
          ),
          (
            name: 'Romanian Deadlift',
            ratio: 0.75,
            keywords: <String>['romanian deadlift', 'leg curl'],
          ),
          (
            name: 'Incline Dumbbell Press',
            ratio: 0.55,
            keywords: <String>['incline'],
          ),
          (
            name: 'Pull-Up',
            ratio: 0.65,
            keywords: <String>['pull-up', 'chin-up'],
          ),
        ],
    };

    return specs.map((spec) {
      final actual = findBest(spec.keywords);
      final target1rm = squat1rm * spec.ratio;
      final actualRatio = actual != null ? actual / squat1rm : null;
      String status = 'untested';
      if (actual != null) {
        final diff = actual / target1rm;
        if (diff < 0.90) {
          status = 'lagging';
        } else if (diff > 1.10) {
          status = 'dominant';
        } else {
          status = 'balanced';
        }
      }
      return StructuralBalanceItem(
        liftName: spec.name,
        targetRatio: spec.ratio,
        target1RM: target1rm,
        actual1RM: actual,
        actualRatio: actualRatio,
        status: status,
      );
    }).toList();
  }

  /// Computes current and longest consecutive-week training streaks,
  /// honoring [weekStartsOn] (`1`=Mon, `6`=Sat, `7`=Sun) and protected
  /// [streakFreezes] / [sickTravelWeeks].
  ({int currentWeeks, int longestWeeks}) weeklyStreak(
    List<WorkoutLog> history, {
    int weekStartsOn = 1,
    List<String> streakFreezes = const <String>[],
    List<String> sickTravelWeeks = const <String>[],
    DateTime? now,
  }) {
    if (history.isEmpty) return (currentWeeks: 0, longestWeeks: 0);

    DateTime? parseWeekKey(String key) {
      final parts = key.split('-');
      if (parts.length != 3) return null;
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final day = int.tryParse(parts[2]);
      if (year == null || month == null || day == null) return null;
      return DateTime.utc(year, month, day);
    }

    String formatKey(DateTime dt) =>
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

    final trainedWeeks = <String>{};
    for (final log in history) {
      final dt = DateTime.tryParse(log.startedAt);
      if (dt != null) {
        trainedWeeks.add(weekKeyFor(dt, weekStartsOn: weekStartsOn));
      }
    }
    if (trainedWeeks.isEmpty) return (currentWeeks: 0, longestWeeks: 0);

    final protectedWeeks = <String>{
      ...streakFreezes.where((k) => parseWeekKey(k) != null),
      ...sickTravelWeeks.where((k) => parseWeekKey(k) != null),
    };
    final activeWeeks = <String>{...trainedWeeks, ...protectedWeeks};

    final sorted = activeWeeks.toList()..sort();
    int longest = 0;
    int run = 0;
    DateTime? prevDate;
    for (final key in sorted) {
      final curr = parseWeekKey(key);
      if (curr == null) continue;
      final isTrained = trainedWeeks.contains(key);
      if (prevDate == null || curr.difference(prevDate).inDays == 7) {
        if (isTrained) run++;
      } else {
        run = isTrained ? 1 : 0;
      }
      if (run > longest) longest = run;
      prevDate = curr;
    }

    final ref = now ?? DateTime.now();
    final refLocal = ref.toLocal();
    final refPrevWeek = DateTime(
      refLocal.year,
      refLocal.month,
      refLocal.day - 7,
    );
    final thisWeek = weekKeyFor(refLocal, weekStartsOn: weekStartsOn);
    final lastWeek = weekKeyFor(refPrevWeek, weekStartsOn: weekStartsOn);
    int current = 0;
    if (activeWeeks.contains(thisWeek) || activeWeeks.contains(lastWeek)) {
      var cursor = activeWeeks.contains(thisWeek)
          ? parseWeekKey(thisWeek)
          : parseWeekKey(lastWeek);
      while (cursor != null && activeWeeks.contains(formatKey(cursor))) {
        if (trainedWeeks.contains(formatKey(cursor))) {
          current++;
        }
        cursor = DateTime.utc(cursor.year, cursor.month, cursor.day - 7);
      }
    }
    return (currentWeeks: current, longestWeeks: longest);
  }
}
