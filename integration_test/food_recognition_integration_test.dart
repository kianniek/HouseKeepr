import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:health_keepr/src/food_tracker/ml/food_text_recognizer.dart';
import 'package:integration_test/integration_test.dart';

/// Device/emulator integration test running real on-device `LiteRtFoodClassifier`
/// and Android ML Kit `FoodOcrBridge` (`housekeepr/food_ocr`).
///
/// Run on a connected Android device or emulator:
///   flutter test integration_test/food_recognition_integration_test.dart
///
/// Optional fixture directory override:
///   --dart-define=FOOD_FIXTURES_DIR=/path/to/packages/health_keepr/test/fixtures
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const fixturesDir = String.fromEnvironment(
    'FOOD_FIXTURES_DIR',
    defaultValue: 'packages/health_keepr/test/fixtures',
  );

  testWidgets(
    'LiteRtFoodClassifier warms up and classifies real food fixtures on device',
    (tester) async {
      final classifier = LiteRtFoodClassifier();
      addTearDown(classifier.dispose);

      await classifier.warmUp();

      final catalog = await NutritionCatalog.loadFromAsset();
      final router = FoodInputRouter(
        visionProvider: LiteRtVisionProvider(classifier),
        portionEstimator: const HeuristicPortionEstimator(),
        labelOcrProvider: DefaultLabelOCRProvider(
          textRecognizer: MethodChannelFoodTextRecognizer(),
        ),
        databaseClient: HybridNutritionDatabaseClient(catalog: catalog),
        nutritionEstimator: HybridNutritionEstimator(catalog: catalog),
      );

      final fixtureNames = <String>[
        'meal_chicken_rice_broccoli.jpg',
        'creamy_chicken_curry_bowl.jpg',
        'garden_salad_bowl.jpg',
      ];

      for (final name in fixtureNames) {
        final file = File('$fixturesDir/$name');
        if (!file.existsSync()) {
          debugPrint('Skipping missing fixture on device: ${file.path}');
          continue;
        }
        final bytes = await file.readAsBytes();
        final sw = Stopwatch()..start();
        final predictions = await classifier.classifyImageBytes(bytes, topK: 5);
        sw.stop();

        expect(predictions, isNotEmpty, reason: 'No predictions for $name');
        expect(
          sw.elapsedMilliseconds,
          lessThan(5000),
          reason: 'Inference too slow for $name (${sw.elapsedMilliseconds}ms)',
        );

        final result = await router.routeImage(bytes);
        expect(
          result.items,
          isNotEmpty,
          reason: 'Router returned empty for $name',
        );
        debugPrint(
          '$name -> ${result.inputType.wireValue} | '
          '${result.items.first.name} (${result.items.first.confidenceScore.toStringAsFixed(2)}) '
          'in ${sw.elapsedMilliseconds}ms',
        );
      }
    },
  );

  testWidgets(
    'MethodChannelFoodTextRecognizer extracts text from recipe fixture on Android',
    (tester) async {
      final file = File('$fixturesDir/cajun_chicken_pasta_recipe.jpg');
      if (!file.existsSync()) {
        debugPrint('Skipping missing OCR fixture on device: ${file.path}');
        return;
      }

      final bytes = await file.readAsBytes();
      final recognizer = MethodChannelFoodTextRecognizer();
      final extracted = await recognizer.extractText(bytes);

      expect(extracted, isNotNull);
      expect(extracted!.toLowerCase(), contains('chicken'));
      debugPrint(
        'OCR extracted ${extracted.length} chars from recipe fixture.',
      );
    },
  );
}
