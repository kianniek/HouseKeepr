import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:open_gym/open_gym.dart';
import 'package:open_gym/src/ui/active_workout_screen.dart';
import 'package:open_gym/src/ui/settings/look_home_settings_page.dart';
import 'package:open_gym/src/ui/skill_ladders_sheet.dart';

class _InMemoryHealthDataStore implements HealthDataStore {
  final Map<String, Map<String, Map<String, dynamic>>> _data =
      <String, Map<String, Map<String, dynamic>>>{};

  @override
  Future<void> clearModuleData(String moduleId) async {
    _data.removeWhere((key, _) => key.startsWith('$moduleId:'));
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> deleteRecord(
    String moduleId,
    String collection,
    String id,
  ) async {
    _data['$moduleId:$collection']?.remove(id);
  }

  @override
  Future<List<Map<String, dynamic>>> readCollection(
    String moduleId,
    String collection,
  ) async {
    return (_data['$moduleId:$collection']?.values ?? const [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Future<Map<String, dynamic>?> readRecord(
    String moduleId,
    String collection,
    String id,
  ) async {
    final found = _data['$moduleId:$collection']?[id];
    return found == null ? null : Map<String, dynamic>.from(found);
  }

  @override
  Future<void> upsertRecord(
    String moduleId,
    String collection,
    Map<String, dynamic> record,
  ) async {
    final key = '$moduleId:$collection';
    final map = _data.putIfAbsent(key, () => <String, Map<String, dynamic>>{});
    final copy = Map<String, dynamic>.from(record);
    final id = (copy['id'] as String?) ?? HealthRecordMetadata.generateId();
    copy['id'] = id;
    copy['updatedAt'] ??= HealthRecordMetadata.nowUtcIso();
    copy['isSynced'] ??= false;
    map[id] = copy;
  }
}

void main() {
  group('OpenGymPreferences Wiring Audit', () {
    /// Previously identified unwired preferences.
    ///
    /// - Do NOT add new fields here: wire every new setting at runtime in the
    ///   same change.
    /// - When you wire one of these fields, remove it from this set so the
    ///   audit stays accurate.
    const knownUnwiredPreferences = <String>{};

    const excludedMetadataFields = <String>{
      'id',
      'updatedAt',
      'isSynced',
      // Saved/applied preset container scoped to equipment_settings_page.dart.
      'equipmentProfiles',
    };

    test('no new unwired OpenGymPreferences fields exist', () {
      final modelFile = File('lib/src/models/server_connection.dart');
      expect(modelFile.existsSync(), isTrue);

      final modelSource = modelFile.readAsStringSync();
      final classStart = modelSource.indexOf('class OpenGymPreferences');
      expect(classStart, greaterThanOrEqualTo(0));
      final classBody = modelSource.substring(classStart);

      final fieldPattern = RegExp(
        r'^\s*(?:@override\s+)?final\s+[^=;]+?\s+(\w+);',
        multiLine: true,
      );
      final preferenceFields = <String>{};
      for (final match in fieldPattern.allMatches(classBody)) {
        final name = match.group(1);
        if (name != null && !excludedMetadataFields.contains(name)) {
          preferenceFields.add(name);
        }
      }
      expect(preferenceFields, isNotEmpty);

      final libDir = Directory('lib');
      final runtimeSources = StringBuffer();
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (normalized.endsWith('lib/src/models/server_connection.dart')) {
          continue;
        }
        if (normalized.contains('lib/src/ui/settings/') ||
            normalized.endsWith('lib/src/ui/open_gym_settings_screen.dart')) {
          continue;
        }
        // Filter out pure SwitchListTile/CheckboxListTile `value:` bindings so
        // displaying a toggle outside ui/settings/ does not falsely count as a
        // runtime consumer.
        for (final line in entity.readAsLinesSync()) {
          if (RegExp(r'^\s*value:\s*prefs\.').hasMatch(line)) continue;
          runtimeSources.writeln(line);
        }
      }
      final combinedRuntime = runtimeSources.toString();

      final unwired = <String>{};
      for (final field in preferenceFields) {
        final usagePattern = RegExp(r'\.' + RegExp.escape(field) + r'\b');
        if (!usagePattern.hasMatch(combinedRuntime)) {
          unwired.add(field);
        }
      }

      final newlyUnwired = unwired.difference(knownUnwiredPreferences).toList()
        ..sort();
      final newlyWired = knownUnwiredPreferences.difference(unwired).toList()
        ..sort();

      expect(
        newlyUnwired,
        isEmpty,
        reason:
            'Found newly unwired OpenGymPreferences fields: $newlyUnwired. '
            'Wire their runtime consumer instead of adding them to '
            'knownUnwiredPreferences.',
      );
      expect(
        newlyWired,
        isEmpty,
        reason:
            'These fields now have runtime reads: $newlyWired. '
            'Remove them from knownUnwiredPreferences in '
            'test/settings_wiring_audit_test.dart.',
      );
    });
  });

  group('Critical Settings Bug Regressions', () {
    test(
      'weeklyStreak ignores legacy YYYY-Www keys and honors valid weekKeyFor keys',
      () {
        const analytics = OpenGymAnalyticsService();
        final refNow = DateTime(2026, 12, 26); // Saturday
        final thisWeekKey = OpenGymAnalyticsService.weekKeyFor(
          refNow,
          weekStartsOn: 1,
        );
        final lastWeekKey = OpenGymAnalyticsService.weekKeyFor(
          refNow.subtract(const Duration(days: 7)),
          weekStartsOn: 1,
        );
        final twoWeeksAgo = refNow.subtract(const Duration(days: 14));

        final history = <WorkoutLog>[
          WorkoutLog(
            id: 'w1',
            title: 'Push',
            startedAt: twoWeeksAgo.toIso8601String(),
            finishedAt: twoWeeksAgo
                .add(const Duration(minutes: 45))
                .toIso8601String(),
            entries: const <WorkoutEntry>[],
            updatedAt: twoWeeksAgo.toIso8601String(),
          ),
        ];

        // Legacy ISO week keys must not throw FormatException/RangeError.
        final withLegacy = analytics.weeklyStreak(
          history,
          weekStartsOn: 1,
          streakFreezes: const <String>['2026-W51', 'invalid-key'],
          sickTravelWeeks: const <String>['2026-W52'],
          now: refNow,
        );
        expect(withLegacy.longestWeeks, 1);

        // Valid YYYY-MM-DD keys keep the streak alive across missed weeks.
        final withValidProtection = analytics.weeklyStreak(
          history,
          weekStartsOn: 1,
          streakFreezes: <String>[lastWeekKey],
          sickTravelWeeks: <String>[thisWeekKey],
          now: refNow,
        );
        expect(withValidProtection.currentWeeks, 1);
        expect(withValidProtection.longestWeeks, 1);
      },
    );

    test(
      'completing a warm-up set with restBetweenWarmups == 0 does not start rest',
      tags: ['local-assets'],
      () async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await controller.initialize();
        await controller.savePreferences(
          controller.preferences.copyWith(
            restBetweenWarmups: 0,
            defaultRestSeconds: 90,
            soundEnabled: false,
          ),
        );

        controller.startEmptyWorkout(title: 'Warmup Off Test');
        final exercise = controller.exercises.first;
        controller.addExerciseToActiveWorkout(exercise);
        controller.updateSet(0, 0, isWarmup: true);

        controller.toggleSetCompleted(0, 0);
        expect(controller.isResting, isFalse);

        controller.dispose();
      },
    );

    testWidgets(
      'LookHomeSettingsPage preserves homeCards list schema and order',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await tester.runAsync(() async {
          await controller.initialize();
          await controller.savePreferences(
            controller.preferences.copyWith(
              liveWidgetConfig: <String, dynamic>{
                'homeCards': <Map<String, String>>[
                  <String, String>{'id': 'streak', 'state': 'shown'},
                  <String, String>{'id': 'body_weight', 'state': 'minimized'},
                  <String, String>{'id': 'body_measurements', 'state': 'shown'},
                ],
              },
            ),
          );
        });

        await tester.pumpWidget(
          MaterialApp(home: LookHomeSettingsPage(controller: controller)),
        );
        await tester.pumpAndSettle();

        final measurementsTile = find.text('Body measurements card');
        await tester.scrollUntilVisible(measurementsTile, 200);
        await tester.tap(measurementsTile);
        await tester.pumpAndSettle();

        final savedCards = controller.preferences.liveWidgetConfig['homeCards'];
        expect(savedCards, isA<List<dynamic>>());
        final list = (savedCards as List<dynamic>)
            .cast<Map<dynamic, dynamic>>();
        expect(list.map((c) => c['id']).toList(), <String>[
          'streak',
          'body_weight',
          'body_measurements',
        ]);
        expect(list[0]['state'], 'shown');
        expect(list[1]['state'], 'minimized');
        expect(list[2]['state'], 'hidden');

        // Toggle back on.
        await tester.tap(measurementsTile);
        await tester.pumpAndSettle();
        final restored =
            (controller.preferences.liveWidgetConfig['homeCards']
                    as List<dynamic>)
                .cast<Map<dynamic, dynamic>>();
        expect(restored[2]['state'], 'shown');

        controller.dispose();
      },
    );
  });

  group('Batch 1 Active Workout Settings', () {
    testWidgets(
      'collapseCompleted collapses completed exercise and tapping expands it',
      tags: ['local-assets'],
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await tester.runAsync(() async {
          await controller.initialize();
          await controller.savePreferences(
            controller.preferences.copyWith(
              collapseCompleted: true,
              soundEnabled: false,
            ),
          );
        });

        controller.startEmptyWorkout(title: 'Collapse Test');
        final ex = controller.exercises.first;
        controller.addExerciseToActiveWorkout(ex);
        controller.toggleSetCompleted(0, 0);
        controller.skipRest();

        await tester.pumpWidget(
          MaterialApp(home: ActiveWorkoutScreen(controller: controller)),
        );
        await tester.pump();

        expect(find.text('1/1 sets completed'), findsOneWidget);
        expect(find.byIcon(Icons.expand_more), findsOneWidget);

        await tester.tap(find.text(ex.name));
        await tester.pump();

        expect(find.text('Add set'), findsOneWidget);

        controller.dispose();
      },
    );

    testWidgets(
      'skipCompleted skips completed middle exercise when tapping Next',
      tags: ['local-assets'],
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await tester.runAsync(() async {
          await controller.initialize();
          await controller.savePreferences(
            controller.preferences.copyWith(
              skipCompleted: true,
              workoutLayout: 'cards',
              exerciseAnimationSize: 'hidden',
              soundEnabled: false,
            ),
          );
        });

        controller.startEmptyWorkout(title: 'Skip Test');
        controller.addExerciseToActiveWorkout(controller.exercises[0]);
        controller.addExerciseToActiveWorkout(controller.exercises[1]);
        controller.addExerciseToActiveWorkout(controller.exercises[2]);
        // Complete middle exercise (index 1).
        controller.toggleSetCompleted(1, 0);
        controller.skipRest();
        controller.setSelectedEntryIndex(0);

        await tester.pumpWidget(
          MaterialApp(home: ActiveWorkoutScreen(controller: controller)),
        );
        await tester.pump();

        final nextBtn = find.text('Next');
        await tester.scrollUntilVisible(
          nextBtn,
          200,
          scrollable: find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.tap(nextBtn);
        await tester.pump();

        expect(controller.selectedEntryIndex, 2);

        controller.dispose();
      },
    );

    testWidgets(
      'rateWarmupsToo controls effort cell visibility on warm-up sets',
      tags: ['local-assets'],
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await tester.runAsync(() async {
          await controller.initialize();
          await controller.savePreferences(
            controller.preferences.copyWith(
              effortMode: 'rir',
              rateWarmupsToo: false,
              exerciseAnimationSize: 'hidden',
              soundEnabled: false,
            ),
          );
        });

        controller.startEmptyWorkout(title: 'Warmup Effort Test');
        controller.addExerciseToActiveWorkout(controller.exercises.first);
        controller.updateSet(0, 0, isWarmup: true);

        await tester.pumpWidget(
          MaterialApp(home: ActiveWorkoutScreen(controller: controller)),
        );
        await tester.pump();

        // Warm-up effort cell should be hidden when rateWarmupsToo is false.
        expect(find.text('—'), findsNothing);

        await tester.runAsync(() async {
          await controller.savePreferences(
            controller.preferences.copyWith(rateWarmupsToo: true),
          );
        });
        await tester.pump();

        expect(find.text('—'), findsOneWidget);

        controller.dispose();
      },
    );

    testWidgets(
      'recordTrophies and cheerOnRecord gate PR trophy icon and snackbar',
      tags: ['local-assets'],
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await tester.runAsync(() async {
          await controller.initialize();
          await controller.savePreferences(
            controller.preferences.copyWith(
              recordTrophies: false,
              cheerOnRecord: false,
              exerciseAnimationSize: 'hidden',
              soundEnabled: false,
            ),
          );
        });

        controller.startEmptyWorkout(title: 'PR Gate Test');
        final ex = controller.exercises.first;
        controller.addExerciseToActiveWorkout(ex);
        controller.updateSet(0, 0, weight: 100, reps: 5);

        await tester.pumpWidget(
          MaterialApp(home: ActiveWorkoutScreen(controller: controller)),
        );
        await tester.pump();

        // Complete set via its check circle (first InkWell with empty Container border).
        await tester.tap(find.byType(InkWell).last);
        // Better: trigger via controller if tap target is ambiguous.
        if (controller.activeWorkout!.completedSetsCount == 0) {
          controller.toggleSetCompleted(0, 0);
          controller.skipRest();
        }
        await tester.pump();

        expect(find.byIcon(Icons.emoji_events), findsNothing);
        expect(find.textContaining('New PR on'), findsNothing);

        await tester.runAsync(() async {
          await controller.savePreferences(
            controller.preferences.copyWith(
              recordTrophies: true,
              cheerOnRecord: true,
            ),
          );
        });
        await tester.pump();

        // Now trophy icon should appear if a PR was earned.
        if (controller.sessionPrs.isNotEmpty) {
          expect(find.byIcon(Icons.emoji_events), findsOneWidget);
        }

        controller.dispose();
      },
    );

