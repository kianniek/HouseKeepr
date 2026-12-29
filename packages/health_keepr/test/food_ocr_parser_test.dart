import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/src/contracts/health_data_store.dart';
import 'package:health_keepr/src/food_tracker/ai/food_ocr_parser.dart';
import 'package:health_keepr/src/food_tracker/ai/nutrition_estimator.dart';
import 'package:health_keepr/src/food_tracker/ml/food_classifier.dart';
import 'package:health_keepr/src/food_tracker/ml/food_text_recognizer.dart';
import 'package:health_keepr/src/food_tracker/ml/nutrition_catalog.dart';
import 'package:health_keepr/src/food_tracker/models/food_prediction.dart';
import 'package:health_keepr/src/food_tracker/models/meal_log.dart';
import 'package:health_keepr/src/food_tracker/models/nutrition_food.dart';
import 'package:health_keepr/src/food_tracker/storage/food_tracker_repository.dart';
import 'package:health_keepr/src/food_tracker/sync/nutrition_health_connect_gateway.dart';
import 'package:health_keepr/src/food_tracker/ui/food_tracker_screen.dart';

class _FakeTextRecognizer implements FoodTextRecognizer {
  _FakeTextRecognizer(this.text);
  final String? text;
  int calls = 0;

  @override
  Future<String?> extractText(Uint8List imageBytes) async {
    calls++;
    return text;
  }

  @override
  Future<LabelBoundsDetection?> detectLabelBounds(Uint8List imageBytes) async =>
      null;
}

class _FakeClassifier implements FoodClassifier {
  int classifyCalls = 0;

  @override
  Future<void> warmUp() async {}

  @override
  Future<List<FoodPrediction>> classifyImageBytes(
    Uint8List imageBytes, {
    int topK = 5,
  }) async {
    classifyCalls++;
    return const <FoodPrediction>[
      FoodPrediction(label: 'Oatmeal', rawIndex: 1, confidence: 0.9),
    ];
  }

  @override
  Future<void> dispose() async {}
}

class _InMemoryHealthDataStore implements HealthDataStore {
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

NutritionCatalog _ocrTestCatalog() {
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
  ]);
}

final Uint8List _valid1x1Png = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

