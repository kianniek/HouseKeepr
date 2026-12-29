import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:health_keepr/src/food_tracker/ai/food_ocr_parser.dart';
import 'package:health_keepr/src/food_tracker/ml/food_text_recognizer.dart';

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

class _FakeHttpClient implements FoodHttpClient {
  _FakeHttpClient(this.handler);

  final FoodHttpResponse Function(Uri uri) handler;
  int callCount = 0;

  @override
  Future<FoodHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    Duration timeout = const Duration(seconds: 3),
  }) async {
    callCount++;
    return handler(uri);
  }
}

class _FakeVisionProvider implements VisionProvider {
  _FakeVisionProvider(this.regions, {this.shouldThrow = false});

  final List<DetectedFoodRegion> regions;
  final bool shouldThrow;
  int calls = 0;

  @override
  Future<List<DetectedFoodRegion>> detectFoods(
    Uint8List imageBytes, {
    int maxItems = 5,
  }) async {
    calls++;
    if (shouldThrow) {
      throw Exception('vision backend unavailable');
    }
    return regions.take(maxItems).toList();
  }
}

class _FakeFoodClassifier implements FoodClassifier {
  _FakeFoodClassifier(this.predictions);

  final List<FoodPrediction> predictions;
  int calls = 0;

  @override
  Future<void> warmUp() async {}

  @override
  Future<List<FoodPrediction>> classifyImageBytes(
    Uint8List imageBytes, {
    int topK = 5,
  }) async {
    calls++;
    return predictions.take(topK).toList();
  }

  @override
  Future<void> dispose() async {}
}

class _FakeTextRecognizer implements FoodTextRecognizer {
  _FakeTextRecognizer(this.text);

  final String? text;

  @override
  Future<String?> extractText(Uint8List imageBytes) async => text;

  @override
  Future<LabelBoundsDetection?> detectLabelBounds(Uint8List imageBytes) async =>
      null;
}

class _FakeLlmRunner implements OnDeviceLlmRunner {
  @override
  Future<bool> isModelReady() async => false;

  @override
  Future<String?> generateNutritionJson(String prompt) async => null;
}

class _FakeBarcodeDetector implements ImageBarcodeDetector {
  _FakeBarcodeDetector(this.barcode);

  final String? barcode;

