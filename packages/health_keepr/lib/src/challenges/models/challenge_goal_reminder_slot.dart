import '../services/challenge_calendar_planner.dart';
import '../services/challenge_evaluator.dart';
import 'challenge_calendar_cache.dart';
import 'challenge_daily_log.dart';
import 'challenge_goal_def.dart';
import 'challenge_run.dart';

/// A single goal reference inside a coalesced reminder slot.
class ChallengeGoalReminderItem {
  const ChallengeGoalReminderItem({
    required this.runId,
    required this.goalId,
    required this.label,
    required this.type,
    required this.skipToday,
  });

  final String runId;
  final String goalId;
  final String label;
  final ChallengeGoalType type;

  /// `true` when already met today (manual or live auto-fill) or when today
  /// does not match the goal's Gym/Rest day cadence.
  final bool skipToday;
}

/// Coalesced per-time notification slot grouping all active goals that share
/// the exact same `"HH:mm"` reminder time.
class ChallengeGoalReminderSlot {
  const ChallengeGoalReminderSlot({
    required this.hour,
    required this.minute,
    required this.items,
  });

  final int hour;
  final int minute;
  final List<ChallengeGoalReminderItem> items;

  String get timeKey =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// Pending items that should still be nudged today.
  List<ChallengeGoalReminderItem> get pendingToday =>
      items.where((i) => !i.skipToday).toList(growable: false);

  /// Boolean items that will be marked done by the notification's "Mark done"
  /// action button (uses pending items when any exist, otherwise all booleans).
  List<ChallengeGoalReminderItem> get booleanTargets {
    final pendingBooleans = pendingToday
        .where((i) => i.type == ChallengeGoalType.boolean)
        .toList(growable: false);
    if (pendingBooleans.isNotEmpty) return pendingBooleans;
    return items
        .where((i) => i.type == ChallengeGoalType.boolean)
        .toList(growable: false);
  }

  /// `true` when every goal sharing this time slot is already complete today
  /// or does not apply on today's Gym/Rest cadence.
  bool get skipToday => pendingToday.isEmpty;

  /// Display items used for notification title/body (pending items for today,
  /// or all items when scheduling for tomorrow).
  List<ChallengeGoalReminderItem> get displayItems =>
      pendingToday.isNotEmpty ? pendingToday : items;
}

/// Builds coalesced [ChallengeGoalReminderSlot]s across all active [runs].
///
/// Smart suppression:
/// - Goals already met today (manual or live auto-fill) get `skipToday = true`.
/// - Goals whose cadence (`gymDay` / `restDay`) does not match today get
///   `skipToday = true`.
/// - Goals sharing the same `"HH:mm"` are coalesced into one slot sorted by
///   time key.
List<ChallengeGoalReminderSlot> buildChallengeGoalReminderSlots({
  required List<ChallengeRun> runs,
  required Map<String, List<ChallengeGoalDef>> goalsByRunId,
  required Map<String, Map<String, ChallengeGoalEntry>> resolvedEntriesByRunId,
  required String todayKey,
  bool? calendarHasGymEvent,
  List<ChallengeBusyBlock> todayBusyBlocks = const <ChallengeBusyBlock>[],
  Set<int>? activeProgrammeWeekdays,
  ChallengeEvaluator evaluator = const ChallengeEvaluator(),
}) {
  final buckets = <String, List<ChallengeGoalReminderItem>>{};

  for (final run in runs) {
    if (run.status != ChallengeRunStatus.active) continue;
    final isGymDay = run.isGymDayFor(
      todayKey,
      calendarHasGymEvent: calendarHasGymEvent,
      activeProgrammeWeekdays: activeProgrammeWeekdays,
    );
    final goals = goalsByRunId[run.id] ?? const <ChallengeGoalDef>[];
    final entries =
        resolvedEntriesByRunId[run.id] ?? const <String, ChallengeGoalEntry>{};

    for (final goal in goals) {
      if (!goal.isActiveOn(todayKey)) continue;
      if (goal.reminderTimes.isEmpty) continue;
      final appliesToday = goal.appliesOn(todayKey, isGymDay: isGymDay);
      final completedToday =
          appliesToday && evaluator.isGoalComplete(goal, entries[goal.id]);
      final baseSkipToday = !appliesToday || completedToday;

      for (final time in normalizeChallengeReminderTimes(goal.reminderTimes)) {
        final parts = time.split(':');
        final rawMinute = int.parse(parts[0]) * 60 + int.parse(parts[1]);
        var targetKey = time;
        var skipToday = baseSkipToday;

        if (!baseSkipToday && todayBusyBlocks.isNotEmpty) {
          final shifted = ChallengeCalendarPlanner.shiftReminderMinute(
            rawMinute,
            todayBusyBlocks,
          );
          if (shifted == null) {
            skipToday = true;
          } else if (shifted != rawMinute) {
            final sh = (shifted ~/ 60).clamp(0, 23);
            final sm = shifted % 60;
            targetKey =
                '${sh.toString().padLeft(2, '0')}:${sm.toString().padLeft(2, '0')}';
          }
        }

        buckets
            .putIfAbsent(targetKey, () => <ChallengeGoalReminderItem>[])
            .add(
              ChallengeGoalReminderItem(
                runId: run.id,
                goalId: goal.id,
                label: goal.label,
                type: goal.type,
                skipToday: skipToday,
              ),
            );
      }
    }
  }

  final sortedKeys = buckets.keys.toList()..sort();
  final slots = <ChallengeGoalReminderSlot>[];
  for (final key in sortedKeys) {
    final parts = key.split(':');
    final hour = int.parse(parts[0]);
    final minute = int.parse(parts[1]);
    slots.add(
      ChallengeGoalReminderSlot(
        hour: hour,
        minute: minute,
        items: buckets[key]!,
      ),
    );
  }
  return slots;
}
