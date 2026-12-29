import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:health_keepr/src/food_tracker/ml/food_text_recognizer.dart';
import 'package:image/image.dart' as img;

class _InMemoryStore implements HealthDataStore {
  final Map<String, Map<String, Map<String, Map<String, dynamic>>>> _data =
      <String, Map<String, Map<String, Map<String, dynamic>>>>{};

  Map<String, Map<String, dynamic>> _bucket(
    String moduleId,
    String collection,
  ) {
    return _data
        .putIfAbsent(
          moduleId,
          () => <String, Map<String, Map<String, dynamic>>>{},
        )
        .putIfAbsent(collection, () => <String, Map<String, dynamic>>{});
  }

  @override
  Future<List<Map<String, dynamic>>> readCollection(
    String moduleId,
    String collection,
  ) async {
    return _bucket(
      moduleId,
      collection,
    ).values.map((e) => Map<String, dynamic>.from(e)).toList();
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
  Future<void> upsertRecord(
    String moduleId,
    String collection,
    Map<String, dynamic> record,
  ) async {
    final id = record['id']?.toString() ?? '';
    _bucket(moduleId, collection)[id] = Map<String, dynamic>.from(record);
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
  ) async => null;

  @override
  Future<int> pruneOrphanedNutritionRecords({
    required List<String> validLocalIds,
    required List<String> validHcIds,
  }) async => 0;
}

class _FakeLlmRunner implements OnDeviceLlmRunner {
  @override
  Future<bool> isModelReady() async => false;

