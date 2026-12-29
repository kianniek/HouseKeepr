import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:open_gym/open_gym.dart';
import 'package:open_gym/src/data/exercise_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late LocalHealthDataStore store;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('open_gym_wave1_test_');
    store = LocalHealthDataStore(storagePathProvider: () async => tempDir.path);
  });

  tearDown(() async {
    await store.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Item 2: ExerciseCatalog starter plans', () {
    test('home_bw uses Push-Up 0662, Pull-Up 0652, Plank 0463', () {
      final plans = ExerciseCatalog.starterPlans();
      final homeBw = plans.firstWhere((p) => p.id == 'home_bw');
      final ids = homeBw.templates.first.entries
          .map((e) => e.exerciseId)
          .toList();
      expect(ids, <String>['0662', '0652', '0463']);
    });

    test('includes the 4 Away from the gym starter plans', () {
      final plans = ExerciseCatalog.starterPlans();
      final ids = plans.map((p) => p.id).toSet();
      expect(
        ids,
        containsAll(<String>[
          'away_no_equipment',
          'away_dumbbells',
          'away_bands',
          'away_hotel',
        ]),
      );
      for (final id in const <String>[
        'away_no_equipment',
        'away_dumbbells',
        'away_bands',
        'away_hotel',
      ]) {
        final plan = plans.firstWhere((p) => p.id == id);
        expect(plan.templates, isNotEmpty);
        expect(plan.templates.first.entries, isNotEmpty);
      }
    });
  });

  group('Item 3: ExerciseSet, SetCluster, and warm-up cascade', () {
    test('SetCluster defaults to 15s and contributes to volume and 1RM', () {
      const cluster = SetCluster(reps: 4);
      expect(cluster.restSeconds, 15);

      final s = ExerciseSet.create(
        weight: 100,
        reps: 6,
        setType: SetType.restpause,
        clusters: const <SetCluster>[SetCluster(reps: 3), SetCluster(reps: 2)],
        isFailure: true,
        tempo: '3-1-1-0',
        colourTag: 'red',
        note: 'Hard burst',
        restOverrideSeconds: 120,
        isCompleted: true,
      );

      expect(s.totalReps, 11);
      expect(s.volume, 1100);
      expect(s.estimated1RM(), closeTo(100 * (1 + 11 / 30.0), 0.01));

      final roundTrip = ExerciseSet.fromJson(s.toJson());
      expect(roundTrip.isFailure, isTrue);
      expect(roundTrip.tempo, '3-1-1-0');
      expect(roundTrip.colourTag, 'red');
      expect(roundTrip.note, 'Hard burst');
      expect(roundTrip.restOverrideSeconds, 120);
      expect(roundTrip.clusters, hasLength(2));
      expect(roundTrip.clusters.first.restSeconds, 15);
    });

    test(
      'warm-up weight edits cascade to subsequent warm-ups without crossing into work sets',
      () async {
        final controller = OpenGymController(store: store);
        await controller.initialize();

        controller.startEmptyWorkout(title: 'Cascade Test');
        final bench = ExerciseCatalog.builtInExercises.firstWhere(
          (e) => e.id == '0025',
        );
        controller.addExerciseToActiveWorkout(bench);

        // Build 2 warm-ups followed by 2 work sets.
        controller.updateSet(0, 0, isWarmup: true, weight: 0, reps: 10);
        controller.addSet(0); // set 1
        controller.updateSet(0, 1, isWarmup: true, weight: 0, reps: 5);
        controller.addSet(0); // set 2 (work)
        controller.updateSet(0, 2, isWarmup: false, weight: 0, reps: 5);

        // Edit warm-up row 0 weight -> should cascade to warm-up row 1, NOT work row 2.
        controller.updateSet(0, 0, weight: 40);
        final sets = controller.activeWorkout!.entries[0].sets;
        expect(sets[0].weight, 40);
        expect(sets[1].weight, 40);
        expect(sets[2].weight, 0);
        controller.dispose();
      },
    );
  });

  group('Item 4: ProgressionService fixes', () {
    const svc = ProgressionService();

    WorkoutLog makeLog({
      required String id,
      required String startedAt,
      required String exerciseId,
      required List<ExerciseSet> sets,
    }) {
      return WorkoutLog(
        id: id,
        title: 'Test',
        startedAt: startedAt,
        finishedAt: startedAt,
        entries: <WorkoutEntry>[
          WorkoutEntry(
            exerciseId: exerciseId,
            exerciseName: 'Lift',
            bodyPart: 'chest',
            equipment: 'barbell',
            sets: sets,
          ),
        ],
        updatedAt: startedAt,
      );
    }

    test('steady vs double progression behave distinctly', () {
      const entry = WorkoutTemplateEntry(
        exerciseId: '0025',
        exerciseName: 'Barbell Bench Press',
        bodyPart: 'chest',
        equipment: 'barbell',
        targetSets: 3,
        targetRepsMin: 8,
        targetReps: 12,
        defaultWeight: 80,
      );
      final history = <WorkoutLog>[
        makeLog(
          id: 'w1',
          startedAt: '2026-01-01T10:00:00Z',
          exerciseId: '0025',
          sets: <ExerciseSet>[
            ExerciseSet.create(weight: 80, reps: 10, isCompleted: true),
            ExerciseSet.create(weight: 80, reps: 8, isCompleted: true),
            ExerciseSet.create(weight: 80, reps: 8, isCompleted: true),
          ],
        ),
      ];

      final doubleRx = svc.prescribe(
        entry: entry,
        history: history,
        routinePolicy: 'double',
      );
      final steadyRx = svc.prescribe(
        entry: entry,
        history: history,
        routinePolicy: 'steady',
      );

      expect(doubleRx.reps, 9); // lowReps + 1
      expect(steadyRx.reps, 10); // holds at 10 until all sets match 10
    });

    test(
      'greyskull isClean uses AMRAP top set and doubles increment on 2x',
      () {
        const entry = WorkoutTemplateEntry(
          exerciseId: '0025',
          exerciseName: 'Barbell Bench Press',
          bodyPart: 'chest',
          equipment: 'barbell',
          targetSets: 3,
          targetReps: 5,
          defaultWeight: 80,
        );
        final doubledHistory = <WorkoutLog>[
          makeLog(
            id: 'w1',
            startedAt: '2026-01-01T10:00:00Z',
            exerciseId: '0025',
            sets: <ExerciseSet>[
              ExerciseSet.create(weight: 80, reps: 5, isCompleted: true),
              ExerciseSet.create(weight: 80, reps: 5, isCompleted: true),
              ExerciseSet.create(weight: 80, reps: 10, isCompleted: true),
            ],
          ),
        ];
        final rxDouble = svc.prescribe(
          entry: entry,
          history: doubledHistory,
          routinePolicy: 'greyskull',
        );
        expect(rxDouble.weight, 85.0); // +5kg (2 * 2.5)

        final failedAmrap = <WorkoutLog>[
          makeLog(
            id: 'w2',
            startedAt: '2026-01-01T10:00:00Z',
            exerciseId: '0025',
            sets: <ExerciseSet>[
              ExerciseSet.create(weight: 80, reps: 5, isCompleted: true),
              ExerciseSet.create(weight: 80, reps: 5, isCompleted: true),
              ExerciseSet.create(weight: 80, reps: 4, isCompleted: true),
            ],
          ),
        ];
        final rxFail = svc.prescribe(
          entry: entry,
          history: failedAmrap,
          routinePolicy: 'greyskull',
        );
        expect(rxFail.weight, 72.5); // 80 * 0.9 = 72 -> snapped to 2.5
      },
    );

    test('bodyweight rep ceiling adds set then suggests load', () {
      const entry = WorkoutTemplateEntry(
        exerciseId: '0662',
        exerciseName: 'Push-Up',
        bodyPart: 'chest',
        equipment: 'body weight',
        targetSets: 3,
        targetSetsMax: 4,
        targetReps: 20,
        defaultWeight: 0,
      );
      final at3Sets = <WorkoutLog>[
        makeLog(
          id: 'bw1',
          startedAt: '2026-01-01T10:00:00Z',
          exerciseId: '0662',
          sets: List<ExerciseSet>.generate(
            3,
            (_) => ExerciseSet.create(weight: 0, reps: 20, isCompleted: true),
          ),
        ),
      ];
      final rxAddSet = svc.prescribe(
        entry: entry,
        history: at3Sets,
        bodyweightRepCeiling: 20,
      );
      expect(rxAddSet.sets, 4);
      expect(rxAddSet.weight, 0);

      final at4Sets = <WorkoutLog>[
        makeLog(
          id: 'bw2',
          startedAt: '2026-01-02T10:00:00Z',
          exerciseId: '0662',
          sets: List<ExerciseSet>.generate(
            4,
            (_) => ExerciseSet.create(weight: 0, reps: 20, isCompleted: true),
          ),
        ),
      ];
      final rxAddLoad = svc.prescribe(
        entry: entry,
        history: at4Sets,
        bodyweightRepCeiling: 20,
      );
      expect(rxAddLoad.weight, greaterThan(0));
    });

    test('perSide steps in twos and ladder tracks rungs', () {
      const entry = WorkoutTemplateEntry(
        exerciseId: '4295',
        exerciseName: 'Dumbbell Walking Lunge',
        bodyPart: 'upper legs',
        equipment: 'dumbbell',
        targetSets: 3,
        targetRepsMin: 8,
        targetReps: 14,
        defaultWeight: 20,
      );
      final history = <WorkoutLog>[
        makeLog(
          id: 'p1',
          startedAt: '2026-01-01T10:00:00Z',
          exerciseId: '4295',
          sets: <ExerciseSet>[
            ExerciseSet.create(weight: 20, reps: 8, isCompleted: true),
            ExerciseSet.create(weight: 20, reps: 8, isCompleted: true),
            ExerciseSet.create(weight: 20, reps: 8, isCompleted: true),
          ],
        ),
      ];
      final rxPerSide = svc.prescribe(
        entry: entry,
        history: history,
        routinePolicy: 'steady',
        perSide: true,
      );
      expect(rxPerSide.reps, 10); // 8 + 2

      const ladderEntry = WorkoutTemplateEntry(
        exerciseId: '0662',
        exerciseName: 'Push-Up',
        bodyPart: 'chest',
        equipment: 'body weight',
        targetSets: 3,
        targetRepsMin: 5,
        targetReps: 10,
        defaultWeight: 0,
      );
      final ladderHist = <WorkoutLog>[
        makeLog(
          id: 'l1',
          startedAt: '2026-01-01T10:00:00Z',
          exerciseId: '0662',
          sets: List<ExerciseSet>.generate(
            3,
            (_) => ExerciseSet.create(weight: 0, reps: 10, isCompleted: true),
          ),
        ),
      ];
      final rxLadder = svc.prescribe(
        entry: ladderEntry,
        history: ladderHist,
        routinePolicy: 'ladder',
        ladderRung: 1,
        ladderVariations: const <String>[
          'Incline Push-Up',
          'Push-Up',
          'Diamond Push-Up',
        ],
      );
      expect(rxLadder.nextLadderRung, 2);
      expect(rxLadder.nextVariation, 'Diamond Push-Up');
    });
  });

  group('Item 5: OpenGymPreferences expansion', () {
    test('defaults match openGym and all new fields round-trip', () {
      final prefs = OpenGymPreferences(
        updatedAt: '2026-01-01T00:00:00Z',
        weekStartsOn: 7,
        countWarmupsInVolume: true,
        countBodyweightInLifts: true,
        restBetweenWarmups: 30,
        restBeforeNextExercise: 120,
        restPauseSeconds: 20,
        customSkillLadders: const <Map<String, dynamic>>[
          <String, dynamic>{
            'title': 'My Ladder',
            'bodyPart': 'chest',
            'rungs': <String>['Incline', 'Flat'],
          },
        ],
        streakFreezes: const <String>['2026-01-05'],
        sickTravelWeeks: const <String>['2026-01-12'],
        liveWidgetConfig: const <String, dynamic>{'showRest': true},
      );

      final defaults = OpenGymPreferences(updatedAt: '2026-01-01T00:00:00Z');
      expect(defaults.trainingMode, 'fixed_week');
      expect(defaults.effortMode, 'rir');
      expect(defaults.exerciseAnimationSize, 'full');
      expect(defaults.restPauseSeconds, 15);
      expect(defaults.weeklyMuscleRanges, hasLength(13));
      expect(defaults.modules, hasLength(12));

      final roundTrip = OpenGymPreferences.fromJson(prefs.toJson());
      expect(roundTrip.weekStartsOn, 7);
      expect(roundTrip.countWarmupsInVolume, isTrue);
      expect(roundTrip.countBodyweightInLifts, isTrue);
      expect(roundTrip.restBetweenWarmups, 30);
      expect(roundTrip.restBeforeNextExercise, 120);
      expect(roundTrip.restPauseSeconds, 20);
      expect(roundTrip.customSkillLadders, hasLength(1));
      expect(roundTrip.streakFreezes, <String>['2026-01-05']);
      expect(roundTrip.sickTravelWeeks, <String>['2026-01-12']);
      expect(roundTrip.liveWidgetConfig['showRest'], isTrue);
    });
  });

  group('Item 6: Analytics & PersonalRecordService', () {
    test('muscle credit 1.0 primary, 0.4 secondary, 0 explicit', () {
      const analytics = OpenGymAnalyticsService();
      final exercises = <Exercise>[
        const Exercise(
          id: '0025',
          name: 'Barbell Bench Press',
          bodyPart: 'chest',
          equipment: 'barbell',
          target: 'pectorals',
          secondaryMuscles: <String>['triceps', 'front delts'],
          updatedAt: '2026-01-01T00:00:00Z',
        ),
        const Exercise(
          id: 'custom_iso',
          name: 'Custom Iso',
          bodyPart: 'chest',
          equipment: 'machine',
          target: 'pectorals',
          secondaryMuscles: <String>['triceps'],
          muscleWeights: <String, double>{'pectorals': 1.0, 'triceps': 0.0},
          updatedAt: '2026-01-01T00:00:00Z',
        ),
      ];
      final now = DateTime.utc(2026, 1, 7, 12);
      final history = <WorkoutLog>[
        WorkoutLog(
          id: 'w1',
          title: 'Push',
          startedAt: '2026-01-06T12:00:00Z',
          entries: <WorkoutEntry>[
            WorkoutEntry(
              exerciseId: '0025',
              exerciseName: 'Barbell Bench Press',
              bodyPart: 'chest',
              equipment: 'barbell',
              sets: List<ExerciseSet>.generate(
                5,
                (_) =>
                    ExerciseSet.create(weight: 80, reps: 8, isCompleted: true),
              ),
            ),
            WorkoutEntry(
              exerciseId: 'custom_iso',
              exerciseName: 'Custom Iso',
              bodyPart: 'chest',
              equipment: 'machine',
              sets: <ExerciseSet>[
                ExerciseSet.create(weight: 40, reps: 10, isCompleted: true),
              ],
            ),
          ],
          updatedAt: '2026-01-06T12:00:00Z',
        ),
      ];

      final credits = analytics.weeklyMuscleCredit(
        history,
        exercises: exercises,
        now: now,
      );
      expect(credits['pectorals'], closeTo(6.0, 0.01));
      expect(credits['triceps'], closeTo(2.0, 0.01)); // 5 * 0.4 + 0
      expect(credits['front delts'], closeTo(2.0, 0.01));
    });

    test(
      'fatigue decay, strength decay 0.5 floor, structural balance, streak freezes',
      () {
        const analytics = OpenGymAnalyticsService();
        final now = DateTime.utc(2026, 1, 10, 12);
        final history = <WorkoutLog>[
          WorkoutLog(
            id: 'w1',
            title: 'Legs',
            startedAt: '2026-01-10T06:00:00Z', // 6 hours ago
            entries: <WorkoutEntry>[
              WorkoutEntry(
                exerciseId: '0043',
                exerciseName: 'Barbell Squat',
                bodyPart: 'upper legs',
                equipment: 'barbell',
                sets: List<ExerciseSet>.generate(
                  5,
                  (_) => ExerciseSet.create(
                    weight: 100,
                    reps: 5,
                    isCompleted: true,
                  ),
                ),
              ),
            ],
            updatedAt: '2026-01-10T06:00:00Z',
          ),
        ];

        final fatigue = analytics.muscleFatigueAndReadiness(history, now: now);
        expect(fatigue['upper legs']!.fatiguePercent, greaterThan(20));
        expect(fatigue['upper legs']!.readyLabel, startsWith('READY AGAIN'));

        expect(analytics.strengthDecayFactor(5), 1.0);
        expect(analytics.strengthDecayFactor(500), closeTo(0.5, 0.01));

        final sb = analytics.calculateStructuralBalance(
          history,
          system: StructuralBalanceSystem.poliquin,
        );
        expect(sb, isNotEmpty);
        expect(sb.first.liftName, 'Back Squat');
        expect(sb.first.status, 'balanced');

        // Streak with freeze bridging a missed week
        final streakHistory = <WorkoutLog>[
          WorkoutLog(
            id: 's1',
            title: 'W1',
            startedAt: '2026-01-05T10:00:00Z', // week of 2026-01-05
            entries: const <WorkoutEntry>[],
            updatedAt: '2026-01-05T10:00:00Z',
          ),
          WorkoutLog(
            id: 's2',
            title: 'W3',
            startedAt: '2026-01-19T10:00:00Z', // week of 2026-01-19
            entries: const <WorkoutEntry>[],
            updatedAt: '2026-01-19T10:00:00Z',
          ),
        ];
        final streak = analytics.weeklyStreak(
          streakHistory,
          weekStartsOn: 1,
          streakFreezes: const <String>['2026-01-12'],
          now: DateTime.utc(2026, 1, 20),
        );
        expect(streak.currentWeeks, 2);
        expect(streak.longestWeeks, 2);
      },
    );

    test('PersonalRecordService.baselineFor filters by beforeStartedAt', () {
      const pr = PersonalRecordService();
      final history = <WorkoutLog>[
        WorkoutLog(
          id: 'old',
          title: 'Old',
          startedAt: '2026-01-01T10:00:00Z',
          entries: <WorkoutEntry>[
            WorkoutEntry(
              exerciseId: '0025',
              exerciseName: 'Bench',
              bodyPart: 'chest',
              equipment: 'barbell',
              sets: <ExerciseSet>[
                ExerciseSet.create(weight: 80, reps: 5, isCompleted: true),
              ],
            ),
          ],
          updatedAt: '2026-01-01T10:00:00Z',
        ),
        WorkoutLog(
          id: 'newer',
          title: 'Newer',
          startedAt: '2026-01-10T10:00:00Z',
          entries: <WorkoutEntry>[
            WorkoutEntry(
              exerciseId: '0025',
              exerciseName: 'Bench',
              bodyPart: 'chest',
              equipment: 'barbell',
              sets: <ExerciseSet>[
                ExerciseSet.create(weight: 120, reps: 5, isCompleted: true),
              ],
            ),
          ],
          updatedAt: '2026-01-10T10:00:00Z',
        ),
      ];

      final backfilledBaseline = pr.baselineFor(
        '0025',
        history,
        beforeStartedAt: '2026-01-05T10:00:00Z',
      );
      expect(backfilledBaseline.bestWeight, 80);
    });
  });

  group('Item 7: Sync, CSV, Hevy API, Plan, Backfill, Typed Parse', () {
    test(
      'backup includes preferences, CSV import is idempotent, and plan merges',
      () async {
        final controller = OpenGymController(store: store);
        await controller.initialize();

        await controller.savePreferences(
          controller.preferences.copyWith(usePounds: true, weekStartsOn: 7),
        );
        final backup = await controller.exportBackupJson();
        expect(jsonDecode(backup)['preferences']['usePounds'], isTrue);

        // Strong CSV import (idempotent)
        const strongCsv =
            'Date,Workout Name,Duration,Exercise Name,Set Order,Weight,Reps,RPE,Notes\n'
            '2026-01-02 10:00:00,Push Day,45m,Barbell Bench Press,1,80,8,8,Clean\n'
            '2026-01-02 10:00:00,Push Day,45m,Barbell Bench Press,2,80,8,8.5,\n';
        final firstImport = await controller.importCsv(strongCsv);
        expect(firstImport.detectedFormat, 'strong');
        expect(firstImport.workoutsImported, 1);
        expect(firstImport.setsImported, 2);

        final secondImport = await controller.importCsv(strongCsv);
        expect(secondImport.workoutsImported, 0); // idempotent!

        final exportedCsv = await controller.exportCsv();
        expect(exportedCsv, contains('Barbell Bench Press'));

        // Plan export & import
        final planJson = await controller.exportPlanJson();
        final decodedPlan = jsonDecode(planJson) as Map<String, dynamic>;
        decodedPlan['templates'] = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'imported_plan_1',
            'name': 'Imported Plan',
            'entries': const <dynamic>[],
          },
        ];
        final mergedCount = await controller.importPlanJson(
          jsonEncode(decodedPlan),
        );
        expect(mergedCount, 1);
        expect(
          controller.templates.any((t) => t.id == 'imported_plan_1'),
          isTrue,
        );

        // Typed workout parsing & backfill
        final parsed = controller.parseTypedWorkout(
          'Barbell Bench Press 3x8 @ 85kg\nBarbell Squat 5x5 @ 100',
          title: 'Typed Session',
        );
        expect(parsed.entries, hasLength(2));
        expect(parsed.entries[0].sets, hasLength(3));
        expect(parsed.entries[0].sets.first.weight, 85);
        await controller.logPastWorkout(parsed);
        expect(controller.history.any((w) => w.id == parsed.id), isTrue);

        // Hevy API import with MockClient
        final mockClient = MockClient((req) async {
          expect(req.headers['api-key'], 'test-key');
          return http.Response(
            jsonEncode(<String, dynamic>{
              'page': 1,
              'page_count': 1,
              'workouts': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'hevy-1',
                  'title': 'Hevy Pull',
                  'start_time': '2026-01-03T10:00:00Z',
                  'end_time': '2026-01-03T10:45:00Z',
                  'exercises': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'title': 'Pull-Up',
                      'sets': <Map<String, dynamic>>[
                        <String, dynamic>{
                          'type': 'normal',
                          'weight_kg': 0,
                          'reps': 10,
                        },
                      ],
                    },
                  ],
                },
              ],
            }),
            200,
          );
        });
        final hevyRes = await controller.importFromHevyApi(
          apiKey: 'test-key',
          httpClient: mockClient,
        );
        expect(hevyRes.workoutsImported, 1);

        await controller.deleteWorkoutsOnly();
        expect(controller.history, isEmpty);

        await controller.resetEverything();
        expect(controller.preferences.usePounds, isFalse);
        controller.dispose();
      },
    );
  });
}
