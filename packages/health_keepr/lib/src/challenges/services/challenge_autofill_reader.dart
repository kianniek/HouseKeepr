import '../../contracts/health_data_store.dart';
import '../../food_tracker/storage/food_tracker_repository.dart';
import '../models/challenge_daily_log.dart';
import '../models/challenge_goal_def.dart';

/// Read-only snapshot of live values pulled from `food_tracker` and `open_gym`
/// for a single local calendar date.
class ChallengeAutofillSnapshot {
  const ChallengeAutofillSnapshot({
    required this.dateKey,
    this.caloriesKcal,
    this.dailyKcalGoal,
    this.waterMl,
    this.workoutLogged = false,
  });

  final String dateKey;
  final double? caloriesKcal;

  /// Live daily calorie goal read from `food_tracker` (`dailyKcalGoal`).
  final double? dailyKcalGoal;
  final int? waterMl;
  final bool workoutLogged;

  Object? valueFor(ChallengeAutofillSource source) {
    return switch (source) {
      ChallengeAutofillSource.none => null,
      ChallengeAutofillSource.foodCalories => caloriesKcal,
      ChallengeAutofillSource.foodHydration => waterMl?.toDouble(),
      ChallengeAutofillSource.openGymWorkout => workoutLogged,
    };
  }
}

/// Read-only adapter that pulls live metrics from `food_tracker` and
/// `open_gym` without introducing any circular imports to `open_gym`.
class ChallengeAutofillReader {
  ChallengeAutofillReader(this._store);

  static const String openGymModuleId = 'open_gym';
  static const String openGymWorkoutsCollection = 'workouts';
  static const String openGymExternalWorkoutsCollection = 'external_workouts';
  static const String openGymProgrammesCollection = 'programmes';

  final HealthDataStore _store;

  /// Reads the active, unpaused OpenGym programme's scheduled weekdays
  /// (`1=Mon .. 7=Sun`), or `null` when no active unpaused programme exists.
  Future<Set<int>?> readActiveProgrammeWeekdays() async {
    try {
      final programmes = await _store.readCollection(
        openGymModuleId,
        openGymProgrammesCollection,
      );
      for (final raw in programmes) {
        final isActive = raw['isActive'] == true;
        final isPaused = raw['isPaused'] == true;
        if (!isActive || isPaused) continue;
        final schedule = raw['weekdayToTemplateId'];
        if (schedule is! Map) continue;
        final days = <int>{};
        for (final key in schedule.keys) {
          final parsed = int.tryParse(key.toString());
          if (parsed != null && parsed >= 1 && parsed <= 7) {
            days.add(parsed);
          }
        }
        return days;
      }
    } catch (_) {
      // Fail gracefully when open_gym has no programmes or schema differs.
    }
    return null;
  }

  /// Reads today's (or [dateKey]'s) live read-only autofill metrics.
  ///
  /// Missing or unexpected record shapes fail gracefully to `null` / `false`.
  Future<ChallengeAutofillSnapshot> readSnapshotForDate(String dateKey) async {
    final date = parseChallengeDateKey(dateKey) ?? DateTime.now();
    double? calories;
    double? dailyKcalGoal;
    int? waterMl;
    var workoutLogged = false;

    try {
      final foodRepo = FoodTrackerRepository(_store);
      final nutrition = await foodRepo.loadDailySummary(date);
      if (nutrition.dailyKcalGoal.isFinite && nutrition.dailyKcalGoal > 0) {
        dailyKcalGoal = nutrition.dailyKcalGoal;
      }
      if (nutrition.mealCount > 0) {
        calories = nutrition.totalKcal;
      }
    } catch (_) {
      // Fail gracefully when food_tracker has no data or schema differs.
    }

    try {
      final foodRepo = FoodTrackerRepository(_store);
      final hydration = await foodRepo.loadDailyHydrationSummary(date);
      if (hydration.totalWaterMl > 0) {
        waterMl = hydration.totalWaterMl;
      }
    } catch (_) {
      // Fail gracefully when hydration logs are unavailable.
    }

    try {
      final workouts = await _store.readCollection(
        openGymModuleId,
        openGymWorkoutsCollection,
      );
      if (_hasRecordOnDate(workouts, dateKey)) {
        workoutLogged = true;
      } else {
        final external = await _store.readCollection(
          openGymModuleId,
          openGymExternalWorkoutsCollection,
        );
        if (_hasRecordOnDate(external, dateKey)) {
          workoutLogged = true;
        }
      }
    } catch (_) {
      // Fail gracefully when open_gym has no data or schema differs.
    }

    return ChallengeAutofillSnapshot(
      dateKey: dateKey,
      caloriesKcal: calories,
      dailyKcalGoal: dailyKcalGoal,
      waterMl: waterMl,
      workoutLogged: workoutLogged,
    );
  }