  @override
  Future<String?> detectBarcode(Uint8List imageBytes) async => barcode;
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

NutritionCatalog _testCatalog() {
  return NutritionCatalog.fromFoods(const <NutritionFood>[
    NutritionFood(
      id: 'chicken_breast',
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
      id: 'white_rice',
      name: 'White Rice',
      category: 'rice',
      kcalPer100g: 130,
      proteinPer100g: 2.7,
      carbsPer100g: 28,
      fatPer100g: 0.3,
      defaultServingGrams: 180,
      servingLabel: '1 cup (180g)',
    ),
    NutritionFood(
      id: 'chicken_curry',
      name: 'Chicken Curry',
      category: 'curry',
      kcalPer100g: 180,
      proteinPer100g: 14,
      carbsPer100g: 8,
      fatPer100g: 10,
      defaultServingGrams: 300,
      servingLabel: '1 bowl (300g)',
    ),
    NutritionFood(
      id: 'garden_salad',
      name: 'Garden Salad',
      category: 'salad',
      kcalPer100g: 35,
      proteinPer100g: 1.5,
      carbsPer100g: 6,
      fatPer100g: 0.5,
      fiberPer100g: 2.2,
      defaultServingGrams: 150,
      servingLabel: '1 bowl (150g)',
    ),
    NutritionFood(
      id: 'tomato_soup',
      name: 'Tomato Soup',
      category: 'soup',
      kcalPer100g: 60,
      proteinPer100g: 1.5,
      carbsPer100g: 9,
      fatPer100g: 2,
      defaultServingGrams: 300,
      servingLabel: '1 bowl (300g)',
    ),
    NutritionFood(
      id: 'veggie_stir_fry',
      name: 'Veggie Stir Fry',
      category: 'mixed',
      kcalPer100g: 110,
      proteinPer100g: 4,
      carbsPer100g: 14,
      fatPer100g: 4.5,
      defaultServingGrams: 250,
      servingLabel: '1 plate (250g)',
    ),
  ]);
}

void main() {
  group('FoodRecognitionResult & legacy MealLog compatibility', () {
    test('legacy MealLog.fromJson without new fields deserializes cleanly', () {
      final legacy = <String, dynamic>{
        'id': 'legacy-1',
        'foodName': 'Oatmeal',
        'mealType': 'breakfast',
        'servingGrams': 200,
        'kcal': 150,
        'proteinGrams': 5,
        'carbsGrams': 27,
        'fatGrams': 3,
        'loggedAt': '2026-01-10T08:00:00.000Z',
        'updatedAt': '2026-01-10T08:00:00.000Z',
        'isSynced': false,
      };
      final log = MealLog.fromJson(legacy);
      expect(log.foodName, 'Oatmeal');
      expect(log.fiberGrams, isNull);
      expect(log.sugarGrams, isNull);
      expect(log.sodiumMg, isNull);
      expect(log.canonicalDbId, isNull);
      expect(log.confidenceScore, isNull);
      expect(log.hiddenIngredientFlags, isEmpty);

      final roundTrip = log.toJson();
      expect(roundTrip.containsKey('fiberGrams'), isFalse);
      expect(roundTrip.containsKey('hiddenIngredientFlags'), isFalse);
    });

    test('FoodRecognitionResult round-trips strict JSON contract', () {
      const result = FoodRecognitionResult(
        inputType: FoodScanInputType.platedMeal,
        items: <RecognizedFoodItem>[
          RecognizedFoodItem(
            name: 'Chicken Curry',
            canonicalDbId: 'catalog:chicken_curry',
            estimatedMassG: 320,
            portionUnit: '1 deep bowl (320g)',
            confidenceScore: 0.61,
            macros: NutritionMacrosProfile(
              calories: 576,
              proteinG: 44.8,
              carbsG: 25.6,
              fatG: 32,
              fiberG: 3.2,
              sugarG: 4.1,
              sodiumMg: 680,
            ),
            hiddenIngredientFlags: <String>['cooking_oil', 'creamy_sauce'],
            suggestedAdjustments: <SuggestedAdjustment>[
              SuggestedAdjustment(
                id: 'add_cooking_oil_1tbsp',
                label: '+1 tbsp cooking oil',
                deltaGrams: 14,
                deltaMacros: NutritionMacrosProfile(
                  calories: 120,
                  proteinG: 0,
                  carbsG: 0,
                  fatG: 14,
                ),
                flag: 'cooking_oil',
              ),
            ],
          ),
        ],
        needsUserConfirmation: true,
        confirmationReasons: <String>['low_confidence', 'high_variance_dish'],
      );

      final json = result.toJson();
      expect(json['input_type'], 'plated_meal');
      expect(json['needs_user_confirmation'], isTrue);
      final parsed = FoodRecognitionResult.fromJson(json);
      expect(parsed.inputType, FoodScanInputType.platedMeal);
      expect(parsed.items, hasLength(1));
      expect(parsed.items.first.canonicalDbId, 'catalog:chicken_curry');
      expect(parsed.items.first.macros.sodiumMg, 680);
      expect(
        parsed.items.first.hiddenIngredientFlags,
        containsAll(<String>['cooking_oil', 'creamy_sauce']),
      );
      expect(parsed.items.first.suggestedAdjustments, hasLength(1));
    });
  });

  group('EN/NL Label OCR extensions', () {
    test(
      'extracts fiber, sugar, and converts Dutch zout (g) to sodium (mg)',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _testCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const nlLabel = '''
Volkoren Brood
Voedingswaarden per 100 g
Energie 1050 kJ / 250 kcal
Vetten 3,5 g
waarvan verzadigd 0,8 g
Koolhydraten 42 g
waarvan suikers 3,2 g
Vezels 7,1 g
Eiwitten 10,2 g
Zout 1,1 g
''';
        final parsed = await FoodOcrParser.parse(nlLabel, estimator: estimator);
        expect(parsed, isNotNull);
        expect(parsed!.isPer100g, isTrue);
        expect(parsed.isComplete, isTrue);
        expect(parsed.fiberGrams, closeTo(7.1, 0.01));
        expect(parsed.sugarGrams, closeTo(3.2, 0.01));
        // 1.1 g salt * 400 = 440 mg sodium
        expect(parsed.sodiumMg, closeTo(440.0, 0.5));
        expect(parsed.fieldConfidences['sodium'], isNotNull);
        expect(parsed.overallConfidence, greaterThan(0.85));
      },
    );

    test('flags incomplete OCR labels for user confirmation', () async {
      final estimator = HybridNutritionEstimator(
        catalog: _testCatalog(),
        llmRunner: _FakeLlmRunner(),
      );
      const blurryLabel = '''
Nutrition Facts
Calories 220
Protein 12g
''';
      final parsed = await FoodOcrParser.parse(
        blurryLabel,
        estimator: estimator,
      );
      expect(parsed, isNotNull);
      expect(parsed!.isComplete, isFalse);
      expect(parsed.missingFields, containsAll(<String>['carbs', 'fat']));

      final router = FoodInputRouter(
        visionProvider: _FakeVisionProvider(const <DetectedFoodRegion>[]),
        portionEstimator: const HeuristicPortionEstimator(),
        labelOcrProvider: DefaultLabelOCRProvider(
          textRecognizer: _FakeTextRecognizer(blurryLabel),
        ),
        databaseClient: HybridNutritionDatabaseClient(catalog: _testCatalog()),
        nutritionEstimator: estimator,
      );
      final result = await router.routeImage(
        Uint8List.fromList(<int>[1, 2, 3]),
      );
      expect(result.inputType, FoodScanInputType.nutritionLabel);
      expect(result.needsUserConfirmation, isTrue);
      expect(result.confirmationReasons, contains('incomplete_ocr'));
    });
  });

