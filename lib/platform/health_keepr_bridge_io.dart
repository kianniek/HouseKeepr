import 'package:flutter/material.dart';
import 'package:health_keepr/health_keepr.dart';

import '../services/calendar_service.dart';
import '../services/notification_service.dart';
import '../ui/features/food_tracker/food_barcode_scanner_page.dart';

const String openGymModuleName = OpenGymStrings.moduleName;
const String foodTrackerModuleName = FoodTrackerStrings.moduleName;

class _WorkoutNotificationSchedulerAdapter
    implements WorkoutNotificationScheduler {
  const _WorkoutNotificationSchedulerAdapter(this._service);

  final NotificationService _service;

  @override
  Future<void> scheduleRestEnd({
    required DateTime endsAt,
    required String soundProfileId,
    required bool soundEnabled,
    required bool hapticsEnabled,
    required String workoutTitle,
  }) => _service.scheduleRestEnd(
    endsAt: endsAt,
    soundProfileId: soundProfileId,
    soundEnabled: soundEnabled,
    hapticsEnabled: hapticsEnabled,
    workoutTitle: workoutTitle,
  );

  @override
  Future<void> cancelRestEnd() => _service.cancelRestEnd();
}

class _FoodReminderSchedulerAdapter implements FoodReminderScheduler {
  const _FoodReminderSchedulerAdapter(this._service);

  final NotificationService _service;

  @override
  Future<bool> isFoodRemindersEnabled() => _service.isFoodRemindersEnabled();

  @override
  Future<void> setFoodRemindersEnabled(bool enabled) =>
      _service.setFoodRemindersEnabled(enabled);

  @override
  Future<bool> wasFoodRemindersPrompted() =>
      _service.wasFoodRemindersPrompted();

  @override
  Future<void> markFoodRemindersPrompted() =>
      _service.markFoodRemindersPrompted();

  @override
  Future<void> cancelAllFoodReminders() => _service.cancelAllFoodReminders();

  @override
  Future<void> syncFoodReminders({
    required FoodReminderSettings settings,
    required Set<MealType> loggedMealTypesToday,
  }) => _service.syncFoodRemindersRaw(
    breakfast: (
      enabled: settings.breakfast.enabled,
      hour: settings.breakfast.hour,
      minute: settings.breakfast.minute,
    ),
    lunch: (
      enabled: settings.lunch.enabled,
      hour: settings.lunch.hour,
      minute: settings.lunch.minute,
    ),
    dinner: (
      enabled: settings.dinner.enabled,
      hour: settings.dinner.hour,
      minute: settings.dinner.minute,
    ),
    loggedMealNamesToday: loggedMealTypesToday.map((e) => e.name).toSet(),
  );
}

class _ChallengeReminderSchedulerAdapter implements ChallengeReminderScheduler {
  const _ChallengeReminderSchedulerAdapter(this._service);

  final NotificationService _service;

  @override
  Future<void> syncChallengeReminder({
    required ChallengeReminderSettings settings,
    required bool allActiveCompletedToday,
    required int activeRunCount,
  }) => _service.syncChallengeReminderRaw(
    enabled: settings.enabled,
    hour: settings.hour,
    minute: settings.minute,
    allActiveCompletedToday: allActiveCompletedToday,
    activeRunCount: activeRunCount,
  );

  @override
  Future<void> syncChallengeGoalReminders(
    List<ChallengeGoalReminderSlot> slots,
  ) => _service.syncChallengeGoalRemindersRaw(
    slots
        .map(
          (slot) => (
            hour: slot.hour,
            minute: slot.minute,
            skipToday: slot.skipToday,
            displayLabels: slot.displayItems.map((i) => i.label).toList(),
            booleanTargets: slot.booleanTargets
                .map((i) => (runId: i.runId, goalId: i.goalId))
                .toList(),
          ),
        )
        .toList(),
  );

  @override
  Future<void> cancelChallengeReminder() => _service.cancelChallengeReminder();
}

class _ChallengeCalendarSyncAdapter implements ChallengeCalendarSyncAdapter {
  _ChallengeCalendarSyncAdapter();

  final CalendarService _calendarService = CalendarService();

  @override
  Future<List<ChallengeCalendarOption>> listCalendars() async {
    final entries = await _calendarService.listCalendars();
    return entries
        .where((e) => e.id != null && e.id!.isNotEmpty)
        .map(
          (e) => ChallengeCalendarOption(
            id: e.id!,
            summary: (e.summary != null && e.summary!.trim().isNotEmpty)
                ? e.summary!.trim()
                : e.id!,
            isPrimary: e.primary == true,
          ),
        )
        .toList();
  }