  @override
  Future<String?> generateNutritionJson(String prompt) async => null;
}

NutritionCatalog _catalog() {
  return NutritionCatalog.fromFoods(const <NutritionFood>[
    NutritionFood(
      id: 'chicken',
      name: 'Chicken Breast',
      category: 'poultry',
      kcalPer100g: 165,
      proteinPer100g: 31,
      carbsPer100g: 0,
      fatPer100g: 3.6,
      defaultServingGrams: 150,
      servingLabel: '1 fillet (150g)',
    ),
    NutritionFood(
      id: 'rice',
      name: 'White Rice',
      category: 'rice',
      kcalPer100g: 130,
      proteinPer100g: 2.7,
      carbsPer100g: 28,
      fatPer100g: 0.3,
      defaultServingGrams: 180,
      servingLabel: '1 cup (180g)',
    ),
  ]);
}

void main() {
  group('Portion calibration & depth map provider', () {
    test(
      'HeuristicPortionEstimator scales by plateDiameterCm squared',
      () async {
        final food = _catalog().findById('chicken')!;
        const region = DetectedFoodRegion(
          label: 'Chicken Breast',
          confidence: 0.9,
          vesselType: FoodVesselType.plate,
        );

        final small = await const HeuristicPortionEstimator(
          plateDiameterCm: 22,
        ).estimatePortion(region: region, matchedFood: food);
        final standard = await const HeuristicPortionEstimator(
          plateDiameterCm: 26,
        ).estimatePortion(region: region, matchedFood: food);
        final large = await const HeuristicPortionEstimator(
          plateDiameterCm: 30,
        ).estimatePortion(region: region, matchedFood: food);

        expect(small.estimatedMassG, lessThan(standard.estimatedMassG));
        expect(large.estimatedMassG, greaterThan(standard.estimatedMassG));
      },
    );

    test(
      'MethodChannelDepthMapProvider degrades gracefully off Android',
      () async {
        final provider = MethodChannelDepthMapProvider();
        expect(await provider.isSupported(), isFalse);
        expect(await provider.captureDepthMap(), isNull);
      },
    );
  });

  group('SavedMealTemplate, Trends, Hydration & Exporter', () {
    test(
      'repository persists templates, hydration, and cached barcode foods',
      () async {
        final store = _InMemoryStore();
        final repo = FoodTrackerRepository(store);
        final today = DateTime.now();

        final log = MealLog.create(
          foodName: 'Chicken Breast',
          foodId: 'chicken',
          mealType: MealType.lunch,
          servingGrams: 150,
          kcal: 247.5,
          proteinGrams: 46.5,
          carbsGrams: 0,
          fatGrams: 5.4,
          fiberGrams: 2.0,
          sugarGrams: 0.5,
          sodiumMg: 120.0,
          canonicalDbId: 'off:123456',
          confidenceScore: 0.92,
          loggedAt: today,
        );
        await repo.saveMealLog(log);

        // Copy yesterday lookup
        final yesterdayLogs = await repo.loadMealLogsForMealTypeOnDate(
          today,
          MealType.lunch,
        );
        expect(yesterdayLogs, hasLength(1));

        // Cached database food
        await store.upsertRecord(
          FoodTrackerRepository.moduleId,
          HybridNutritionDatabaseClient.cacheCollection,
          <String, dynamic>{
            'id': 'barcode:8710000123456',
            'negative': false,
            'expiresAt': DateTime.now()
                .toUtc()
                .add(const Duration(days: 7))
                .toIso8601String(),
            'food': const NutritionFood(
              id: 'off_8710000123456',
              canonicalDbId: 'off:8710000123456',
              name: 'AH Skyr Naturel',
              category: 'packaged',
              kcalPer100g: 62,
              proteinPer100g: 11,
              carbsPer100g: 3.8,
              fatPer100g: 0.2,
              defaultServingGrams: 200,
              servingLabel: '1 bowl (200g)',
            ).toJson(),
          },
        );
        final cachedFoods = await repo.loadCachedDatabaseFoods();
        expect(cachedFoods.single.name, 'AH Skyr Naturel');

        // Template CRUD
        final template = SavedMealTemplate.fromMealLogs(
          name: 'Power Lunch',
          mealType: MealType.lunch,
          logs: <MealLog>[log],
        );
        await repo.saveMealTemplate(template);
        final templates = await repo.loadMealTemplates();
        expect(templates.single.name, 'Power Lunch');
        expect(templates.single.totalKcal, closeTo(247.5, 0.1));

        // Hydration CRUD
        await repo.saveHydrationEntry(
          HydrationEntry.create(waterMl: 500, caffeineMg: 95, loggedAt: today),
        );
        final hydration = await repo.loadDailyHydrationSummary(today);
        expect(hydration.totalWaterMl, 500);
        expect(hydration.totalCaffeineMg, 95);

        // CSV & JSON export/restore round-trip
        final csv = FoodDataExporter.exportMealLogsCsv(<MealLog>[log]);
        expect(csv, contains('off:123456'));
        expect(csv, contains('0.920'));

        final backupJson = FoodDataExporter.exportFullBackupJson(
          logs: <MealLog>[log],
          customFoods: const <NutritionFood>[],
          templates: templates,
          targets: const NutritionTargets(
            fiberGoalGrams: 35,
            sodiumLimitMg: 2000,
          ),
          hydration: hydration.entries,
        );
        final bundle = FoodDataExporter.importFullBackupJson(backupJson);
        expect(bundle.mealLogs, hasLength(1));
        expect(bundle.templates, hasLength(1));
        expect(bundle.hydrationEntries, hasLength(1));
        expect(bundle.targets?.fiberGoalGrams, 35);
        expect(bundle.targets?.sodiumLimitMg, 2000);

        final restoredStore = _InMemoryStore();
        final restoredRepo = FoodTrackerRepository(restoredStore);
        await restoredRepo.restoreBackup(bundle);
        expect(await restoredRepo.loadMealLogs(), hasLength(1));
        expect(await restoredRepo.loadMealTemplates(), hasLength(1));
      },
    );

    test('NutritionTrendsSummary computes averages, streak, and adherence', () {
      final base = DateTime(2026, 5, 10, 12);
      final targets = const NutritionTargets(
        dailyKcalGoal: 2000,
        kcalZoneMin: 1900,
        kcalZoneMax: 2100,
      );
      final logs = <MealLog>[
        MealLog.create(
          foodName: 'Day 0',
          mealType: MealType.dinner,
          servingGrams: 300,
          kcal: 2000,
          proteinGrams: 150,
          carbsGrams: 200,
          fatGrams: 70,
          loggedAt: base,
        ),
        MealLog.create(
          foodName: 'Day -1',
          mealType: MealType.dinner,
          servingGrams: 300,
          kcal: 2400,
          proteinGrams: 170,
          carbsGrams: 250,
          fatGrams: 80,
          loggedAt: base.subtract(const Duration(days: 1)),
        ),
      ];

      final summary = NutritionTrendsSummary.compute(
        logs: logs,
        targets: targets,
        days: 7,
        endDate: base,
      );
      expect(summary.loggedDaysCount, 2);
      expect(summary.loggingStreakDays, 2);
      expect(summary.averageKcal, closeTo(2200, 0.1));
      expect(summary.zoneAdherencePercent, closeTo(50.0, 0.1));
    });
  });

  group('Label auto-crop, Dutch localization & catalog', () {
    test('ImagePreprocessor.cropNormalizedRegion crops JPEG cleanly', () {
      final src = img.Image(width: 200, height: 100);
      img.fill(src, color: img.ColorRgb8(255, 255, 255));
      final bytes = Uint8List.fromList(img.encodeJpg(src));

      final cropped = ImagePreprocessor.cropNormalizedRegion(
        bytes,
        left: 0.25,
        top: 0.25,
        width: 0.5,
        height: 0.5,
        padding: 0.0,
      );
      expect(cropped, isNotNull);
      final decoded = img.decodeImage(cropped!);
      expect(decoded, isNotNull);
      expect(decoded!.width, closeTo(100, 2));
      expect(decoded.height, closeTo(50, 2));

      final parsedBounds = LabelBoundsDetection.fromMap(<String, dynamic>{
        'found': true,
        'left': 0.1,
        'top': 0.2,
        'width': 0.6,
        'height': 0.5,
        'guidance': 'Detected',
      });
      expect(parsedBounds.found, isTrue);
      expect(parsedBounds.guidance, 'Detected');
    });

    test('FoodTrackerL10n provides EN and NL labels', () {
      const en = FoodTrackerL10n(isDutch: false);
      const nl = FoodTrackerL10n(isDutch: true);
      expect(en.snapFood, 'Snap Food');
      expect(nl.snapFood, 'Scan eten');
      expect(nl.hydrationTitle, 'Hydratatie & Cafeïne');
      expect(nl.copyYesterday, 'Kopieer gisteren');
    });

    test(
      'Expanded Dutch supermarket staples exist in nutrition_foods.json',
      tags: ['local-assets'],
      () async {
        final catalog = await NutritionCatalog.loadFromAsset();
        for (final id in const <String>[
          'ah_volkoren_brood',
          'ah_kaasbroodje',
          'magere_kwark',
          'pindakaas_100',
          'stroopwafel',
          'boerenkool_stamppot',
          'erwtensoep',
          'kibbeling',
          'chocomel',
          'havermout_droog',
        ]) {
          expect(catalog.findById(id), isNotNull, reason: 'Missing $id');
        }
      },
    );
  });

  group('FoodTrackerScreen widget tests for new features', () {
    testWidgets(
      'renders standalone barcode button, quick kcal, hydration card, and micronutrient summary',
      (tester) async {
        final store = _InMemoryStore();
        final repo = FoodTrackerRepository(store);
        await repo.saveMealLog(
          MealLog.create(
            foodName: 'Volkoren Brood',
            mealType: MealType.breakfast,
            servingGrams: 70,
            kcal: 173,
            proteinGrams: 7.1,
            carbsGrams: 28.7,
            fatGrams: 2.5,
            fiberGrams: 5.0,
            sugarGrams: 2.2,
            sodiumMg: 308.0,
            canonicalDbId: 'off:87100001',
            confidenceScore: 0.96,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: FoodTrackerScreen(
              store: store,
              catalog: _catalog(),
              healthConnectGateway: _FakeHealthConnectGateway(),
              barcodeScanner: (_) async => null,
              estimator: HybridNutritionEstimator(
                catalog: _catalog(),
                llmRunner: _FakeLlmRunner(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Scan Barcode'), findsOneWidget);
        expect(find.byTooltip('Quick kcal'), findsOneWidget);
        expect(find.byTooltip('Trends'), findsOneWidget);
        expect(find.byTooltip('Templates'), findsOneWidget);
        expect(find.textContaining('Fiber 5/28g'), findsOneWidget);

        // Scroll down to Hydration card and tap +250 ml chip.
        await tester.scrollUntilVisible(
          find.text('+250 ml'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('+250 ml'));
        await tester.pumpAndSettle();
        expect(find.textContaining('250 / 2000 ml'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('OFF'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('OFF'), findsOneWidget);
        expect(find.text('96%'), findsOneWidget);
      },
    );

    testWidgets('FoodSettingsScreen persists FoodRecognitionSettings changes', (
      tester,
    ) async {
      final store = _InMemoryStore();
      final repo = FoodTrackerRepository(store);
      final manager = OnDeviceLlmModelManager();
      addTearDown(manager.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: FoodSettingsScreen(
            repository: repo,
            initialTargets: const NutritionTargets(),
            llmModelManager: manager,
            healthConnectGateway: _FakeHealthConnectGateway(),
            isAndroid: false,
            hcStatus: NutritionHealthConnectStatus.unavailable,
            hcSyncEnabled: false,
            hcHasPermission: false,
            hcPermissionDeclined: false,
            onToggleHealthConnect: (_) async => false,
            initialRecognitionSettings: const FoodRecognitionSettings(
              cloudLookupEnabled: true,
              plateDiameterCm: 26.0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Online barcode & USDA lookup'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Online barcode & USDA lookup'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('30 cm'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('30 cm'));
      await tester.pumpAndSettle();

      final saved = await repo.loadFoodRecognitionSettings();
      expect(saved.cloudLookupEnabled, isFalse);
      expect(saved.plateDiameterCm, 30.0);
    });
  });
}