  group('Multi-item plates, vessels, hidden ingredients & routing', () {
    test('routes multi-item plate and scales macros independently', () async {
      final catalog = _testCatalog();
      final router = FoodInputRouter(
        visionProvider: _FakeVisionProvider(const <DetectedFoodRegion>[
          DetectedFoodRegion(
            label: 'Chicken Breast',
            confidence: 0.92,
            vesselType: FoodVesselType.plate,
            estimatedGramsHint: 180,
          ),
          DetectedFoodRegion(
            label: 'White Rice',
            confidence: 0.89,
            vesselType: FoodVesselType.plate,
            estimatedGramsHint: 200,
          ),
        ]),
        portionEstimator: const HeuristicPortionEstimator(),
        labelOcrProvider: DefaultLabelOCRProvider(
          textRecognizer: _FakeTextRecognizer(null),
        ),
        databaseClient: HybridNutritionDatabaseClient(catalog: catalog),
        nutritionEstimator: HybridNutritionEstimator(
          catalog: catalog,
          llmRunner: _FakeLlmRunner(),
        ),
      );

      final result = await router.routeImage(
        Uint8List.fromList(<int>[1, 2, 3]),
      );
      expect(result.inputType, FoodScanInputType.platedMeal);
      expect(result.items, hasLength(2));
      expect(result.items[0].name, 'Chicken Breast');
      expect(result.items[0].macros.calories, closeTo(297, 0.5));
      expect(result.items[1].name, 'White Rice');
      expect(result.items[1].macros.calories, closeTo(260, 0.5));
      expect(result.totalMacros.calories, closeTo(557, 0.5));
    });

    test(
      'shallow vs deep bowl estimation and depth map confidence boost',
      () async {
        final food = _testCatalog().findById('tomato_soup')!;
        const estimator = HeuristicPortionEstimator();

        final shallow = await estimator.estimatePortion(
          region: const DetectedFoodRegion(
            label: 'Tomato Soup',
            confidence: 0.85,
            vesselType: FoodVesselType.shallowBowl,
          ),
          matchedFood: food,
        );
        final deep = await estimator.estimatePortion(
          region: const DetectedFoodRegion(
            label: 'Tomato Soup',
            confidence: 0.85,
            vesselType: FoodVesselType.deepBowl,
          ),
          matchedFood: food,
        );
        final deepWithDepth = await estimator.estimatePortion(
          region: const DetectedFoodRegion(
            label: 'Tomato Soup',
            confidence: 0.85,
            vesselType: FoodVesselType.deepBowl,
          ),
          matchedFood: food,
          depthMap: const DepthMapData(
            width: 2,
            height: 2,
            depthMeters: <double>[0.35, 0.36, 0.34, 0.35],
          ),
        );

        expect(deep.estimatedMassG, greaterThan(shallow.estimatedMassG));
        expect(deep.flags, contains('deep_bowl_depth'));
        expect(deep.confidenceScore, lessThan(shallow.confidenceScore));
        expect(
          deepWithDepth.confidenceScore,
          greaterThan(deep.confidenceScore),
        );
      },
    );

    test(
      'high-variance dishes flag hidden ingredients and require confirmation',
      () async {
        final catalog = _testCatalog();
        for (final dish in <String>[
          'Chicken Curry',
          'Garden Salad',
          'Tomato Soup',
          'Veggie Stir Fry',
        ]) {
          final router = FoodInputRouter(
            visionProvider: _FakeVisionProvider(<DetectedFoodRegion>[
              DetectedFoodRegion(label: dish, confidence: 0.9),
            ]),
            portionEstimator: const HeuristicPortionEstimator(),
            labelOcrProvider: DefaultLabelOCRProvider(
              textRecognizer: _FakeTextRecognizer(null),
            ),
            databaseClient: HybridNutritionDatabaseClient(catalog: catalog),
            nutritionEstimator: HybridNutritionEstimator(
              catalog: catalog,
              llmRunner: _FakeLlmRunner(),
            ),
          );
          final res = await router.routeImage(Uint8List.fromList(<int>[1]));
          expect(res.needsUserConfirmation, isTrue, reason: dish);
          expect(
            res.confirmationReasons,
            contains('high_variance_dish'),
            reason: dish,
          );
        }

        final curry = HiddenIngredientDetector.analyze(
          name: 'Chicken Curry',
          category: 'curry',
        );
        expect(
          curry.flags,
          containsAll(<String>['cooking_oil', 'creamy_sauce']),
        );
        final salad = HiddenIngredientDetector.analyze(
          name: 'Garden Salad',
          category: 'salad',
        );
        expect(salad.flags, contains('dressing'));
      },
    );
  });

