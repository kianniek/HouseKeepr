import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/src/contracts/health_data_store.dart';
import 'package:health_keepr/src/food_tracker/ai/nutrition_estimator.dart';
import 'package:health_keepr/src/food_tracker/ml/nutrition_catalog.dart';
import 'package:health_keepr/src/food_tracker/ml/nutrition_mapper.dart';
import 'package:health_keepr/src/food_tracker/models/meal_log.dart';
import 'package:health_keepr/src/food_tracker/models/meal_type.dart';
import 'package:health_keepr/src/food_tracker/models/nutrition_food.dart';
import 'package:health_keepr/src/food_tracker/storage/food_tracker_repository.dart';
import 'package:health_keepr/src/food_tracker/sync/nutrition_health_connect_gateway.dart';
import 'package:health_keepr/src/food_tracker/ui/food_note_card.dart';
import 'package:health_keepr/src/food_tracker/ui/food_tracker_screen.dart';
import 'package:health_keepr/src/food_tracker/ui/manual_food_add_sheet.dart';

class _InMemoryHealthDataStore implements HealthDataStore {
  final Map<String, Map<String, Map<String, Map<String, dynamic>>>> _data =
      <String, Map<String, Map<String, Map<String, dynamic>>>>{};

  Map<String, Map<String, dynamic>> _bucket(String moduleId, String collection) {
    return _data
        .putIfAbsent(
          moduleId,
          () => <String, Map<String, Map<String, dynamic>>>{},
        )
        .putIfAbsent(collection, () => <String, Map<String, dynamic>>{});
  }

  @override
  Future<void> upsertRecord(
    String moduleId,
    String collection,
    Map<String, dynamic> record,
  ) async {
    final id = record['id']?.toString() ?? '';
    _bucket(moduleId, collection)[id] = Map<String, dynamic>.from(record);
  }

  @override
  Future<List<Map<String, dynamic>>> readCollection(
    String moduleId,
    String collection,
  ) async {
    return _bucket(moduleId, collection)
        .values
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Future<Map<String, dynamic>?> readRecord(
    String moduleId,
    String collection,
    String id,
  ) async {
    final found = _bucket(moduleId, collection)[id];
    return found == null ? null : Map<String, dynamic>.from(found);
  }

  @override
  Future<void> deleteRecord(
    String moduleId,
    String collection,
    String id,
  ) async {
    _bucket(moduleId, collection).remove(id);
  }

  @override
  Future<void> clearModuleData(String moduleId) async {
    _data.remove(moduleId);
  }

  @override
  Future<void> close() async {}
}

class _FakeHealthConnectGateway implements NutritionHealthConnectGateway {
  @override
  Future<NutritionHealthConnectStatus> getSdkStatus() async =>
      NutritionHealthConnectStatus.unavailable;

  @override
  Future<bool> hasWriteNutritionPermission() async => false;

  @override
  Future<bool> requestWriteNutritionPermission() async => false;

  @override
  Future<bool> hasReadNutritionAndActivityPermissions() async => false;

  @override
  Future<bool> requestAllNutritionPermissions() async => false;

  @override
  Future<void> openHealthConnectSettings() async {}

  @override
  Future<String?> writeNutritionRecord(MealLog log) async => null;

  @override
  Future<HealthConnectDailySyncData?> readNutritionAndActiveCalories(
    DateTime start,
    DateTime end,
  ) async =>
      null;

  @override
  Future<int> pruneOrphanedNutritionRecords({
    required List<String> validLocalIds,
    required List<String> validHcIds,
  }) async =>
      0;
}

class _FakeLlmRunner implements OnDeviceLlmRunner {
  @override
  Future<bool> isModelReady() async => false;

  @override
  Future<String?> generateNutritionJson(String prompt) async => null;
}

class _ControlledEstimator implements NutritionEstimator {
  final Map<String, Completer<NutritionEstimate?>> completers =
      <String, Completer<NutritionEstimate?>>{};

