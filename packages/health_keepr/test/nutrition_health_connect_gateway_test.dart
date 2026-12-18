import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('housekeepr/health_connect');

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'readNutritionAndActiveCalories parses external meals and sums active kcal',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'readRecords') {
              return <String, dynamic>{
                'nutrition': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'hc_own_1',
                    'clientRecordId': 'housekeepr_nutrition_local_123',
                    'name': 'Own Meal',
                    'mealType': 'breakfast',
                    'timeIso': '2026-12-12T08:00:00Z',
                    'kcal': 300.0,
                    'proteinGrams': 20.0,
                    'carbsGrams': 30.0,
                    'fatGrams': 10.0,
                    'sourcePackage': 'com.kianhamidi.housekeepr',
                    'isExternal': false,
                  },
                  <String, dynamic>{
                    'id': 'hc_ext_1',
                    'name': 'Protein Shake',
                    'mealType': 'snack',
                    'timeIso': '2026-12-12T10:30:00Z',
                    'kcal': 220.0,
                    'proteinGrams': 30.0,
                    'carbsGrams': 12.0,
                    'fatGrams': 4.0,
                    'sourcePackage': 'com.myfitnesspal.android',
                    'isExternal': true,
                  },
                ],
                'activeCalories': <Map<String, dynamic>>[
                  <String, dynamic>{'kcal': 180.5},
                  <String, dynamic>{'kcal': 140.0},
                ],
              };
            }
            return null;
          });

      final gateway = MethodChannelNutritionHealthConnectGateway();
      final result = await gateway.readNutritionAndActiveCalories(
        DateTime(2026, 12, 12),
        DateTime(2026, 12, 13),
      );

      expect(result, isNotNull);
      expect(result!.externalMeals, hasLength(1));
      final meal = result.externalMeals.single;
      expect(meal.foodName, 'Protein Shake');
      expect(meal.mealType, MealType.snack);
      expect(meal.healthConnectId, 'hc_ext_1');
      expect(meal.sourcePackage, 'com.myfitnesspal.android');
      expect(meal.isExternal, isTrue);
      expect(meal.kcal, 220.0);
      expect(meal.proteinGrams, 30.0);
      expect(result.activeBurnedKcal, closeTo(320.5, 0.001));
    },
  );

  test(
    'hasReadNutritionAndActivityPermissions and requestAllNutritionPermissions pass expected keys',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final calls = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'hasPermissions') return true;
            if (call.method == 'requestPermissions') {
              return <String, dynamic>{'granted': true};
            }
            return null;
          });

      final gateway = MethodChannelNutritionHealthConnectGateway();
      expect(await gateway.hasReadNutritionAndActivityPermissions(), isTrue);
      expect(await gateway.requestAllNutritionPermissions(), isTrue);

      expect(calls, hasLength(2));
      expect(
        (calls[0].arguments as Map)['permissions'],
        equals(<String>['read_nutrition', 'read_active_calories']),
      );
      expect(
        (calls[1].arguments as Map)['permissions'],
        equals(<String>[
          'write_nutrition',
          'read_nutrition',
          'read_active_calories',
        ]),
      );
    },
  );

  test(
    'pruneOrphanedNutritionRecords sends recordType and valid IDs',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      MethodCall? recordedCall;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            recordedCall = call;
            if (call.method == 'pruneOrphanedRecords') return 3;
            return null;
          });

      final gateway = MethodChannelNutritionHealthConnectGateway();
      final deleted = await gateway.pruneOrphanedNutritionRecords(
        validLocalIds: const <String>['local_1'],
        validHcIds: const <String>['hc_1'],
      );

      expect(deleted, 3);
      expect(recordedCall?.method, 'pruneOrphanedRecords');
      expect(
        recordedCall?.arguments,
        equals(<String, dynamic>{
          'recordType': 'nutrition',
          'validIds': <String>['local_1'],
          'validHcIds': <String>['hc_1'],
        }),
      );
    },
  );
}
