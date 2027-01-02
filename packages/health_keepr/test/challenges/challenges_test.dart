import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';

class _InMemoryHealthDataStore implements HealthDataStore {
  final Map<String, Map<String, Map<String, dynamic>>> _data =
      <String, Map<String, Map<String, dynamic>>>{};

  String _key(String moduleId, String collection) => '$moduleId::$collection';

  @override
  Future<List<Map<String, dynamic>>> readCollection(
    String moduleId,
    String collection,
  ) async {
    final map = _data[_key(moduleId, collection)];
    if (map == null) return <Map<String, dynamic>>[];
    return map.values.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  @override
  Future<Map<String, dynamic>?> readRecord(
    String moduleId,
    String collection,
    String id,
  ) async {
    final record = _data[_key(moduleId, collection)]?[id];
    return record == null ? null : Map<String, dynamic>.from(record);
  }

  @override
  Future<void> upsertRecord(
    String moduleId,
    String collection,
    Map<String, dynamic> record,
  ) async {
    final copy = Map<String, dynamic>.from(record);
    final id = (copy['id'] as String?) ?? HealthRecordMetadata.generateId();
    copy['id'] = id;
    copy['updatedAt'] ??= HealthRecordMetadata.nowUtcIso();
    copy['isSynced'] ??= false;
    _data.putIfAbsent(
      _key(moduleId, collection),
      () => <String, Map<String, dynamic>>{},
    )[id] = copy;
  }

  @override
  Future<void> deleteRecord(
    String moduleId,
    String collection,
    String id,
  ) async {
    _data[_key(moduleId, collection)]?.remove(id);
  }

  @override
  Future<void> clearModuleData(String moduleId) async {
    _data.removeWhere((k, _) => k.startsWith('$moduleId::'));
  }

  @override
  Future<void> close() async {}
}

class _FakeChallengeReminderScheduler implements ChallengeReminderScheduler {
  final List<
    ({
      ChallengeReminderSettings settings,
      bool allActiveCompletedToday,
      int activeRunCount,
    })
  >
  syncCalls = [];
  final List<List<ChallengeGoalReminderSlot>> goalReminderCalls = [];
  int cancelCalls = 0;

  @override
  Future<void> syncChallengeReminder({
    required ChallengeReminderSettings settings,
    required bool allActiveCompletedToday,
    required int activeRunCount,
  }) async {
    syncCalls.add((
      settings: settings,
      allActiveCompletedToday: allActiveCompletedToday,
      activeRunCount: activeRunCount,
    ));
  }

  @override
  Future<void> syncChallengeGoalReminders(
    List<ChallengeGoalReminderSlot> slots,
  ) async {
    goalReminderCalls.add(slots);
  }

