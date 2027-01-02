import '../models/challenge_daily_log.dart';
import '../models/challenge_goal_def.dart';
import '../models/challenge_run.dart';

/// Evaluation result for a single goal on a single calendar date.
class ChallengeGoalEvaluation {
  const ChallengeGoalEvaluation({
    required this.goal,
    required this.entry,
    required this.isComplete,
  });

  final ChallengeGoalDef goal;
  final ChallengeGoalEntry entry;
  final bool isComplete;
}

/// Evaluation result for a single day in a [ChallengeRun].
class ChallengeDayEvaluation {
  const ChallengeDayEvaluation({
    required this.dateKey,
    required this.dayNumber,
    required this.isGymDay,
    required this.goals,
    required this.completedCount,
    required this.totalCount,
    required this.isComplete,
  });

  final String dateKey;
  final int dayNumber;
  final bool isGymDay;
  final List<ChallengeGoalEvaluation> goals;
  final int completedCount;
  final int totalCount;
  final bool isComplete;
}

/// Ledger-only completion summary across a [ChallengeRun] (`X / durationDays`).
///
/// No streak reset mechanic is applied: every completed day counts permanently
/// toward [completedDays].
class ChallengeLedgerSummary {
  const ChallengeLedgerSummary({
    required this.completedDays,
    required this.durationDays,
    required this.completedDateKeys,
  });

  final int completedDays;
  final int durationDays;
  final Set<String> completedDateKeys;

  double get progress =>
      durationDays <= 0 ? 0.0 : (completedDays / durationDays).clamp(0.0, 1.0);
}

/// Pure evaluator for versioned challenge rules and ledger-only completion.
class ChallengeEvaluator {
  const ChallengeEvaluator();

  /// Returns all goals active on [dateKey] for [run]'s Gym/Rest rhythm
  /// (using [calendarHasGymEvent] first, then [activeProgrammeWeekdays]).
  List<ChallengeGoalDef> activeGoalsForDate({
    required ChallengeRun run,
    required List<ChallengeGoalDef> allGoals,
    required String dateKey,
    bool? calendarHasGymEvent,
    Set<int>? activeProgrammeWeekdays,
  }) {
    final isGymDay = run.isGymDayFor(
      dateKey,
      calendarHasGymEvent: calendarHasGymEvent,
      activeProgrammeWeekdays: activeProgrammeWeekdays,
    );
    final filtered = allGoals
        .where(
          (g) => g.runId == run.id && g.appliesOn(dateKey, isGymDay: isGymDay),
        )
        .toList();
    filtered.sort((a, b) {
      final orderCmp = a.sortOrder.compareTo(b.sortOrder);
      if (orderCmp != 0) return orderCmp;
      return a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
    return filtered;
  }

  /// Evaluates whether [entry] satisfies [goal] (preferring
  /// [ChallengeGoalEntry.targetSnapshot] when frozen).
  bool isGoalComplete(ChallengeGoalDef goal, ChallengeGoalEntry? entry) {
    if (entry == null) return false;
    final snap = entry.targetSnapshot;
    final type = snap?.type ?? goal.type;
    final target = snap != null ? snap.targetValue : goal.targetValue;
    final isUpperBound = snap?.isUpperBound ?? goal.isUpperBound;
    switch (type) {
      case ChallengeGoalType.boolean:
        return entry.boolValue;
      case ChallengeGoalType.numeric:
        final val = entry.numericValue;
        if (val == null || !val.isFinite) return false;
        if (target == null || !target.isFinite || target <= 0) {
          return val > 0;
        }
        if (isUpperBound) {
          return val > 0 && val <= target;
        }
        return val >= target;
      case ChallengeGoalType.note:
        return entry.textValue.trim().isNotEmpty;
    }
  }

  /// Evaluates a single day using [resolvedEntries] (after optional autofill merge).
  ChallengeDayEvaluation evaluateDay({
    required ChallengeRun run,
    required List<ChallengeGoalDef> allGoals,
    required String dateKey,
    required Map<String, ChallengeGoalEntry> resolvedEntries,
    bool? calendarHasGymEvent,
    Set<int>? activeProgrammeWeekdays,
  }) {
    final isGymDay = run.isGymDayFor(
      dateKey,
      calendarHasGymEvent: calendarHasGymEvent,
      activeProgrammeWeekdays: activeProgrammeWeekdays,
    );
    final dayNumber = run.dayNumberFor(dateKey) ?? 1;
    final activeGoals = activeGoalsForDate(
      run: run,
      allGoals: allGoals,
      dateKey: dateKey,
      calendarHasGymEvent: calendarHasGymEvent,
      activeProgrammeWeekdays: activeProgrammeWeekdays,
    );
    var completed = 0;
    final evaluations = <ChallengeGoalEvaluation>[];
    for (final goal in activeGoals) {
      final entry = resolvedEntries[goal.id] ?? const ChallengeGoalEntry();
      final done = isGoalComplete(goal, entry);
      if (done) completed++;
      evaluations.add(
        ChallengeGoalEvaluation(goal: goal, entry: entry, isComplete: done),
      );
    }
    final isDayComplete =
        activeGoals.isNotEmpty && completed == activeGoals.length;
    return ChallengeDayEvaluation(
      dateKey: dateKey,
      dayNumber: dayNumber,
      isGymDay: isGymDay,
      goals: evaluations,
      completedCount: completed,
      totalCount: activeGoals.length,
      isComplete: isDayComplete,
    );
  }

  /// Computes ledger-only `X/75` completion across all days in [run].
  ///
  /// Uses [ChallengeDailyLog.evaluatedComplete] when a day is frozen, and
  /// otherwise evaluates the stored entries against the goal definitions active
  /// on that day's `dateKey`.
  ChallengeLedgerSummary evaluateLedger({
    required ChallengeRun run,
    required List<ChallengeGoalDef> allGoals,
    required List<ChallengeDailyLog> logs,
    bool? calendarHasGymEvent,
    Set<int>? activeProgrammeWeekdays,
  }) {
    final start = parseChallengeDateKey(run.startDate);
    final logsByDate = <String, ChallengeDailyLog>{
      for (final log in logs)
        if (log.runId == run.id) log.dateKey: log,
    };
    final completedKeys = <String>{};

    if (start != null && run.durationDays > 0) {
      for (var i = 0; i < run.durationDays; i++) {
        final date = DateTime(start.year, start.month, start.day + i);
        final key = formatChallengeDateKey(date);
        final log = logsByDate[key];
        if (log == null) continue;
        final done = log.isFrozen
            ? log.evaluatedComplete
            : evaluateDay(
                run: run,
                allGoals: allGoals,
                dateKey: key,
                resolvedEntries: log.entries,
                calendarHasGymEvent: calendarHasGymEvent,
                activeProgrammeWeekdays: activeProgrammeWeekdays,
              ).isComplete;
        if (done) completedKeys.add(key);
      }
    } else {
      for (final log in logsByDate.values) {
        final done = log.isFrozen
            ? log.evaluatedComplete
            : evaluateDay(
                run: run,
                allGoals: allGoals,
                dateKey: log.dateKey,
                resolvedEntries: log.entries,
                calendarHasGymEvent: calendarHasGymEvent,
                activeProgrammeWeekdays: activeProgrammeWeekdays,
              ).isComplete;
        if (done) completedKeys.add(log.dateKey);
      }
    }

    return ChallengeLedgerSummary(
      completedDays: completedKeys.length,
      durationDays: run.durationDays,
      completedDateKeys: completedKeys,
    );
  }
}