  @override
  Future<NutritionEstimate?> estimate({
    required String foodName,
    double? servingGrams,
  }) {
    final completer = Completer<NutritionEstimate?>();
    completers[foodName] = completer;
    return completer.future;
  }
}

NutritionCatalog _noteTestCatalog() {
  return NutritionCatalog.fromFoods(const <NutritionFood>[
    NutritionFood(
      id: 'muesli',
      name: 'Muesli',
      category: 'grain',
      kcalPer100g: 360,
      proteinPer100g: 10,
      carbsPer100g: 60,
      fatPer100g: 6,
      defaultServingGrams: 50,
      servingLabel: '1 portion (50g)',
    ),
    NutritionFood(
      id: 'kwark',
      name: 'Kwark',
      category: 'dairy',
      kcalPer100g: 61,
      proteinPer100g: 9.5,
      carbsPer100g: 3.5,
      fatPer100g: 0.2,
      defaultServingGrams: 150,
      servingLabel: '1 bowl (150g)',
    ),
    NutritionFood(
      id: 'banana',
      name: 'Banana',
      category: 'fruit',
      kcalPer100g: 89,
      proteinPer100g: 1.1,
      carbsPer100g: 23,
      fatPer100g: 0.3,
      defaultServingGrams: 120,
      servingLabel: '1 medium (120g)',
    ),
  ]);
}

Widget _buildScreen({
  required _InMemoryHealthDataStore store,
  required NutritionCatalog catalog,
  NutritionEstimator? estimator,
}) {
  return MaterialApp(
    home: FoodTrackerScreen(
      store: store,
      catalog: catalog,
      healthConnectGateway: _FakeHealthConnectGateway(),
      estimator:
          estimator ??
          HybridNutritionEstimator(
            catalog: catalog,
            llmRunner: _FakeLlmRunner(),
          ),
    ),
  );
}

void main() {
  group('FoodNoteCard integration & widget tests', () {
    testWidgets(
      'typing compound meal resolves badge, creates trailing line, and updates summary + meal card',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final catalog = _noteTestCatalog();
        await tester.pumpWidget(_buildScreen(store: store, catalog: catalog));
        await tester.pumpAndSettle();

        expect(find.text('Quick Food Notes'), findsOneWidget);

        // Select Breakfast explicitly so meal bucket assertion is deterministic
        await tester.tap(find.text('Auto'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Breakfast').last);
        await tester.pumpAndSettle();

        final firstNoteField = find
            .descendant(
              of: find.byType(FoodNoteCard),
              matching: find.byType(TextField),
            )
            .first;

        await tester.enterText(firstNoteField, '40g muesli en 50g kwark');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();

        // 40g muesli (144 kcal, 4g P) + 50g kwark (30.5 kcal, 4.75g P) = 175 kcal, 9g P
        expect(find.text('~175 kcal · 9g P'), findsOneWidget);
        expect(find.text('175 / 2000 kcal'), findsOneWidget);
        expect(find.text('Muesli & Kwark'), findsOneWidget);

        // A new trailing empty line exists below the resolved line
        final noteFields = find.descendant(
          of: find.byType(FoodNoteCard),
          matching: find.byType(TextField),
        );
        expect(noteFields, findsNWidgets(2));
      },
    );

    testWidgets(
      'editing an existing resolved line updates in place without duplicating',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final catalog = _noteTestCatalog();
        await tester.pumpWidget(_buildScreen(store: store, catalog: catalog));
        await tester.pumpAndSettle();

        final firstNoteField = find
            .descendant(
              of: find.byType(FoodNoteCard),
              matching: find.byType(TextField),
            )
            .first;

        await tester.enterText(firstNoteField, '50g muesli');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();

        expect(find.text('180 / 2000 kcal'), findsOneWidget);

        // Edit the same line in place
        await tester.enterText(firstNoteField, '100g muesli');
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle();

        expect(find.text('360 / 2000 kcal'), findsOneWidget);
        final saved = await FoodTrackerRepository(store).loadMealLogs();
        expect(saved, hasLength(1));
        expect(saved.first.kcal, closeTo(360, 0.1));
        expect(saved.first.rawNoteText, '100g muesli');
      },
    );

    testWidgets(
      'clearing a resolved line deletes the linked MealLog and decrements totals',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final catalog = _noteTestCatalog();
        await tester.pumpWidget(_buildScreen(store: store, catalog: catalog));
        await tester.pumpAndSettle();

        final firstNoteField = find
            .descendant(
              of: find.byType(FoodNoteCard),
              matching: find.byType(TextField),
            )
            .first;

        await tester.enterText(firstNoteField, '50g muesli');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();
        expect(find.text('180 / 2000 kcal'), findsOneWidget);

        // Clear the line text
        await tester.enterText(firstNoteField, '');
        await tester.pumpAndSettle();

        expect(find.text('0 / 2000 kcal'), findsOneWidget);
        final saved = await FoodTrackerRepository(store).loadMealLogs();
        expect(saved, isEmpty);
      },
    );

    testWidgets(
      'unrecognized text shows "?" without affecting totals and opens pre-filled ManualFoodAddSheet',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final catalog = _noteTestCatalog();
        await tester.pumpWidget(_buildScreen(store: store, catalog: catalog));
        await tester.pumpAndSettle();

        final firstNoteField = find
            .descendant(
              of: find.byType(FoodNoteCard),
              matching: find.byType(TextField),
            )
            .first;

        await tester.enterText(firstNoteField, 'mystery spacefood');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();

        expect(find.text('?'), findsOneWidget);
        expect(find.text('0 / 2000 kcal'), findsOneWidget);
        expect(await FoodTrackerRepository(store).loadMealLogs(), isEmpty);

        // Tap "?" to open ManualFoodAddSheet pre-filled
        await tester.tap(find.text('?'));
        await tester.pumpAndSettle();

        expect(find.byType(ManualFoodAddSheet), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ManualFoodAddSheet),
            matching: find.widgetWithText(TextField, 'mystery spacefood'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'tapping resolved pill opens ManualFoodAddSheet in Edit Mode and syncs edits back',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final catalog = _noteTestCatalog();
        await tester.pumpWidget(_buildScreen(store: store, catalog: catalog));
        await tester.pumpAndSettle();

        final firstNoteField = find
            .descendant(
              of: find.byType(FoodNoteCard),
              matching: find.byType(TextField),
            )
            .first;

        await tester.enterText(firstNoteField, '40g muesli en 50g kwark');
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();

        await tester.tap(find.text('~175 kcal · 9g P'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Meal'), findsOneWidget);
        expect(find.text('On-Device AI'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Calories (kcal)'),
          '210',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tester.ensureVisible(find.text('Save Changes'));
        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();

        expect(find.text('~210 kcal · 9g P'), findsOneWidget);
        expect(find.text('210 / 2000 kcal'), findsOneWidget);
      },
    );

    testWidgets(
      'two-way sync with Manual Add, meal-card delete, and date navigation',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final repo = FoodTrackerRepository(store);
        final yesterday = DateTime.now().subtract(const Duration(days: 1));
        await repo.saveMealLog(
          MealLog.create(
            foodName: 'Yesterday Banana',
            mealType: MealType.snack,
            servingGrams: 120,
            kcal: 107,
            proteinGrams: 1.3,
            carbsGrams: 27.6,
            fatGrams: 0.4,
            loggedAt: yesterday,
          ),
        );

        final catalog = _noteTestCatalog();
        await tester.pumpWidget(_buildScreen(store: store, catalog: catalog));
        await tester.pumpAndSettle();

        // Add via Manual Add -> appears in FoodNoteCard
        await tester.tap(find.text('Manual Add'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Custom'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Food name'),
          'Protein Bar',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Serving (g)'),
          '60',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Calories (kcal)'),
          '220',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tester.ensureVisible(find.text('Add Meal'));
        await tester.tap(find.text('Add Meal'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(FoodNoteCard),
            matching: find.widgetWithText(TextField, 'Protein Bar'),
          ),
          findsOneWidget,
        );

        // Delete from meal card -> removed from FoodNoteCard
        await tester.scrollUntilVisible(
          find.byTooltip('Delete meal'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Delete meal'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byType(FoodNoteCard),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(FoodNoteCard),
            matching: find.widgetWithText(TextField, 'Protein Bar'),
          ),
          findsNothing,
        );

        // Navigate to Yesterday -> loads Yesterday Banana
        await tester.scrollUntilVisible(
          find.byTooltip('Previous day'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byTooltip('Previous day'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(FoodNoteCard),
            matching: find.widgetWithText(TextField, 'Yesterday Banana'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'stale async estimate does not overwrite a newer edit',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final catalog = _noteTestCatalog();
        final estimator = _ControlledEstimator();
        await tester.pumpWidget(
          _buildScreen(store: store, catalog: catalog, estimator: estimator),
        );
        await tester.pumpAndSettle();

        final firstNoteField = find
            .descendant(
              of: find.byType(FoodNoteCard),
              matching: find.byType(TextField),
            )
            .first;

        // First edit triggers slow request
        await tester.enterText(firstNoteField, 'Muesli');
        await tester.pump(const Duration(milliseconds: 700));
        expect(estimator.completers.containsKey('Muesli'), isTrue);

        // Newer edit before first request completes
        await tester.enterText(firstNoteField, 'Banana');
        await tester.pump(const Duration(milliseconds: 700));
        expect(estimator.completers.containsKey('Banana'), isTrue);

        // Complete newer request first (Banana = 107 kcal)
        estimator.completers['Banana']!.complete(
          const NutritionEstimate(
            servingGrams: 120,
            kcal: 107,
            proteinGrams: 1.3,
            carbsGrams: 27.6,
            fatGrams: 0.4,
            source: NutritionEstimateSource.localCatalog,
            matchKind: NutritionMatchKind.exact,
            cleanedTitle: 'Banana',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('107 / 2000 kcal'), findsOneWidget);

        // Now complete stale request (Muesli = 999 kcal) -> must be ignored
        estimator.completers['Muesli']!.complete(
          const NutritionEstimate(
            servingGrams: 200,
            kcal: 999,
            proteinGrams: 20,
            carbsGrams: 100,
            fatGrams: 10,
            source: NutritionEstimateSource.localCatalog,
            matchKind: NutritionMatchKind.exact,
            cleanedTitle: 'Muesli',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('107 / 2000 kcal'), findsOneWidget);
        expect(find.text('999 / 2000 kcal'), findsNothing);
      },
    );
  });
}