  /// Applies live read-only targets (e.g., `food_tracker`'s `dailyKcalGoal`)
  /// onto [goals] for an unfrozen day. When [isFrozen] is `true` or no live
  /// target is available, [goals] are returned unchanged.
  List<ChallengeGoalDef> applyLiveTargets({
    required List<ChallengeGoalDef> goals,
    required ChallengeAutofillSnapshot snapshot,
    required bool isFrozen,
  }) {
    final liveKcalGoal = snapshot.dailyKcalGoal;
    if (isFrozen ||
        liveKcalGoal == null ||
        !liveKcalGoal.isFinite ||
        liveKcalGoal <= 0) {
      return goals;
    }
    return goals
        .map(
          (g) => g.autofillSource == ChallengeAutofillSource.foodCalories
              ? g.copyWith(targetValue: liveKcalGoal, isUpperBound: true)
              : g,
        )
        .toList();
  }

  /// Merges [snapshot] into [existingLog]'s entries for active [goals].
  ///
  /// - If [existingLog] is frozen (`isFrozen == true`) OR
  ///   `snapshot.dateKey < todayKey`, stored entries are returned untouched
  ///   (past dates are implicitly frozen for live auto-fill).
  /// - For each goal with an `autofillSource != none`, if the user has not
  ///   explicitly overridden it (`overridden == true`), the live snapshot value
  ///   replaces any prior auto-filled value.
  Map<String, ChallengeGoalEntry> mergeEntries({
    required List<ChallengeGoalDef> goals,
    required ChallengeDailyLog? existingLog,
    required ChallengeAutofillSnapshot snapshot,
    required String todayKey,
  }) {
    final merged = <String, ChallengeGoalEntry>{
      if (existingLog != null) ...existingLog.entries,
    };
    final isPastDate = snapshot.dateKey.compareTo(todayKey) < 0;
    if (existingLog?.isFrozen == true || isPastDate) {
      return merged;
    }
    for (final goal in goals) {
      if (goal.autofillSource == ChallengeAutofillSource.none) continue;
      final existing = merged[goal.id];
      if (existing != null && existing.overridden) continue;
      final liveVal = snapshot.valueFor(goal.autofillSource);
      if (liveVal == null) continue;
      merged[goal.id] = ChallengeGoalEntry(
        value: liveVal,
        source: ChallengeEntrySource.autofill,
        overridden: false,
      );
    }
    return merged;
  }

  bool _hasRecordOnDate(List<Map<String, dynamic>> records, String dateKey) {
    for (final raw in records) {
      final rawDate =
          (raw['finishedAt'] ?? raw['completedAt'] ?? raw['startedAt'])
              ?.toString();
      if (rawDate == null || rawDate.isEmpty) continue;
      final parsed = DateTime.tryParse(rawDate)?.toLocal();
      if (parsed == null) continue;
      if (formatChallengeDateKey(parsed) == dateKey) {
        return true;
      }
    }
    return false;
  }
}