  @override
  Future<ChallengeCalendarSettings?> syncRollingWindow(
    HealthDataStore store,
    ChallengeCalendarSettings settings, {
    bool force = false,
  }) async {
    final nowLocal = DateTime.now();
    final nowUtc = nowLocal.toUtc();
    if (!force && !settings.shouldRefresh(nowUtc: nowUtc)) {
      return null;
    }

    final windowStart = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final windowEnd = windowStart.add(const Duration(days: 7));
    final busyByDate = <String, List<ChallengeBusyBlock>>{};
    final gymDates = <String>{};

    final schoolId = settings.schoolCalendarId;
    if (schoolId != null && schoolId.isNotEmpty) {
      final schoolEvents = await _calendarService.fetchEventsInRange(
        schoolId,
        timeMin: windowStart,
        timeMax: windowEnd,
      );
      for (final event in schoolEvents) {
        final startDt = event.start?.dateTime?.toLocal();
        final endDt = event.end?.dateTime?.toLocal();
        // Skip all-day school notes; only timed course blocks create quiet hours.
        if (startDt == null || endDt == null || !endDt.isAfter(startDt)) {
          continue;
        }
        var dayCursor = DateTime(startDt.year, startDt.month, startDt.day);
        final lastDay = DateTime(endDt.year, endDt.month, endDt.day);
        while (!dayCursor.isAfter(lastDay)) {
          final dayEnd = dayCursor.add(const Duration(days: 1));
          final clippedStart = startDt.isBefore(dayCursor)
              ? dayCursor
              : startDt;
          final clippedEnd = endDt.isAfter(dayEnd) ? dayEnd : endDt;
          final startMin = clippedStart.hour * 60 + clippedStart.minute;
          final endMin = clippedEnd == dayEnd
              ? 1440
              : clippedEnd.hour * 60 + clippedEnd.minute;
          if (endMin > startMin) {
            final key = formatChallengeDateKey(dayCursor);
            busyByDate
                .putIfAbsent(key, () => <ChallengeBusyBlock>[])
                .add(
                  ChallengeBusyBlock(startMinute: startMin, endMinute: endMin),
                );
          }
          dayCursor = dayEnd;
        }
      }
    }

    final gymId = settings.gymCalendarId;
    if (gymId != null && gymId.isNotEmpty) {
      final gymEvents = await _calendarService.fetchEventsInRange(
        gymId,
        timeMin: windowStart,
        timeMax: windowEnd,
      );
      for (final event in gymEvents) {
        if (!ChallengeCalendarPlanner.eventTitleIndicatesGym(event.summary)) {
          continue;
        }
        final allDayStart = event.start?.date;
        if (allDayStart != null) {
          final allDayEnd =
              event.end?.date ?? allDayStart.add(const Duration(days: 1));
          var cursor = DateTime(
            allDayStart.year,
            allDayStart.month,
            allDayStart.day,
          );
          final endDay = DateTime(
            allDayEnd.year,
            allDayEnd.month,
            allDayEnd.day,
          );
          while (cursor.isBefore(endDay)) {
            gymDates.add(formatChallengeDateKey(cursor));
            cursor = cursor.add(const Duration(days: 1));
          }
        } else {
          final timedStart = event.start?.dateTime?.toLocal();
          if (timedStart != null) {
            gymDates.add(formatChallengeDateKey(timedStart));
          }
        }
      }
    }

    final repo = ChallengeRepository(store);
    final updatedIso = nowUtc.toIso8601String();
    for (var i = 0; i < 7; i++) {
      final date = windowStart.add(Duration(days: i));
      final key = formatChallengeDateKey(date);
      final merged = ChallengeCalendarPlanner.mergeBusyBlocks(
        busyByDate[key] ?? const <ChallengeBusyBlock>[],
      );
      await repo.saveCalendarDayCache(
        ChallengeCalendarDayCache(
          dateKey: key,
          busyBlocks: merged,
          hasGymEvent: gymDates.contains(key),
          updatedAt: updatedIso,
        ),
      );
    }

    return settings.copyWith(lastSyncedAt: updatedIso);
  }
}

void registerHealthKeeprLaunchers(NotificationService notificationService) {
  OpenGymLauncher.registerDefaultNotificationScheduler(
    _WorkoutNotificationSchedulerAdapter(notificationService),
  );
  FoodTrackerLauncher.registerDefaultReminderScheduler(
    _FoodReminderSchedulerAdapter(notificationService),
  );
  ChallengeLauncher.registerDefaultReminderScheduler(
    _ChallengeReminderSchedulerAdapter(notificationService),
  );
  ChallengeLauncher.registerDefaultCalendarSync(
    _ChallengeCalendarSyncAdapter(),
  );
  FoodTrackerLauncher.registerDefaultBarcodeScanner(
    (ctx) => Navigator.of(ctx).push<String>(
      MaterialPageRoute<String>(builder: (_) => const FoodBarcodeScannerPage()),
    ),
  );
}