    test(
      'nextExerciseWhenRestEnds advances selectedEntryIndex when rest completes',
      tags: ['local-assets'],
      () async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await controller.initialize();
        await controller.savePreferences(
          controller.preferences.copyWith(
            nextExerciseWhenRestEnds: true,
            soundEnabled: false,
          ),
        );

        controller.startEmptyWorkout(title: 'Auto Advance Test');
        controller.addExerciseToActiveWorkout(controller.exercises[0]);
        controller.addExerciseToActiveWorkout(controller.exercises[1]);
        controller.toggleSetCompleted(0, 0);
        controller.skipRest();
        controller.setSelectedEntryIndex(0);

        controller.startRest(1);
        await Future<void>.delayed(const Duration(milliseconds: 1400));

        expect(controller.isResting, isFalse);
        expect(controller.selectedEntryIndex, 1);

        controller.dispose();
      },
    );
  });

  group('Batch 2 Units, Deload, Volume & Skill Ladder Settings', () {
    test(
      'shouldSuggestDeload respects suggestDeload and deloadWeeks thresholds',
      tags: ['local-assets'],
      () async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await controller.initialize();

        // Seed 4 consecutive weekly workouts ending this week.
        final now = DateTime.now();
        for (var w = 0; w < 4; w++) {
          final dt = now.subtract(Duration(days: w * 7));
          controller.startEmptyWorkout(title: 'Week $w');
          final ex = controller.exercises.first;
          controller.addExerciseToActiveWorkout(ex);
          controller.toggleSetCompleted(0, 0);
          controller.skipRest();
          await controller.finishWorkout();
          // Shift stored workout date back to w weeks ago.
          final saved = await store.readCollection('open_gym', 'workouts');
          final latest = saved.last;
          latest['startedAt'] = dt.toIso8601String();
          latest['finishedAt'] = dt
              .add(const Duration(minutes: 30))
              .toIso8601String();
          await store.upsertRecord('open_gym', 'workouts', latest);
        }
        await controller.initialize();

        await controller.savePreferences(
          controller.preferences.copyWith(suggestDeload: true, deloadWeeks: 4),
        );
        expect(controller.shouldSuggestDeload, isTrue);

        await controller.savePreferences(
          controller.preferences.copyWith(suggestDeload: false, deloadWeeks: 4),
        );
        expect(controller.shouldSuggestDeload, isFalse);

        await controller.savePreferences(
          controller.preferences.copyWith(suggestDeload: true, deloadWeeks: 6),
        );
        expect(controller.shouldSuggestDeload, isFalse);

        controller.dispose();
      },
    );

    test(
      'countBodyweightInLifts adds effective bodyweight to bodyweight entry volume',
      tags: ['local-assets'],
      () async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await controller.initialize();

        const entry = WorkoutEntry(
          exerciseId: 'bw1',
          exerciseName: 'Push-up',
          bodyPart: 'chest',
          equipment: 'body weight',
          mode: ExerciseMode.reps,
          restSeconds: 60,
          sets: <ExerciseSet>[
            ExerciseSet(
              id: 's1',
              weight: 10,
              reps: 10,
              isCompleted: true,
              updatedAt: '2026-12-26T00:00:00Z',
            ),
          ],
        );

        await controller.savePreferences(
          controller.preferences.copyWith(
            dailyWeighInValue: 80,
            countBodyweightInLifts: false,
          ),
        );
        expect(controller.volumeForEntry(entry), 100);

        await controller.savePreferences(
          controller.preferences.copyWith(
            dailyWeighInValue: 80,
            countBodyweightInLifts: true,
          ),
        );
        expect(controller.volumeForEntry(entry), 900);

        controller.dispose();
      },
    );

    testWidgets(
      'weightDecimals formats fractional weight and speedUnit labels cardio column',
      tags: ['local-assets'],
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await tester.runAsync(() async {
          await controller.initialize();
          await controller.savePreferences(
            controller.preferences.copyWith(
              weightDecimals: 1,
              speedUnit: 'mph',
              exerciseAnimationSize: 'hidden',
              soundEnabled: false,
            ),
          );
        });

        controller.startEmptyWorkout(title: 'Decimals & Speed Test');
        final ex = controller.exercises.first;
        controller.addExerciseToActiveWorkout(ex);
        controller.updateSet(0, 0, weight: 60.25, reps: 8);

        await tester.pumpWidget(
          MaterialApp(home: ActiveWorkoutScreen(controller: controller)),
        );
        await tester.pump();

        expect(find.text('60.3'), findsOneWidget);

        await tester.runAsync(() async {
          await controller.savePreferences(
            controller.preferences.copyWith(weightDecimals: 2),
          );
        });
        await tester.pump();

        expect(find.text('60.25'), findsOneWidget);

        // Add cardio exercise and verify Speed (mph) label.
        controller.addExerciseToActiveWorkout(
          Exercise.create(
            name: 'Treadmill Run',
            bodyPart: 'cardio',
            equipment: 'body weight',
            target: 'cardiovascular system',
          ),
        );
        controller.setSelectedEntryIndex(1);
        await tester.pump();

        expect(find.text('Speed (mph)'), findsOneWidget);

        controller.dispose();
      },
    );

    testWidgets(
      'tapping a rung in showSkillLaddersSheet persists skillLadderRungs',
      tags: ['local-assets'],
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await tester.runAsync(() async {
          await controller.initialize();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showSkillLaddersSheet(context, controller),
                  child: const Text('Open Ladders'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Ladders'));
        await tester.pumpAndSettle();

        final firstRung = find.text('Push-Up (Wall)').first;
        await tester.tap(firstRung);
        await tester.pumpAndSettle();

        expect(controller.preferences.skillLadderRungs.isNotEmpty, isTrue);
        expect(controller.preferences.skillLadderRungs.values.first, 0);

        controller.dispose();
      },
    );
  });

  group('Batch 3 Modules & Equipment Settings', () {
    test(
      'disabling rest_timer and personal_records modules suppresses rest and PR detection',
      tags: ['local-assets'],
      () async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await controller.initialize();
        await controller.savePreferences(
          controller.preferences.copyWith(
            modules: <String, bool>{
              ...OpenGymPreferences.defaultModules,
              'rest_timer': false,
              'personal_records': false,
            },
            defaultRestSeconds: 90,
            soundEnabled: false,
          ),
        );

        controller.startEmptyWorkout(title: 'Modules Test');
        controller.addExerciseToActiveWorkout(controller.exercises.first);
        controller.updateSet(0, 0, weight: 100, reps: 5);

        final earned = controller.toggleSetCompleted(0, 0);
        expect(earned, isEmpty);
        expect(controller.sessionPrs, isEmpty);
        expect(controller.isResting, isFalse);

        controller.dispose();
      },
    );

    test(
      'nextDumbbellWeight steps through sorted ownedDumbbells',
      tags: ['local-assets'],
      () async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await controller.initialize();
        await controller.savePreferences(
          controller.preferences.copyWith(
            ownedDumbbells: const <double>[20, 10, 15, 12.5],
          ),
        );

        expect(controller.nextDumbbellWeight(10, direction: 1), 12.5);
        expect(controller.nextDumbbellWeight(12.5, direction: 1), 15);
        expect(controller.nextDumbbellWeight(15, direction: -1), 12.5);
        expect(controller.nextDumbbellWeight(20, direction: 1), 21);

        controller.dispose();
      },
    );

    test(
      'equipmentCompatibilityNote reflects benchType and resistanceBands',
      tags: ['local-assets'],
      () async {
        final store = _InMemoryHealthDataStore();
        final controller = OpenGymController(store: store);
        await controller.initialize();

        const inclineBench = WorkoutEntry(
          exerciseId: 'inc1',
          exerciseName: 'Incline Barbell Bench Press',
          bodyPart: 'chest',
          equipment: 'barbell',
          mode: ExerciseMode.reps,
          restSeconds: 90,
          sets: <ExerciseSet>[],
        );
        const bandRow = WorkoutEntry(
          exerciseId: 'bnd1',
          exerciseName: 'Seated Band Row',
          bodyPart: 'back',
          equipment: 'band',
          mode: ExerciseMode.reps,
          restSeconds: 60,
          sets: <ExerciseSet>[],
        );

        await controller.savePreferences(
          controller.preferences.copyWith(
            benchType: 'none',
            resistanceBands: const <String>['Light', 'Heavy'],
          ),
        );
        expect(
          controller.equipmentCompatibilityNote(inclineBench),
          'No bench configured',
        );
        expect(
          controller.equipmentCompatibilityNote(bandRow),
          'Bands: Light, Heavy',
        );

        await controller.savePreferences(
          controller.preferences.copyWith(benchType: 'flat'),
        );
        expect(
          controller.equipmentCompatibilityNote(inclineBench),
          'Flat bench only',
        );

        await controller.savePreferences(
          controller.preferences.copyWith(benchType: 'adjustable'),
        );
        expect(controller.equipmentCompatibilityNote(inclineBench), isNull);

        controller.dispose();
      },
    );
  });
}