void main() {
  group('FoodOcrParser unit tests', () {
    test('parses English nutrition label', () async {
      final estimator = HybridNutritionEstimator(
        catalog: _ocrTestCatalog(),
        llmRunner: _FakeLlmRunner(),
      );
      const text = '''
Greek Yogurt
Nutrition Facts
Serving size 150g
Calories 130
Total Fat 0g
Total Carbohydrate 6g
Protein 15g
''';
      final result = await FoodOcrParser.parse(text, estimator: estimator);
      expect(result, isNotNull);
      expect(result!.type, FoodOcrResultType.nutritionLabel);
      expect(result.title, 'Greek Yogurt');
      expect(result.servingGrams, 150);
      expect(result.kcal, 130);
      expect(result.fatGrams, 0);
      expect(result.carbsGrams, 6);
      expect(result.proteinGrams, 15);
    });

    test('parses Dutch nutrition label with kJ-only fallback', () async {
      final estimator = HybridNutritionEstimator(
        catalog: _ocrTestCatalog(),
        llmRunner: _FakeLlmRunner(),
      );
      const text = '''
Volkoren Crackers
Voedingswaarde per 100 g
Energie 1674 kJ
Vetten 8,5 g
waarvan verzadigd 1,2 g
Koolhydraten 64 g
Eiwitten 11 g
''';
      final result = await FoodOcrParser.parse(text, estimator: estimator);
      expect(result, isNotNull);
      expect(result!.type, FoodOcrResultType.nutritionLabel);
      expect(result.title, 'Volkoren Crackers');
      expect(result.servingGrams, 100);
      expect(result.kcal, closeTo(400.1, 0.5));
      expect(result.fatGrams, 8.5);
      expect(result.carbsGrams, 64);
      expect(result.proteinGrams, 11);
    });

    test(
      'parses structured manual entry summary with bullets and tildes (AH Kaasbroodje)',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Manual entry for 1 pastry (~85g):
o Food name: AH Kaasbroodje
o Serving (g): 85
o Calories (kcal): ~330
o Protein (g): ~7.5
o Carbs (g): ~24
o Fat (g): ~22
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.nutritionLabel);
        expect(result.title, 'AH Kaasbroodje');
        expect(result.servingGrams, 85);
        expect(result.kcal, 330);
        expect(result.proteinGrams, 7.5);
        expect(result.carbsGrams, 24);
        expect(result.fatGrams, 22);
      },
    );

    test(
      'parses structured manual entry summary (AH Chocoladebroodje)',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Manual entry for 1 pastry (~80g):
Food name: AH Chocoladebroodje
Serving (g): 80
Calories (kcal): 305
Protein (g): 5.5
Carbs (g): 33.5
Fat (g): 16
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.nutritionLabel);
        expect(result.title, 'AH Chocoladebroodje');
        expect(result.servingGrams, 80);
        expect(result.kcal, 305);
        expect(result.proteinGrams, 5.5);
        expect(result.carbsGrams, 33.5);
        expect(result.fatGrams, 16);
      },
    );

    test(
      'preserves digits in explicit Food name and falls back to parenthetical serving',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Manual entry for 1 portion (~125g):
Food name: 2% Greek Yogurt
Calories (kcal): 95
Protein (g): 12
Carbs (g): 5
Fat (g): 2.5
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.nutritionLabel);
        expect(result.title, '2% Greek Yogurt');
        expect(result.servingGrams, 125);
        expect(result.kcal, 95);
        expect(result.proteinGrams, 12);
        expect(result.carbsGrams, 5);
        expect(result.fatGrams, 2.5);
      },
    );

    test('parses recipe screenshot with ingredients and servings', () async {
      final estimator = HybridNutritionEstimator(
        catalog: _ocrTestCatalog(),
        llmRunner: _FakeLlmRunner(),
      );
      const text = '''
Breakfast Bowl
Serves 2
Ingredients:
- 80g muesli
- 100g kwark
''';
      final result = await FoodOcrParser.parse(text, estimator: estimator);
      expect(result, isNotNull);
      expect(result!.type, FoodOcrResultType.recipe);
      expect(result.title, 'Breakfast Bowl');
      expect(result.servingsCount, 2);
      expect(result.matchedIngredients, hasLength(2));
      expect(result.servingGrams, closeTo(180, 0.1));
      // 80g muesli (288 kcal) + 100g kwark (61 kcal) = 349 kcal
      expect(result.kcal, closeTo(349, 0.1));
    });

    test('returns null for non-label, non-recipe text', () async {
      final estimator = HybridNutritionEstimator(
        catalog: _ocrTestCatalog(),
        llmRunner: _FakeLlmRunner(),
      );
      const text = 'Freshly cooked dinner on a white plate';
      final result = await FoodOcrParser.parse(text, estimator: estimator);
      expect(result, isNull);
    });

    test(
      'parses Cajun Chicken Pasta social-media recipe screenshot with inline macros and 6 servings',
      tags: ['local-assets'],
      () async {
        final fixture = File('test/fixtures/cajun_chicken_pasta_recipe.jpg');
        expect(fixture.existsSync(), isTrue);
        expect(fixture.readAsBytesSync().length, greaterThan(1000));

        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const screenshotOcrText = '''
adamwolfefitness Subscribe
One pan Creamy Cajun Chicken Pasta 483 cals 53g protein 13g fat
39g carbs
Updating Cookbook in bio
Ingredients: this makes 6 servings
2.5 lb boneless, skinless chicken breast, diced
10 oz uncooked pasta (rigatoni)
1 medium yellow onion, diced
1 red bell pepper, diced
1/2 an orange bell pepper, diced
2 tbsp minced garlic
3 cups low-sodium chicken broth
1 block 1/3 fat cream cheese or 8 oz
50g grated Parmesan
Homemade Cajun Seasoning:
2 tsp smoked paprika
2 tsp garlic powder
1½ tsp onion powder
1 tsp dried oregano
1 tsp dried thyme
1 tsp black pepper
½–1 tsp cayenne pepper
1 tsp salt
Directions:
1. Mix together all of your Cajun seasoning.
9. Let it sit for 2-3 minutes to thicken, divide into 6 containers and you've got meal prep for the week!
Follow for more
#mealprep #highprotein #cajunchicken #chickenpasta
29 October
''';

        final result = await FoodOcrParser.parse(
          screenshotOcrText,
          estimator: estimator,
        );
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.recipe);
        expect(result.title, 'One pan Creamy Cajun Chicken Pasta');
        expect(result.servingsCount, 6);

        final perServing = result.scaledForServings(6);
        expect(perServing.kcal, 483);
        expect(perServing.proteinGrams, 53);
        expect(perServing.fatGrams, 13);
        expect(perServing.carbsGrams, 39);

        expect(result.kcal, 2898);
        expect(result.proteinGrams, 318);
        expect(result.fatGrams, 78);
        expect(result.carbsGrams, 234);
      },
    );

    test(
      'parses Allerhande column-split Voedingswaarden per persoon screenshot',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Romige pasta met kip en spinazie
Voedingswaarden per persoon
Energie
Koolhydraten
Eiwit
Vet
waarvan verzadigd
540 kcal
52 g
34 g
18 g
5 g
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.nutritionLabel);
        expect(result.title, 'Romige pasta met kip en spinazie');
        expect(result.kcal, 540);
        expect(result.carbsGrams, 52);
        expect(result.proteinGrams, 34);
        expect(result.fatGrams, 18);
      },
    );

    test(
      'parses Allerhande full recipe with Ingrediënten and bottom Voedingswaarden',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Hoofdgerecht
Vegetarisch
Geroosterde bloemkoolbowl met kwark
4 personen
Ingrediënten
- 300 g kwark
- 100 g muesli
Bereiding
Verwarm de oven voor.
Voedingswaarden per persoon
Energie 510 kcal
Koolhydraten 48 g
Eiwit 26 g
Vet 21 g
waarvan verzadigd 6 g
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.recipe);
        expect(result.title, 'Geroosterde bloemkoolbowl met kwark');
        expect(result.servingsCount, 4);
        final perServing = result.scaledForServings(4);
        expect(perServing.kcal, 510);
        expect(perServing.carbsGrams, 48);
        expect(perServing.proteinGrams, 26);
        expect(perServing.fatGrams, 21);
      },
    );

    test(
      'parses LeukeRecepten.nl recipe with checkbox bullets and Calorieën',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Kwark ontbijttaartjes
Aantal personen: 4
Ingrediënten
☐ 200 g kwark
☐ 150 g muesli
Voedingswaarden
Calorieën: 450 kcal
Vetten: 15 g
Koolhydraten: 45 g
Eiwitten: 25 g
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.recipe);
        expect(result.title, 'Kwark ontbijttaartjes');
        expect(result.servingsCount, 4);
        final perServing = result.scaledForServings(4);
        expect(perServing.kcal, 450);
        expect(perServing.fatGrams, 15);
        expect(perServing.carbsGrams, 45);
        expect(perServing.proteinGrams, 25);
      },
    );

    test(
      'parses Jumbo / Voedingscentrum Voedingswaarde with kJ / kcal and Verzadigd vet',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Boerenkool stamppot
Voedingswaarde per portie
Energie 2180 kJ / 520 kcal
Vet 18 g
Verzadigd vet 4 g
Koolhydraten 58 g
Eiwit 28 g
Vezels 9 g
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.nutritionLabel);
        expect(result.title, 'Boerenkool stamppot');
        expect(result.kcal, 520);
        expect(result.fatGrams, 18);
        expect(result.carbsGrams, 58);
        expect(result.proteinGrams, 28);
      },
    );

    test(
      'parses Dutch WPRM blog pipe-separated Voedingswaarde summary',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Snelle kip teriyaki bowl
Voedingswaarde
Calorieën: 420kcal | Koolhydraten: 38g | Eiwit: 32g | Vet: 14g
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.nutritionLabel);
        expect(result.title, 'Snelle kip teriyaki bowl');
        expect(result.kcal, 420);
        expect(result.carbsGrams, 38);
        expect(result.proteinGrams, 32);
        expect(result.fatGrams, 14);
      },
    );

    test('parses BBC Good Food vertical nutrition pill layout', () async {
      final estimator = HybridNutritionEstimator(
        catalog: _ocrTestCatalog(),
        llmRunner: _FakeLlmRunner(),
      );
      const text = '''
Creamy tomato pasta
Nutrition: per serving
kcal
456
fat
16g
saturates
5g
carbs
48g
sugars
12g
fibre
6g
protein
28g
salt
1.1g
''';
      final result = await FoodOcrParser.parse(text, estimator: estimator);
      expect(result, isNotNull);
      expect(result!.type, FoodOcrResultType.nutritionLabel);
      expect(result.title, 'Creamy tomato pasta');
      expect(result.kcal, 456);
      expect(result.fatGrams, 16);
      expect(result.carbsGrams, 48);
      expect(result.proteinGrams, 28);
    });

    test(
      'parses Dutch physical cookbook p.p. compact macro line with kh/eiw abbreviations',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Ovenschotel met zalm
4 pers.
Voedingswaarde p.p.: 510 kcal · 34 g eiw. · 42 g kh · 19 g vet
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.nutritionLabel);
        expect(result.title, 'Ovenschotel met zalm');
        expect(result.kcal, 510);
        expect(result.proteinGrams, 34);
        expect(result.carbsGrams, 42);
        expect(result.fatGrams, 19);
      },
    );

    test(
      'parses Dutch cookbook ingredient-only page with eetlepels, ASCII fractions, and dl',
      () async {
        final estimator = HybridNutritionEstimator(
          catalog: _ocrTestCatalog(),
          llmRunner: _FakeLlmRunner(),
        );
        const text = '''
Kwark met muesli ontbijt
voor 2 personen
Ingrediënten:
2 eetlepels muesli
1 1/2 dl kwark
''';
        final result = await FoodOcrParser.parse(text, estimator: estimator);
        expect(result, isNotNull);
        expect(result!.type, FoodOcrResultType.recipe);
        expect(result.title, 'Kwark met muesli ontbijt');
        expect(result.servingsCount, 2);
        expect(result.matchedIngredients, hasLength(2));
        // 2 eetlepels muesli = 30g muesli (108 kcal) + 1.5 dl kwark = 150g kwark (91.5 kcal) = 199.5 kcal
        expect(result.servingGrams, closeTo(180, 0.1));
        expect(result.kcal, closeTo(199.5, 0.1));
      },
    );
  });

  group('Snap Food OCR widget integration', () {
    testWidgets(
      'Snap Food detects nutrition label via OCR, skips classifier, and saves',
      (tester) async {
        final store = _InMemoryHealthDataStore();
        final classifier = _FakeClassifier();
        final recognizer = _FakeTextRecognizer('''
Protein Bar
Nutrition Facts
Serving size 60g
Calories 210
Total Fat 7g
Total Carbohydrate 18g
Protein 20g
''');
        await tester.pumpWidget(
          MaterialApp(
            home: FoodTrackerScreen(
              store: store,
              catalog: _ocrTestCatalog(),
              healthConnectGateway: _FakeHealthConnectGateway(),
              imagePicker: (_, _) async => '/tmp/label.png',
              imageBytesLoader: (_) async => _valid1x1Png,
              estimator: HybridNutritionEstimator(
                catalog: _ocrTestCatalog(),
                llmRunner: _FakeLlmRunner(),
              ),
              classifier: classifier,
              textRecognizer: recognizer,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Snap Food'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose from Gallery'));
        await tester.pumpAndSettle();

        expect(recognizer.calls, 1);
        expect(classifier.classifyCalls, 0);
        expect(find.text('Nutrition label detected'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Protein Bar'), findsOneWidget);
        expect(find.widgetWithText(TextField, '210'), findsOneWidget);

        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tester.ensureVisible(find.text('Log Meal'));
        await tester.tap(find.text('Log Meal'));
        await tester.pumpAndSettle();

        final logs = await FoodTrackerRepository(store).loadMealLogs();
        expect(logs, hasLength(1));
        expect(logs.first.foodName, 'Protein Bar');
        expect(logs.first.kcal, 210);
      },
    );

    testWidgets('Snap Food detects recipe screenshot with serving toggle', (
      tester,
    ) async {
      final store = _InMemoryHealthDataStore();
      final classifier = _FakeClassifier();
      final recognizer = _FakeTextRecognizer('''
Breakfast Bowl
Serves 2
Ingredients:
- 80g muesli
- 100g kwark
''');
      await tester.pumpWidget(
        MaterialApp(
          home: FoodTrackerScreen(
            store: store,
            catalog: _ocrTestCatalog(),
            healthConnectGateway: _FakeHealthConnectGateway(),
            imagePicker: (_, _) async => '/tmp/recipe.png',
            imageBytesLoader: (_) async => _valid1x1Png,
            estimator: HybridNutritionEstimator(
              catalog: _ocrTestCatalog(),
              llmRunner: _FakeLlmRunner(),
            ),
            classifier: classifier,
            textRecognizer: recognizer,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Snap Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from Gallery'));
      await tester.pumpAndSettle();

      expect(classifier.classifyCalls, 0);
      expect(find.text('Recipe detected (2 ingredients)'), findsOneWidget);
      expect(find.text('Per serving (1/2)'), findsOneWidget);
      expect(find.text('Whole recipe'), findsOneWidget);

      // Default is 1 serving: 349 / 2 = 174.5 kcal
      expect(find.widgetWithText(TextField, '174.5'), findsOneWidget);

      await tester.tap(find.text('Whole recipe'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '349'), findsOneWidget);
    });

    testWidgets(
      'Snap Food handles stored cajun_chicken_pasta_recipe.jpg fixture end-to-end',
      tags: ['local-assets'],
      (tester) async {
        final fixtureBytes = File(
          'test/fixtures/cajun_chicken_pasta_recipe.jpg',
        ).readAsBytesSync();
        final store = _InMemoryHealthDataStore();
        final classifier = _FakeClassifier();
        final recognizer = _FakeTextRecognizer('''
adamwolfefitness Subscribe
One pan Creamy Cajun Chicken Pasta 483 cals 53g protein 13g fat
39g carbs
Updating Cookbook in bio
Ingredients: this makes 6 servings
2.5 lb boneless, skinless chicken breast, diced
10 oz uncooked pasta (rigatoni)
1 medium yellow onion, diced
1 red bell pepper, diced
1/2 an orange bell pepper, diced
2 tbsp minced garlic
3 cups low-sodium chicken broth
1 block 1/3 fat cream cheese or 8 oz
50g grated Parmesan
Directions:
1. Mix together all of your Cajun seasoning.
9. Let it sit for 2-3 minutes to thicken, divide into 6 containers and you've got meal prep for the week!
Follow for more
#mealprep #highprotein #cajunchicken #chickenpasta
29 October
''');

        await tester.pumpWidget(
          MaterialApp(
            home: FoodTrackerScreen(
              store: store,
              catalog: _ocrTestCatalog(),
              healthConnectGateway: _FakeHealthConnectGateway(),
              imagePicker: (_, _) async =>
                  'test/fixtures/cajun_chicken_pasta_recipe.jpg',
              imageBytesLoader: (_) async => fixtureBytes,
              estimator: HybridNutritionEstimator(
                catalog: _ocrTestCatalog(),
                llmRunner: _FakeLlmRunner(),
              ),
              classifier: classifier,
              textRecognizer: recognizer,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Snap Food'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose from Gallery'));
        await tester.pumpAndSettle();

        expect(classifier.classifyCalls, 0);
        expect(
          find.widgetWithText(TextField, 'One pan Creamy Cajun Chicken Pasta'),
          findsOneWidget,
        );
        expect(find.text('Per serving (1/6)'), findsOneWidget);
        expect(find.text('Whole recipe'), findsOneWidget);

        // Default is 1 serving: 483 kcal, 53g P, 39g C, 13g F
        expect(find.widgetWithText(TextField, '483'), findsOneWidget);
        expect(find.widgetWithText(TextField, '53'), findsOneWidget);
        expect(find.widgetWithText(TextField, '39'), findsOneWidget);
        expect(find.widgetWithText(TextField, '13'), findsOneWidget);

        // Toggle to Whole recipe -> 2898 kcal
        await tester.tap(find.text('Whole recipe'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, '2898'), findsOneWidget);

        // Toggle back to 1 serving and Log Meal
        await tester.tap(find.text('Per serving (1/6)'));
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tester.ensureVisible(find.text('Log Meal'));
        await tester.tap(find.text('Log Meal'));
        await tester.pumpAndSettle();

        final logs = await FoodTrackerRepository(store).loadMealLogs();
        expect(logs, hasLength(1));
        expect(logs.first.foodName, 'One pan Creamy Cajun Chicken Pasta');
        expect(logs.first.kcal, 483);
        expect(logs.first.proteinGrams, 53);
        expect(logs.first.carbsGrams, 39);
        expect(logs.first.fatGrams, 13);
      },
    );
  });
}