  @override
  Future<void> cancelChallengeReminder() async {
    cancelCalls++;
  }
}

void main() {
  group('ChallengeEvaluator', () {
    const evaluator = ChallengeEvaluator();

    test('uses ledger-only X/75 completion with no streak reset', () {
      final run = ChallengeRun(
        id: 'run1',
        title: 'Winter 75',
        startDate: '2027-01-01',
        durationDays: 75,
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      final goals = <ChallengeGoalDef>[
        ChallengeGoalDef(
          id: 'g_water',
          runId: 'run1',
          label: '3L water',
          type: ChallengeGoalType.numeric,
          targetValue: 3000,
          unit: 'ml',
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
      ];
      final logs = <ChallengeDailyLog>[
        ChallengeDailyLog(
          id: ChallengeDailyLog.recordIdFor('run1', '2027-01-01'),
          runId: 'run1',
          dateKey: '2027-01-01',
          entries: const {'g_water': ChallengeGoalEntry(value: 3000)},
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
        // 2027-01-02 intentionally missed — must NOT reset day 1!
        ChallengeDailyLog(
          id: ChallengeDailyLog.recordIdFor('run1', '2027-01-03'),
          runId: 'run1',
          dateKey: '2027-01-03',
          entries: const {'g_water': ChallengeGoalEntry(value: 3200)},
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
      ];

      final ledger = evaluator.evaluateLedger(
        run: run,
        allGoals: goals,
        logs: logs,
      );
      expect(ledger.completedDays, 2);
      expect(ledger.durationDays, 75);
      expect(ledger.completedDateKeys, {'2027-01-01', '2027-01-03'});
    });

    test('respects alternating gym/rest cadence and mid-run versioning', () {
      final run = ChallengeRun(
        id: 'run1',
        title: 'Winter 75',
        startDate: '2027-01-01', // Day 1 = Gym Day
        dayRhythm: ChallengeDayRhythm.gymOnOddDays,
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      final goals = <ChallengeGoalDef>[
        ChallengeGoalDef(
          id: 'g_walk',
          runId: 'run1',
          label: 'Outdoor walk',
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
        ChallengeGoalDef(
          id: 'g_gym',
          runId: 'run1',
          label: 'Gym session',
          cadence: ChallengeGoalCadence.gymDay,
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
        ChallengeGoalDef(
          id: 'g_added_later',
          runId: 'run1',
          label: 'Stretch',
          effectiveFrom: '2027-01-03',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
        ChallengeGoalDef(
          id: 'g_archived',
          runId: 'run1',
          label: 'Old rule',
          effectiveFrom: '2027-01-01',
          archivedFrom: '2027-01-02',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
      ];

      // Day 1 (Gym): walk + gym + old rule active; stretch NOT active.
      final day1 = evaluator.evaluateDay(
        run: run,
        allGoals: goals,
        dateKey: '2027-01-01',
        resolvedEntries: const {
          'g_walk': ChallengeGoalEntry(value: true),
          'g_gym': ChallengeGoalEntry(value: true),
          'g_archived': ChallengeGoalEntry(value: true),
        },
      );
      expect(day1.isGymDay, isTrue);
      expect(day1.totalCount, 3);
      expect(day1.isComplete, isTrue);

      // Day 2 (Rest): walk only (gym is gymDay, old rule archived, stretch not started).
      final day2 = evaluator.evaluateDay(
        run: run,
        allGoals: goals,
        dateKey: '2027-01-02',
        resolvedEntries: const {'g_walk': ChallengeGoalEntry(value: true)},
      );
      expect(day2.isGymDay, isFalse);
      expect(day2.totalCount, 1);
      expect(day2.isComplete, isTrue);

      // Day 3 (Gym): walk + gym + stretch active.
      final day3 = evaluator.evaluateDay(
        run: run,
        allGoals: goals,
        dateKey: '2027-01-03',
        resolvedEntries: const {
          'g_walk': ChallengeGoalEntry(value: true),
          'g_gym': ChallengeGoalEntry(value: true),
        },
      );
      expect(day3.totalCount, 3);
      expect(day3.isComplete, isFalse);
    });
  });

  group('ChallengeAutofillReader', () {
    test(
      'pulls live values from food_tracker and open_gym, respects overrides & freeze',
      () async {
        final store = _InMemoryHealthDataStore();
        final foodRepo = FoodTrackerRepository(store);
        final reader = ChallengeAutofillReader(store);
        final date = DateTime(2027, 1, 1, 12, 0);
        final dateKey = formatChallengeDateKey(date);

        await foodRepo.saveMealLog(
          MealLog(
            id: 'm1',
            foodName: 'Lunch bowl',
            mealType: MealType.lunch,
            servingGrams: 400,
            kcal: 650,
            proteinGrams: 45,
            carbsGrams: 50,
            fatGrams: 20,
            loggedAt: date.toUtc().toIso8601String(),
            updatedAt: date.toUtc().toIso8601String(),
            isSynced: false,
          ),
        );
        await foodRepo.saveHydrationEntry(
          HydrationEntry(
            id: 'h1',
            waterMl: 1500,
            loggedAt: date.toUtc().toIso8601String(),
            updatedAt: date.toUtc().toIso8601String(),
            isSynced: false,
          ),
        );
        await store.upsertRecord('open_gym', 'workouts', <String, dynamic>{
          'id': 'w1',
          'title': 'Push Day',
          'finishedAt': date.toUtc().toIso8601String(),
        });

        final snapshot = await reader.readSnapshotForDate(dateKey);
        expect(snapshot.caloriesKcal, 650);
        expect(
          snapshot.dailyKcalGoal,
          FoodTrackerRepository.defaultDailyKcalGoal,
        );
        expect(snapshot.waterMl, 1500);
        expect(snapshot.workoutLogged, isTrue);

        await foodRepo.saveDailyKcalGoal(2150);
        final updatedSnap = await reader.readSnapshotForDate(dateKey);
        expect(updatedSnap.dailyKcalGoal, 2150);

        final goals = <ChallengeGoalDef>[
          ChallengeGoalDef(
            id: 'g_kcal',
            runId: 'r1',
            label: 'Calories',
            type: ChallengeGoalType.numeric,
            targetValue: 1800,
            isUpperBound: true,
            autofillSource: ChallengeAutofillSource.foodCalories,
            effectiveFrom: dateKey,
            updatedAt: date.toUtc().toIso8601String(),
          ),
          ChallengeGoalDef(
            id: 'g_water',
            runId: 'r1',
            label: 'Water',
            type: ChallengeGoalType.numeric,
            targetValue: 3000,
            autofillSource: ChallengeAutofillSource.foodHydration,
            effectiveFrom: dateKey,
            updatedAt: date.toUtc().toIso8601String(),
          ),
          ChallengeGoalDef(
            id: 'g_gym',
            runId: 'r1',
            label: 'Gym',
            autofillSource: ChallengeAutofillSource.openGymWorkout,
            effectiveFrom: dateKey,
            updatedAt: date.toUtc().toIso8601String(),
          ),
        ];

        // Manual override on calories must survive live autofill merge.
        final withOverride = ChallengeDailyLog(
          id: ChallengeDailyLog.recordIdFor('r1', dateKey),
          runId: 'r1',
          dateKey: dateKey,
          entries: const {
            'g_kcal': ChallengeGoalEntry(
              value: 1750,
              source: ChallengeEntrySource.manual,
              overridden: true,
            ),
          },
          updatedAt: date.toUtc().toIso8601String(),
        );
        final merged = reader.mergeEntries(
          goals: goals,
          existingLog: withOverride,
          snapshot: snapshot,
          todayKey: dateKey,
        );
        expect(merged['g_kcal']?.numericValue, 1750);
        expect(merged['g_kcal']?.overridden, isTrue);
        expect(merged['g_water']?.numericValue, 1500);
        expect(merged['g_water']?.source, ChallengeEntrySource.autofill);
        expect(merged['g_gym']?.boolValue, isTrue);

        // Frozen snapshot must not change when later data changes.
        final frozen = withOverride.copyWith(isFrozen: true, entries: merged);
        final updatedMerged = reader.mergeEntries(
          goals: goals,
          existingLog: frozen,
          snapshot: ChallengeAutofillSnapshot(
            dateKey: dateKey,
            caloriesKcal: 2500,
            waterMl: 500,
            workoutLogged: false,
          ),
          todayKey: dateKey,
        );
        expect(updatedMerged['g_water']?.numericValue, 1500);
        expect(updatedMerged['g_gym']?.boolValue, isTrue);

        // Past dates (dateKey < todayKey) are implicitly frozen even if isFrozen == false.
        final pastMerged = reader.mergeEntries(
          goals: goals,
          existingLog: withOverride.copyWith(entries: merged, isFrozen: false),
          snapshot: ChallengeAutofillSnapshot(
            dateKey: dateKey,
            caloriesKcal: 9999,
            waterMl: 100,
            workoutLogged: false,
          ),
          todayKey: '2027-01-02',
        );
        expect(pastMerged['g_water']?.numericValue, 1500);
        expect(pastMerged['g_gym']?.boolValue, isTrue);
      },
    );

    test(
      'reads active unpaused OpenGym programme weekdays and falls back to anchorDate',
      () async {
        final store = _InMemoryHealthDataStore();
        final reader = ChallengeAutofillReader(store);

        // No programme yet -> null (falls back to anchorDate parity).
        expect(await reader.readActiveProgrammeWeekdays(), isNull);

        final run = ChallengeRun(
          id: 'r_anchor',
          title: 'Anchored Run',
          startDate: '2027-01-01',
          anchorDate: '2027-01-04', // Mon shifted anchor
          dayRhythm: ChallengeDayRhythm.gymOnOddDays,
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        expect(run.isGymDayFor('2027-01-04'), isTrue);
        expect(run.isGymDayFor('2027-01-05'), isFalse);

        // Paused active programme should be ignored.
        await store.upsertRecord('open_gym', 'programmes', <String, dynamic>{
          'id': 'p_paused',
          'name': 'Paused',
          'isActive': true,
          'isPaused': true,
          'weekdayToTemplateId': <String, String>{'1': 't_push'},
        });
        expect(await reader.readActiveProgrammeWeekdays(), isNull);

        // Active unpaused programme takes precedence.
        await store.upsertRecord('open_gym', 'programmes', <String, dynamic>{
          'id': 'p_live',
          'name': 'PPL',
          'isActive': true,
          'isPaused': false,
          'weekdayToTemplateId': <String, String>{
            '1': 't_push',
            '3': 't_pull',
            '5': 't_legs',
          },
        });
        final weekdays = await reader.readActiveProgrammeWeekdays();
        expect(weekdays, {1, 3, 5});
        // 2027-01-04 is Monday (1 -> Gym), 2027-01-05 is Tuesday (2 -> Rest).
        expect(
          run.isGymDayFor('2027-01-04', activeProgrammeWeekdays: weekdays),
          isTrue,
        );
        expect(
          run.isGymDayFor('2027-01-05', activeProgrammeWeekdays: weekdays),
          isFalse,
        );
      },
    );
  });

  group('ChallengeRepository', () {
    test(
      'replaceGoalVersion is append-only and targetSnapshot preserves history',
      () async {
        final store = _InMemoryHealthDataStore();
        final repo = ChallengeRepository(store);
        const evaluator = ChallengeEvaluator();

        final original = ChallengeGoalDef(
          id: 'g_water_v1',
          runId: 'r1',
          label: 'Water',
          type: ChallengeGoalType.numeric,
          targetValue: 2000,
          unit: 'ml',
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        await repo.saveGoalDef(original);

        final v2 = await repo.replaceGoalVersion(
          previous: original,
          effectiveFromDateKey: '2027-01-20',
          targetValue: 3000,
        );
        final allDefs = await repo.loadGoalDefs('r1');
        expect(allDefs.length, 2);
        final storedV1 = allDefs.firstWhere((d) => d.id == original.id);
        expect(storedV1.targetValue, 2000);
        expect(storedV1.archivedFrom, '2027-01-20');
        expect(v2.version, 2);
        expect(v2.effectiveFrom, '2027-01-20');
        expect(v2.targetValue, 3000);

        // Even if evaluated against v2's 3000ml rule, targetSnapshot=2000 keeps 2200ml complete.
        final frozenEntry = ChallengeGoalEntry(
          value: 2200,
          targetSnapshot: ChallengeGoalTargetSnapshot.fromGoal(original),
        );
        expect(evaluator.isGoalComplete(v2, frozenEntry), isTrue);
        expect(
          evaluator.isGoalComplete(v2, const ChallengeGoalEntry(value: 2200)),
          isFalse,
        );
      },
    );
    test(
      'supports concurrent runs and deterministic date-keyed logs',
      () async {
        final store = _InMemoryHealthDataStore();
        final repo = ChallengeRepository(store);

        final templates = await repo.loadTemplates();
        expect(templates.length, 1);

        final runA = await repo.createRunFromTemplate(
          templates.first,
          title: 'Run A',
          startDate: '2027-01-01',
        );
        final runB = await repo.createRunFromTemplate(
          templates.first,
          title: 'Run B',
          startDate: '2027-01-05',
        );

        final runs = await repo.loadRuns();
        expect(runs.map((r) => r.id).toSet(), {runA.id, runB.id});

        final logA = ChallengeDailyLog(
          id: ChallengeDailyLog.recordIdFor(runA.id, '2027-01-01'),
          runId: runA.id,
          dateKey: '2027-01-01',
          oneLineLog: 'Good start',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        await repo.saveDailyLog(logA);
        expect(
          (await repo.loadDailyLog(runA.id, '2027-01-01'))?.oneLineLog,
          'Good start',
        );
        expect(await repo.loadDailyLog(runB.id, '2027-01-01'), isNull);

        await repo.saveReminderSettings(
          const ChallengeReminderSettings(enabled: true, hour: 20, minute: 30),
        );
        final loaded = await repo.loadReminderSettings();
        expect(loaded.enabled, isTrue);
        expect(loaded.hour, 20);
        expect(loaded.minute, 30);

        await repo.clearAllData();
        expect(await repo.loadRuns(), isEmpty);
      },
    );

    test(
      'deleteRun removes only target run, its goals, and its logs',
      () async {
        final store = _InMemoryHealthDataStore();
        final repo = ChallengeRepository(store);
        final templates = await repo.loadTemplates();
        final runA = await repo.createRunFromTemplate(
          templates.first,
          title: 'Run A',
          startDate: '2027-01-01',
        );
        final runB = await repo.createRunFromTemplate(
          templates.first,
          title: 'Run B',
          startDate: '2027-01-01',
        );
        await repo.saveDailyLog(
          ChallengeDailyLog(
            id: ChallengeDailyLog.recordIdFor(runA.id, '2027-01-01'),
            runId: runA.id,
            dateKey: '2027-01-01',
            updatedAt: HealthRecordMetadata.nowUtcIso(),
          ),
        );
        await repo.saveDailyLog(
          ChallengeDailyLog(
            id: ChallengeDailyLog.recordIdFor(runB.id, '2027-01-01'),
            runId: runB.id,
            dateKey: '2027-01-01',
            updatedAt: HealthRecordMetadata.nowUtcIso(),
          ),
        );

        await repo.deleteRun(runA.id);
        expect((await repo.loadRuns()).map((r) => r.id).toList(), [runB.id]);
        expect(await repo.loadGoalDefs(runA.id), isEmpty);
        expect(await repo.loadDailyLogsForRun(runA.id), isEmpty);
        expect(await repo.loadGoalDefs(runB.id), isNotEmpty);
        expect(await repo.loadDailyLogsForRun(runB.id), hasLength(1));
      },
    );

    test(
      'updateGoalReminderTimes edits in-place without bumping version',
      () async {
        final store = _InMemoryHealthDataStore();
        final repo = ChallengeRepository(store);
        final goal = ChallengeGoalDef(
          id: 'g_walk',
          runId: 'r1',
          label: 'Outdoor walk',
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        await repo.saveGoalDef(goal);

        final updated = await repo.updateGoalReminderTimes(goal, <String>[
          '18:00',
          '09:00',
          '09:00',
        ]);
        expect(updated.id, goal.id);
        expect(updated.version, 1);
        expect(updated.effectiveFrom, '2027-01-01');
        expect(updated.reminderTimes, ['09:00', '18:00']);
      },
    );

    test(
      'buildChallengeGoalReminderSlots coalesces times and skips completed/wrong-cadence goals',
      () {
        final run = ChallengeRun(
          id: 'r1',
          title: 'Winter 75',
          startDate: '2027-01-01', // Day 1 = Gym Day
          dayRhythm: ChallengeDayRhythm.gymOnOddDays,
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        final gWalk = ChallengeGoalDef(
          id: 'g_walk',
          runId: 'r1',
          label: 'Walk',
          reminderTimes: const ['09:00', '17:00'],
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        final gWater = ChallengeGoalDef(
          id: 'g_water',
          runId: 'r1',
          label: '3L water',
          type: ChallengeGoalType.numeric,
          targetValue: 3000,
          reminderTimes: const ['09:00'],
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        final gRest = ChallengeGoalDef(
          id: 'g_rest',
          runId: 'r1',
          label: 'Mobility',
          cadence: ChallengeGoalCadence.restDay,
          reminderTimes: const ['12:00'],
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );

        final slots = buildChallengeGoalReminderSlots(
          runs: [run],
          goalsByRunId: {
            'r1': [gWalk, gWater, gRest],
          },
          resolvedEntriesByRunId: {
            'r1': {
              // Water already met today (e.g. via autofill).
              'g_water': const ChallengeGoalEntry(value: 3100),
            },
          },
          todayKey: '2027-01-01', // Gym Day
        );

        expect(slots.map((s) => s.timeKey).toList(), [
          '09:00',
          '12:00',
          '17:00',
        ]);
        // 09:00 coalesces Walk (pending) + Water (completed -> skipToday).
        final morning = slots[0];
        expect(morning.items.length, 2);
        expect(morning.skipToday, isFalse);
        expect(morning.pendingToday.map((i) => i.goalId), ['g_walk']);
        expect(morning.booleanTargets.map((i) => i.goalId), ['g_walk']);

        // 12:00 Rest Day goal skipped on Gym Day.
        expect(slots[1].skipToday, isTrue);

        // 17:00 Walk still pending.
        expect(slots[2].skipToday, isFalse);
      },
    );
  });

  testWidgets(
    'enabling reminder setting in Today screen invokes ChallengeReminderScheduler',
    (tester) async {
      final store = _InMemoryHealthDataStore();
      final repo = ChallengeRepository(store);
      final templates = await repo.loadTemplates();
      await repo.createRunFromTemplate(
        templates.first,
        title: 'My 75-Day Run',
        startDate: '2027-01-01',
      );
      final scheduler = _FakeChallengeReminderScheduler();

      await tester.pumpWidget(
        MaterialApp(
          home: ChallengeTodayScreen(
            store: store,
            reminderScheduler: scheduler,
            clock: () => DateTime(2027, 1, 1, 10, 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Daily reminder'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Reminder'));
      await tester.pumpAndSettle();

      expect(scheduler.syncCalls, isNotEmpty);
      expect(scheduler.syncCalls.last.settings.enabled, isTrue);
      expect(scheduler.syncCalls.last.activeRunCount, 1);
    },
  );

  testWidgets(
    'first open after midnight rollover freezes unfrozen past log with targetSnapshot',
    (tester) async {
      final store = _InMemoryHealthDataStore();
      final repo = ChallengeRepository(store);
      final run = ChallengeRun(
        id: 'r_rollover',
        title: 'Rollover Run',
        startDate: '2027-01-01',
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      await repo.saveRun(run);
      final goal = ChallengeGoalDef(
        id: 'g_pages',
        runId: run.id,
        label: 'Read coding book',
        type: ChallengeGoalType.numeric,
        targetValue: 10,
        unit: 'pages',
        effectiveFrom: '2027-01-01',
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      await repo.saveGoalDef(goal);
      await repo.saveDailyLog(
        ChallengeDailyLog(
          id: ChallengeDailyLog.recordIdFor(run.id, '2027-01-01'),
          runId: run.id,
          dateKey: '2027-01-01',
          entries: const {'g_pages': ChallengeGoalEntry(value: 12)},
          isFrozen: false,
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChallengeTodayScreen(
            store: store,
            clock: () => DateTime(2027, 1, 2, 8, 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pastLog = await repo.loadDailyLog(run.id, '2027-01-01');
      expect(pastLog, isNotNull);
      expect(pastLog!.isFrozen, isTrue);
      expect(pastLog.evaluatedComplete, isTrue);
      expect(pastLog.entries['g_pages']?.targetSnapshot?.targetValue, 10);
    },
  );
}