Widget buildFoodTrackerScreen() => const FoodTrackerScreen();

Future<void> syncHealthConnectIfEnabled({bool force = false}) async {
  final store = LocalHealthDataStore();
  try {
    await OpenGymLauncher.syncHealthConnectIfEnabled(store, force: force);
  } finally {
    await store.close();
  }
}

Future<void> launchOpenGymModule(
  BuildContext context, {
  bool autoStartNextWorkout = false,
  bool openActiveWorkout = false,
  required NotificationService notificationService,
  ValueChanged<bool>? onWakeLockChanged,
}) async {
  if (OpenGymLauncher.isOpen) return;
  final store = LocalHealthDataStore();
  try {
    await OpenGymLauncher.launch(
      context,
      store,
      autoStartNextWorkout: autoStartNextWorkout,
      openActiveWorkout: openActiveWorkout,
      notificationScheduler: _WorkoutNotificationSchedulerAdapter(
        notificationService,
      ),
      onWakeLockChanged: onWakeLockChanged,
    );
  } finally {
    await store.close();
  }
}

Future<void> syncFoodRemindersFromStore(
  NotificationService notificationService,
) async {
  final store = LocalHealthDataStore();
  try {
    final repo = FoodTrackerRepository(store);
    final reminderSettings = await repo.loadFoodReminderSettings();
    final todayLogs = await repo.loadMealLogsForDate(DateTime.now());
    final loggedNames = todayLogs.map((l) => l.mealType.name).toSet();
    await notificationService.syncFoodRemindersRaw(
      breakfast: (
        enabled: reminderSettings.breakfast.enabled,
        hour: reminderSettings.breakfast.hour,
        minute: reminderSettings.breakfast.minute,
      ),
      lunch: (
        enabled: reminderSettings.lunch.enabled,
        hour: reminderSettings.lunch.hour,
        minute: reminderSettings.lunch.minute,
      ),
      dinner: (
        enabled: reminderSettings.dinner.enabled,
        hour: reminderSettings.dinner.hour,
        minute: reminderSettings.dinner.minute,
      ),
      loggedMealNamesToday: loggedNames,
    );
  } finally {
    await store.close();
  }
}

/// Marks the given boolean challenge goals done for today's local date from a
/// notification action (`showsUserInterface: false`).
Future<void> markChallengeGoalsDoneFromNotification(
  List<({String runId, String goalId})> targets,
) async {
  if (targets.isEmpty) return;
  final store = LocalHealthDataStore();
  try {
    final repo = ChallengeRepository(store);
    const evaluator = ChallengeEvaluator();
    final autofill = ChallengeAutofillReader(store);
    final todayKey = formatChallengeDateKey(DateTime.now());
    final programmeWeekdays = await autofill.readActiveProgrammeWeekdays();

    final byRun = <String, Set<String>>{};
    for (final target in targets) {
      byRun.putIfAbsent(target.runId, () => <String>{}).add(target.goalId);
    }

    final runs = await repo.loadRuns();
    for (final entry in byRun.entries) {
      final run = runs.cast<ChallengeRun?>().firstWhere(
        (r) => r?.id == entry.key,
        orElse: () => null,
      );
      if (run == null) continue;
      final goals = await repo.loadGoalDefs(run.id);
      final existing = await repo.loadDailyLog(run.id, todayKey);
      final nextEntries = <String, ChallengeGoalEntry>{
        if (existing != null) ...existing.entries,
      };
      for (final goalId in entry.value) {
        final goal = goals.cast<ChallengeGoalDef?>().firstWhere(
          (g) => g?.id == goalId,
          orElse: () => null,
        );
        if (goal == null || goal.type != ChallengeGoalType.boolean) continue;
        nextEntries[goalId] = ChallengeGoalEntry(
          value: true,
          source: ChallengeEntrySource.manual,
          overridden: goal.autofillSource != ChallengeAutofillSource.none,
        );
      }
      final eval = evaluator.evaluateDay(
        run: run,
        allGoals: goals,
        dateKey: todayKey,
        resolvedEntries: nextEntries,
        activeProgrammeWeekdays: programmeWeekdays,
      );
      await repo.saveDailyLog(
        ChallengeDailyLog(
          id: ChallengeDailyLog.recordIdFor(run.id, todayKey),
          runId: run.id,
          dateKey: todayKey,
          entries: nextEntries,
          oneLineLog: existing?.oneLineLog ?? '',
          isFrozen: existing?.isFrozen ?? false,
          evaluatedComplete: eval.isComplete,
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
      );
    }
  } finally {
    await store.close();
  }
}