  group('Barcode, Open Food Facts, USDA FDC, caching & settings', () {
    test(
      'barcode hit caches in HealthDataStore and avoids repeat network calls',
      () async {
        final store = _InMemoryStore();
        var now = DateTime.utc(2026, 6, 1, 12);
        final http = _FakeHttpClient((uri) {
          expect(uri.host, 'world.openfoodfacts.org');
          return FoodHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, dynamic>{
              'status': 1,
              'product': <String, dynamic>{
                'code': '8710400001234',
                'product_name': 'Volkoren Havermout',
                'brands': 'AH',
                'serving_quantity': 40,
                'nutriments': <String, dynamic>{
                  'energy-kcal_100g': 370,
                  'proteins_100g': 13,
                  'carbohydrates_100g': 59,
                  'fat_100g': 7,
                  'fiber_100g': 10,
                  'sugars_100g': 1.2,
                  'salt_100g': 0.05,
                },
              },
            }),
          );
        });

        final client = HybridNutritionDatabaseClient(
          catalog: _testCatalog(),
          cacheStore: store,
          httpClient: http,
          clock: () => now,
        );

        final first = await client.lookupByBarcode('8710400001234');
        expect(first, isNotNull);
        expect(first!.canonicalDbId, 'off:8710400001234');
        expect(first.name, 'AH Volkoren Havermout');
        expect(first.fiberPer100g, 10);
        expect(first.sodiumMgPer100g, closeTo(20.0, 0.1));
        expect(http.callCount, 1);

        // Second call hits cache.
        final second = await client.lookupByBarcode('8710400001234');
        expect(second?.name, 'AH Volkoren Havermout');
        expect(http.callCount, 1);

        // Advance past TTL -> refetches.
        now = now.add(const Duration(days: 31));
        await client.lookupByBarcode('8710400001234');
        expect(http.callCount, 2);
      },
    );

    test(
      'barcode 404 negative caches and cloudLookupEnabled=false skips network',
      () async {
        final store = _InMemoryStore();
        final http = _FakeHttpClient(
          (_) => const FoodHttpResponse(statusCode: 404, body: '{}'),
        );
        final client = HybridNutritionDatabaseClient(
          catalog: _testCatalog(),
          cacheStore: store,
          httpClient: http,
        );

        expect(await client.lookupByBarcode('0000000000000'), isNull);
        expect(http.callCount, 1);
        // Negative cache prevents second HTTP call.
        expect(await client.lookupByBarcode('0000000000000'), isNull);
        expect(http.callCount, 1);

        // Verify setting disables network completely.
        final repo = FoodTrackerRepository(store);
        const offlineSettings = FoodRecognitionSettings(
          cloudLookupEnabled: false,
          confirmationConfidenceThreshold: 0.85,
        );
        await repo.saveFoodRecognitionSettings(offlineSettings);
        final loaded = await repo.loadFoodRecognitionSettings();
        expect(loaded, offlineSettings);

        final router = FoodInputRouter(
          visionProvider: _FakeVisionProvider(const <DetectedFoodRegion>[]),
          portionEstimator: const HeuristicPortionEstimator(),
          labelOcrProvider: DefaultLabelOCRProvider(
            textRecognizer: _FakeTextRecognizer(null),
          ),
          databaseClient: client,
          nutritionEstimator: HybridNutritionEstimator(
            catalog: _testCatalog(),
            llmRunner: _FakeLlmRunner(),
          ),
          barcodeDetector: _FakeBarcodeDetector('9999999999999'),
          settings: loaded,
        );
        await router.routeImage(Uint8List.fromList(<int>[1]));
        expect(http.callCount, 1);
      },
    );

    test(
      'USDA FDC proxy grounding falls back cleanly to NutritionCatalog on error',
      () async {
        final store = _InMemoryStore();
        final successHttp = _FakeHttpClient((uri) {
          expect(uri.host, 'us-central1-test.cloudfunctions.net');
          return FoodHttpResponse(
            statusCode: 200,
            body: jsonEncode(<String, dynamic>{
              'foods': <Map<String, dynamic>>[
                <String, dynamic>{
                  'fdcId': 123456,
                  'description': 'Grilled Salmon Fillet',
                  'foodCategory': 'Seafood',
                  'servingSize': 140,
                  'foodNutrients': <Map<String, dynamic>>[
                    {'nutrientNumber': '208', 'unitName': 'KCAL', 'value': 206},
                    {'nutrientNumber': '203', 'unitName': 'G', 'value': 22.1},
                    {'nutrientNumber': '205', 'unitName': 'G', 'value': 0},
                    {'nutrientNumber': '204', 'unitName': 'G', 'value': 12.4},
                    {'nutrientNumber': '307', 'unitName': 'MG', 'value': 59},
                  ],
                },
              ],
            }),
          );
        });
        final onlineClient = HybridNutritionDatabaseClient(
          catalog: _testCatalog(),
          cacheStore: store,
          httpClient: successHttp,
          usdaFdcProxyBaseUrl:
              'https://us-central1-test.cloudfunctions.net/searchUsdaFood',
        );
        final salmon = await onlineClient.lookupByQuery(
          'grilled salmon fillet',
        );
        expect(salmon.canonicalDbId, 'usda_fdc:123456');
        expect(salmon.kcalPer100g, 206);
        expect(salmon.sodiumMgPer100g, 59);

        final failingHttp = _FakeHttpClient(
          (_) => const FoodHttpResponse(statusCode: 500, body: 'err'),
        );
        final offlineFallbackClient = HybridNutritionDatabaseClient(
          catalog: _testCatalog(),
          httpClient: failingHttp,
          usdaFdcProxyBaseUrl:
              'https://us-central1-test.cloudfunctions.net/searchUsdaFood',
        );
        final fallback = await offlineFallbackClient.lookupByQuery(
          'unknown dish',
        );
        expect(fallback.canonicalDbId, startsWith('catalog:'));
      },
    );
  });

  group('FoodConfirmationSheet quick-adjustments widget test', () {
    testWidgets('applies quick-tap cooking oil adjustment to saved MealLog', (
      tester,
    ) async {
      final catalog = _testCatalog();
      final curry = catalog.findById('chicken_curry')!;
      MealLog? saved;

      final recognition = FoodRecognitionResult(
        inputType: FoodScanInputType.platedMeal,
        needsUserConfirmation: true,
        confirmationReasons: const <String>['high_variance_dish'],
        items: <RecognizedFoodItem>[
          RecognizedFoodItem(
            name: curry.name,
            canonicalDbId: 'catalog:chicken_curry',
            estimatedMassG: 300,
            portionUnit: '1 bowl (300g)',
            confidenceScore: 0.62,
            macros: NutritionMacrosProfile.fromNutritionMacros(
              curry.macrosForGrams(300),
            ),
            hiddenIngredientFlags: const <String>['cooking_oil'],
            suggestedAdjustments: const <SuggestedAdjustment>[
              SuggestedAdjustment(
                id: 'add_cooking_oil_1tbsp',
                label: '+1 tbsp cooking oil',
                deltaGrams: 14,
                deltaMacros: NutritionMacrosProfile(
                  calories: 120,
                  proteinG: 0,
                  carbsG: 0,
                  fatG: 14,
                ),
                flag: 'cooking_oil',
              ),
            ],
            matchedFood: curry,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  saved = await showModalBottomSheet<MealLog>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => FoodConfirmationSheet(
                      mappedPredictions: <MappedFoodPrediction>[
                        MappedFoodPrediction(
                          prediction: const FoodPrediction(
                            label: 'Chicken Curry',
                            confidence: 0.82,
                          ),
                          match: NutritionMatch(
                            food: curry,
                            kind: NutritionMatchKind.exact,
                          ),
                        ),
                      ],
                      catalog: catalog,
                      initialMealType: MealType.dinner,
                      recognitionResult: recognition,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Please verify portion & macros'),
        findsOneWidget,
      );
      final chip = find.text('+1 tbsp cooking oil (+120 kcal)');
      expect(chip, findsOneWidget);
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Log Meal'));
      await tester.tap(find.text('Log Meal'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      // 300g curry = 540 kcal + 120 kcal oil = 660 kcal
      expect(saved!.kcal, closeTo(660, 0.5));
      expect(saved!.servingGrams, closeTo(314, 0.5));
      expect(saved!.canonicalDbId, 'catalog:chicken_curry');
      expect(saved!.confidenceScore, closeTo(0.62, 0.01));
      expect(saved!.hiddenIngredientFlags, contains('cooking_oil'));
    });

    testWidgets(
      'FoodTrackerScreen Scan Barcode flow routes through routeBarcode and saves MealLog',
      (tester) async {
        final store = _InMemoryStore();
        final catalog = _testCatalog();
        final http = _FakeHttpClient((uri) {
          if (uri.path.contains('8710400001234')) {
            return FoodHttpResponse(
              statusCode: 200,
              body: jsonEncode(<String, dynamic>{
                'status': 1,
                'product': <String, dynamic>{
                  'code': '8710400001234',
                  'product_name': 'Volkoren Havermout',
                  'brands': 'AH',
                  'serving_quantity': 40,
                  'nutriments': <String, dynamic>{
                    'energy-kcal_100g': 370,
                    'proteins_100g': 13,
                    'carbohydrates_100g': 59,
                    'fat_100g': 7,
                    'fiber_100g': 10,
                  },
                },
              }),
            );
          }
          return const FoodHttpResponse(statusCode: 404, body: '{}');
        });
        final dbClient = HybridNutritionDatabaseClient(
          catalog: catalog,
          cacheStore: store,
          httpClient: http,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: FoodTrackerScreen(
              store: store,
              catalog: catalog,
              databaseClient: dbClient,
              healthConnectGateway: _FakeHealthConnectGateway(),
              barcodeScanner: (_) async => '8710400001234',
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Snap Food'));
        await tester.pumpAndSettle();
        expect(find.text('Scan Barcode'), findsOneWidget);

        await tester.tap(find.text('Scan Barcode'));
        await tester.pumpAndSettle();

        expect(find.text('AH Volkoren Havermout'), findsWidgets);
        await tester.ensureVisible(find.text('Log Meal'));
        await tester.tap(find.text('Log Meal'));
        await tester.pumpAndSettle();

        final logs = await FoodTrackerRepository(store).loadMealLogs();
        expect(logs, hasLength(1));
        expect(logs.first.foodName, 'AH Volkoren Havermout');
        expect(logs.first.canonicalDbId, 'off:8710400001234');
        expect(logs.first.kcal, closeTo(148, 0.5));
      },
    );

    testWidgets('FoodTrackerScreen Scan Barcode miss shows fallback SnackBar', (
      tester,
    ) async {
      final store = _InMemoryStore();
      final catalog = _testCatalog();
      final http = _FakeHttpClient(
        (_) => const FoodHttpResponse(statusCode: 404, body: '{}'),
      );
      final dbClient = HybridNutritionDatabaseClient(
        catalog: catalog,
        cacheStore: store,
        httpClient: http,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: FoodTrackerScreen(
            store: store,
            catalog: catalog,
            databaseClient: dbClient,
            healthConnectGateway: _FakeHealthConnectGateway(),
            barcodeScanner: (_) async => '0000000000099',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Snap Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scan Barcode'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Product not found for barcode 0000000000099'),
        findsOneWidget,
      );
      expect(await FoodTrackerRepository(store).loadMealLogs(), isEmpty);
    });
  });

  group('VisionProvider, routing fallbacks & hidden ingredient adjustments', () {
    test(
      'CompositeVisionProvider prefers remote, skips when disabled, and falls back on error/empty',
      () async {
        final bytes = Uint8List.fromList(<int>[1, 2, 3]);
        final remoteOk = _FakeVisionProvider(const <DetectedFoodRegion>[
          DetectedFoodRegion(
            label: 'Chicken Breast',
            confidence: 0.91,
            source: 'vlm',
          ),
        ]);
        final fallback = _FakeVisionProvider(const <DetectedFoodRegion>[
          DetectedFoodRegion(
            label: 'White Rice',
            confidence: 0.75,
            source: 'litert',
          ),
        ]);

        final preferRemote = CompositeVisionProvider(
          remoteProvider: remoteOk,
          fallbackProvider: fallback,
          preferRemote: true,
        );
        final hit = await preferRemote.detectFoods(bytes);
        expect(hit.single.source, 'vlm');
        expect(remoteOk.calls, 1);
        expect(fallback.calls, 0);

        final disabledRemote = CompositeVisionProvider(
          remoteProvider: remoteOk,
          fallbackProvider: fallback,
          preferRemote: false,
        );
        final skipped = await disabledRemote.detectFoods(bytes);
        expect(skipped.single.source, 'litert');
        expect(remoteOk.calls, 1);
        expect(fallback.calls, 1);

        final failingRemote = _FakeVisionProvider(
          const <DetectedFoodRegion>[],
          shouldThrow: true,
        );
        final errorFallback = CompositeVisionProvider(
          remoteProvider: failingRemote,
          fallbackProvider: fallback,
          preferRemote: true,
        );
        final afterError = await errorFallback.detectFoods(bytes);
        expect(afterError.single.source, 'litert');

        final emptyRemote = _FakeVisionProvider(const <DetectedFoodRegion>[]);
        final emptyFallback = CompositeVisionProvider(
          remoteProvider: emptyRemote,
          fallbackProvider: fallback,
          preferRemote: true,
        );
        final afterEmpty = await emptyFallback.detectFoods(bytes);
        expect(afterEmpty.single.source, 'litert');
      },
    );

    test(
      'LiteRtVisionProvider infers vessel types from predicted labels',
      () async {
        final bytes = Uint8List.fromList(<int>[1, 2, 3]);
        final cases = <(String, FoodVesselType)>[
          ('Tomato Soup', FoodVesselType.deepBowl),
          ('Chicken Curry', FoodVesselType.deepBowl),
          ('Garden Salad', FoodVesselType.shallowBowl),
          ('Latte Coffee', FoodVesselType.cup),
          ('Grilled Chicken Breast', FoodVesselType.plate),
        ];

        for (final (label, expectedVessel) in cases) {
          final classifier = _FakeFoodClassifier(<FoodPrediction>[
            FoodPrediction(label: label, rawIndex: 4, confidence: 0.88),
          ]);
          final provider = LiteRtVisionProvider(classifier);
          final regions = await provider.detectFoods(bytes);
          expect(classifier.calls, 1);
          expect(regions, hasLength(1));
          expect(regions.first.vesselType, expectedVessel, reason: label);
          expect(regions.first.source, 'litert');
        }
      },
    );

    test(
      'FoodInputRouter.routeText handles compound meals, empty input, and high-variance dishes',
      () async {
        final catalog = _testCatalog();
        final router = FoodInputRouter(
          visionProvider: _FakeVisionProvider(const <DetectedFoodRegion>[]),
          portionEstimator: const HeuristicPortionEstimator(),
          labelOcrProvider: DefaultLabelOCRProvider(
            textRecognizer: _FakeTextRecognizer(null),
          ),
          databaseClient: HybridNutritionDatabaseClient(catalog: catalog),
          nutritionEstimator: HybridNutritionEstimator(
            catalog: catalog,
            llmRunner: _FakeLlmRunner(),
          ),
        );

        final empty = await router.routeText('   ');
        expect(empty.inputType, FoodScanInputType.text);
        expect(empty.items, isEmpty);
        expect(empty.needsUserConfirmation, isTrue);
        expect(empty.confirmationReasons, contains('empty_text'));

        final compound = await router.routeText(
          '200g chicken breast and 150g white rice',
        );
        expect(compound.inputType, FoodScanInputType.text);
        expect(compound.items, hasLength(1));
        expect(compound.items.first.estimatedMassG, closeTo(350, 0.5));
        // 200g chicken (330 kcal) + 150g rice (195 kcal) = 525 kcal
        expect(compound.items.first.macros.calories, closeTo(525, 1.0));

        final curry = await router.routeText('chicken curry');
        expect(curry.needsUserConfirmation, isTrue);
        expect(curry.confirmationReasons, contains('high_variance_dish'));
        expect(curry.allHiddenIngredientFlags, contains('creamy_sauce'));
      },
    );

    test(
      'FoodInputRouter.routeImage handles barcode miss fallthrough, empty detections, low confidence, and recipes',
      () async {
        final catalog = _testCatalog();
        final estimator = HybridNutritionEstimator(
          catalog: catalog,
          llmRunner: _FakeLlmRunner(),
        );
        final notFoundClient = HybridNutritionDatabaseClient(
          catalog: catalog,
          httpClient: _FakeHttpClient(
            (_) => const FoodHttpResponse(statusCode: 404, body: '{}'),
          ),
        );

        // 1. Barcode miss falls through to vision pipeline.
        final fallthroughRouter = FoodInputRouter(
          visionProvider: _FakeVisionProvider(const <DetectedFoodRegion>[
            DetectedFoodRegion(label: 'Chicken Breast', confidence: 0.9),
          ]),
          portionEstimator: const HeuristicPortionEstimator(),
          labelOcrProvider: DefaultLabelOCRProvider(
            textRecognizer: _FakeTextRecognizer(null),
          ),
          databaseClient: notFoundClient,
          nutritionEstimator: estimator,
          barcodeDetector: _FakeBarcodeDetector('1234567890123'),
        );
        final fallthrough = await fallthroughRouter.routeImage(
          Uint8List.fromList(<int>[1]),
        );
        expect(fallthrough.inputType, FoodScanInputType.platedMeal);
        expect(fallthrough.items.first.name, 'Chicken Breast');

        // 2. Empty detections -> no_food_detected.
        final emptyRouter = FoodInputRouter(
          visionProvider: _FakeVisionProvider(const <DetectedFoodRegion>[]),
          portionEstimator: const HeuristicPortionEstimator(),
          labelOcrProvider: DefaultLabelOCRProvider(
            textRecognizer: _FakeTextRecognizer(null),
          ),
          databaseClient: notFoundClient,
          nutritionEstimator: estimator,
        );
        final emptyRes = await emptyRouter.routeImage(
          Uint8List.fromList(<int>[1]),
        );
        expect(emptyRes.items, isEmpty);
        expect(emptyRes.needsUserConfirmation, isTrue);
        expect(emptyRes.confirmationReasons, contains('no_food_detected'));

        // 3. Low confidence triggers confirmation based on settings threshold.
        final lowConfRouter = FoodInputRouter(
          visionProvider: _FakeVisionProvider(const <DetectedFoodRegion>[
            DetectedFoodRegion(label: 'Chicken Breast', confidence: 0.45),
          ]),
          portionEstimator: const HeuristicPortionEstimator(),
          labelOcrProvider: DefaultLabelOCRProvider(
            textRecognizer: _FakeTextRecognizer(null),
          ),
          databaseClient: notFoundClient,
          nutritionEstimator: estimator,
          settings: const FoodRecognitionSettings(
            confirmationConfidenceThreshold: 0.85,
          ),
        );
        final lowConf = await lowConfRouter.routeImage(
          Uint8List.fromList(<int>[1]),
        );
        expect(lowConf.needsUserConfirmation, isTrue);
        expect(lowConf.confirmationReasons, contains('low_confidence'));

        // 4. Recipe OCR routed cleanly through FoodInputRouter.
        const recipeText = '''
Chicken Rice Bowl
Serves 2
Ingredients:
- 200g chicken breast
- 180g white rice
''';
        final recipeRouter = FoodInputRouter(
          visionProvider: _FakeVisionProvider(const <DetectedFoodRegion>[]),
          portionEstimator: const HeuristicPortionEstimator(),
          labelOcrProvider: DefaultLabelOCRProvider(
            textRecognizer: _FakeTextRecognizer(recipeText),
          ),
          databaseClient: notFoundClient,
          nutritionEstimator: estimator,
        );
        final recipeRes = await recipeRouter.routeImage(
          Uint8List.fromList(<int>[1]),
        );
        expect(recipeRes.inputType, FoodScanInputType.recipe);
        expect(recipeRes.servingsCount, 2);
        expect(recipeRes.items.first.name, 'Chicken Rice Bowl');
      },
    );

    test(
      'HiddenIngredientDetector emits butter, added_sugar, and deep_bowl_depth adjustments',
      () {
        final toast = HiddenIngredientDetector.analyze(
          name: 'Whole Wheat Toast',
          category: 'bread',
        );
        expect(toast.flags, contains('butter'));
        expect(
          toast.adjustments.any(
            (a) => a.id == 'add_butter_1tbsp' && a.deltaMacros.calories == 102,
          ),
          isTrue,
        );

        final coffee = HiddenIngredientDetector.analyze(
          name: 'Latte Coffee',
          category: 'beverage',
        );
        expect(coffee.flags, contains('added_sugar'));
        expect(
          coffee.adjustments.any(
            (a) => a.id == 'add_sugar_1tbsp' && a.deltaMacros.carbsG == 12,
          ),
          isTrue,
        );

        final deepSoup = HiddenIngredientDetector.analyze(
          name: 'Tomato Soup',
          category: 'soup',
          existingFlags: const <String>['deep_bowl_depth'],
        );
        expect(deepSoup.flags, contains('deep_bowl_depth'));
        expect(
          deepSoup.adjustments.any(
            (a) => a.id == 'deep_bowl_plus_100g' && a.deltaGrams == 100,
          ),
          isTrue,
        );
      },
    );
  });

  group('Real image fixture preprocessing & vision pipeline tests', () {
    File resolveFixture(String filename) {
      final fromRoot = File('packages/health_keepr/test/fixtures/$filename');
      if (fromRoot.existsSync()) return fromRoot;
      return File('test/fixtures/$filename');
    }

    test(
      'preprocesses real plated meal, curry bowl, and salad fixtures for LiteRT and routes end-to-end',
      () async {
        final catalog = _testCatalog();
        final estimator = HybridNutritionEstimator(
          catalog: catalog,
          llmRunner: _FakeLlmRunner(),
        );
        final dbClient = HybridNutritionDatabaseClient(catalog: catalog);

        final fixtures =
            <(String, List<DetectedFoodRegion>, bool, List<String>)>[
              (
                'meal_chicken_rice_broccoli.jpg',
                const <DetectedFoodRegion>[
                  DetectedFoodRegion(
                    label: 'Chicken Breast',
                    confidence: 0.94,
                    vesselType: FoodVesselType.plate,
                    estimatedGramsHint: 160,
                  ),
                  DetectedFoodRegion(
                    label: 'White Rice',
                    confidence: 0.91,
                    vesselType: FoodVesselType.plate,
                    estimatedGramsHint: 150,
                  ),
                ],
                false,
                const <String>[],
              ),
              (
                'creamy_chicken_curry_bowl.jpg',
                const <DetectedFoodRegion>[
                  DetectedFoodRegion(
                    label: 'Chicken Curry',
                    confidence: 0.87,
                    vesselType: FoodVesselType.deepBowl,
                  ),
                ],
                true,
                const <String>['high_variance_dish', 'deep_bowl_depth'],
              ),
              (
                'garden_salad_bowl.jpg',
                const <DetectedFoodRegion>[
                  DetectedFoodRegion(
                    label: 'Garden Salad',
                    confidence: 0.88,
                    vesselType: FoodVesselType.shallowBowl,
                  ),
                ],
                true,
                const <String>['high_variance_dish'],
              ),
            ];

        for (final (filename, regions, expectConfirm, expectedReasons)
            in fixtures) {
          final file = resolveFixture(filename);
          expect(file.existsSync(), isTrue, reason: filename);
          final bytes = file.readAsBytesSync();

          final rgb = await ImagePreprocessor.preprocessToRgbBytes(bytes);
          expect(
            rgb.length,
            ImagePreprocessor.defaultInputSize *
                ImagePreprocessor.defaultInputSize *
                3,
            reason: filename,
          );

          final router = FoodInputRouter(
            visionProvider: _FakeVisionProvider(regions),
            portionEstimator: const HeuristicPortionEstimator(),
            labelOcrProvider: DefaultLabelOCRProvider(
              textRecognizer: _FakeTextRecognizer(null),
            ),
            databaseClient: dbClient,
            nutritionEstimator: estimator,
          );
          final result = await router.routeImage(bytes);
          expect(
            result.inputType,
            FoodScanInputType.platedMeal,
            reason: filename,
          );
          expect(result.items.length, regions.length, reason: filename);
          expect(result.needsUserConfirmation, expectConfirm, reason: filename);
          for (final reason in expectedReasons) {
            expect(
              result.confirmationReasons,
              contains(reason),
              reason: '$filename missing $reason',
            );
          }
        }
      },
    );
  });
}
