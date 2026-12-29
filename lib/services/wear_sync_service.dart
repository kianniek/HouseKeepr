import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:health_keepr/health_keepr.dart';

import '../cubits/shopping_cubit.dart';
import '../models/coffee_recipe.dart';
import '../models/grocery_item.dart';
import 'coffee_firebase_service.dart';

/// Headless, Android-only, Web-safe, fail-silent bridge between HouseKeepr's
/// Flutter state/stores and the Wear OS companion via Play Services Data Layer.
///
/// Never renders UI and never throws on Web, iOS, desktop, tests, or Android
/// devices without a paired Wear OS watch.
class WearSyncService {
  WearSyncService._();
  static final WearSyncService instance = WearSyncService._();

  static const MethodChannel _methodChannel = MethodChannel(
    'housekeepr/wear_sync',
  );
  static const EventChannel _eventChannel = EventChannel(
    'housekeepr/wear_sync_events',
  );

  static const String pathMeta = '/housekeepr/meta';
  static const String pathShopping = '/housekeepr/shopping';
  static const String pathOpenGymTemplates = '/housekeepr/opengym/templates';
  static const String pathOpenGymActive = '/housekeepr/opengym/active';
  static const String pathCoffee = '/housekeepr/coffee';
  static const String pathFood = '/housekeepr/food';
  static const String pathRpcSyncNow = '/housekeepr/rpc/sync_now';

  static bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  StreamSubscription<dynamic>? _eventSub;
  Timer? _shoppingDebounce;
  ShoppingCubit? _shoppingCubit;
  String? _householdId;
  bool _processingMutations = false;

  /// Attaches the headless listener for incoming watch mutations and pushes
  /// initial snapshots for all 4 Wear OS modules.
  Future<void> init({
    required ShoppingCubit shoppingCubit,
    required String householdId,
  }) async {
    _shoppingCubit = shoppingCubit;
    _householdId = householdId;
    if (!_isSupported) return;

    await _eventSub?.cancel();
    try {
      _eventSub = _eventChannel.receiveBroadcastStream().listen((
        dynamic event,
      ) {
        if (event is Map) {
          unawaited(
            _applyWatchEvents(<Map<String, dynamic>>[
              Map<String, dynamic>.from(event),
            ]),
          );
        }
      }, onError: (_) {});
    } catch (_) {}

    await processPendingMutations();
    await pushAllSnapshots();
  }

  /// Detaches listeners and cancels pending timers.
  Future<void> dispose() async {
    _shoppingDebounce?.cancel();
    _shoppingDebounce = null;
    await _eventSub?.cancel();
    _eventSub = null;
    _shoppingCubit = null;
    _householdId = null;
  }

  /// Debounced Shopping snapshot push (300 ms) to match [WidgetService].
  void scheduleShoppingSnapshot(List<GroceryItem> items) {
    if (!_isSupported) return;
    _shoppingDebounce?.cancel();
    _shoppingDebounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(pushShoppingSnapshot(items));
    });
  }

  /// Pushes all 4 module snapshots plus sync metadata.
  Future<void> pushAllSnapshots() async {
    if (!_isSupported) return;
    final shoppingCubit = _shoppingCubit;
    final householdId = _householdId;

    await pushMetaSnapshot(householdReady: householdId != null);
    if (shoppingCubit != null) {
      await pushShoppingSnapshot(shoppingCubit.state.items);
    }
    if (householdId != null && householdId.isNotEmpty) {
      await pushCoffeeSnapshot(householdId: householdId);
    }
    await pushOpenGymTemplatesSnapshot();
    await pushFoodSnapshot();
  }

  Future<void> pushMetaSnapshot({required bool householdReady}) async {
    if (!_isSupported) return;
    final payload = <String, dynamic>{
      'householdReady': householdReady,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
    await _pushSnapshot(pathMeta, payload);
  }

  Future<void> pushShoppingSnapshot(List<GroceryItem> items) async {
    if (!_isSupported) return;
    final activeItems = items.where((i) => !i.isDeleted).toList();
    // Keep payload compact (< 100 KB): all unchecked items + up to 20 recently checked.
    final unchecked = activeItems.where((i) => !i.checked).toList();
    final checked = activeItems.where((i) => i.checked).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final compactItems = <GroceryItem>[
      ...unchecked.take(120),
      ...checked.take(20),
    ];

    final staples = _topStaples();
    final payload = <String, dynamic>{
      'uncheckedCount': unchecked.where((i) => !i.isRecipe).length,
      'items': compactItems
          .map(
            (i) => <String, dynamic>{
              'id': i.id,
              'name': i.name,
              'quantity': i.quantity,
              'unit': i.unit ?? '',
              'category': i.category.name,
              'categoryLabel': i.category.displayName,
              'categoryEmoji': i.category.emoji,
              'checked': i.checked,
              'isRecipe': i.isRecipe,
              if (i.parentRecipeId != null && i.parentRecipeId!.isNotEmpty)
                'parentRecipeId': i.parentRecipeId,
              'updatedAtMs': i.updatedAt.toUtc().millisecondsSinceEpoch,
            },
          )
          .toList(growable: false),
      'staples': staples,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
    await _pushSnapshot(pathShopping, payload);
  }

  Future<void> pushCoffeeSnapshot({required String householdId}) async {
    if (!_isSupported) return;
    final recipes = List<CoffeeRecipe>.of(CoffeeRegistry.recipes);
    try {
      final custom = await CoffeeFirebaseService(
        householdId: householdId,
      ).getCustomRecipes();
      final byId = <String, CoffeeRecipe>{
        for (final r in recipes) r.id: r,
        for (final r in custom) r.id: r,
      };
      recipes
        ..clear()
        ..addAll(byId.values);
    } catch (_) {
      // Fall back to built-in CoffeeRegistry defaults silently.
    }

    final payload = <String, dynamic>{
      'recipes': recipes
          .map(
            (r) => <String, dynamic>{
              'id': r.id,
              'displayName': r.displayName,
              'description': r.description,
              'defaultYieldMl': r.defaultYieldMl,
              'layers': r.layers
                  .map(
                    (l) => <String, dynamic>{
                      'id': l.id,
                      'name': l.name,
                      'color': l.color,
                      'partsRatio': l.partsRatio,
                      'unitLabel': l.unitLabel,
                    },
                  )
                  .toList(growable: false),
              'brewSteps': r.brewSteps
                  .map(
                    (s) => <String, dynamic>{
                      'index': s.index,
                      'title': s.title,
                      'description': s.description,
                      'durationSeconds': s.durationSeconds,
                      'targetTemperatureCelsius': s.targetTemperatureCelsius,
                    },
                  )
                  .toList(growable: false),
            },
          )
          .toList(growable: false),
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
    await _pushSnapshot(pathCoffee, payload);
  }

  Future<void> pushOpenGymTemplatesSnapshot() async {
    if (!_isSupported) return;
    final store = LocalHealthDataStore();
    try {
      final rawTemplates = await store.readCollection('open_gym', 'templates');
      final templates = rawTemplates
          .take(20)
          .map((t) {
            final entries = (t['entries'] as List?) ?? const <dynamic>[];
            final firstEntry = entries.whereType<Map>().isNotEmpty
                ? entries.whereType<Map>().first
                : null;
            return <String, dynamic>{
              'id': (t['id'] ?? '').toString(),
              'name': (t['name'] ?? 'Workout').toString(),
              'category': (t['category'] ?? '').toString(),
              'isFavorite': t['isFavorite'] == true,
              'exerciseCount': entries.length,
              'primaryExerciseName': (firstEntry?['exerciseName'] ?? '')
                  .toString(),
              'defaultRestSeconds':
                  (firstEntry?['restSeconds'] as num?)?.toInt() ?? 90,
              'exercises': entries
                  .whereType<Map>()
                  .take(12)
                  .map(
                    (e) => <String, dynamic>{
                      'exerciseId': (e['exerciseId'] ?? '').toString(),
                      'exerciseName': (e['exerciseName'] ?? '').toString(),
                      'setsCount': ((e['sets'] as List?)?.length) ?? 3,
                      'defaultReps': (e['defaultReps'] as num?)?.toInt() ?? 10,
                      'defaultWeightKg':
                          (e['defaultWeightKg'] as num?)?.toDouble() ?? 0.0,
                      'restSeconds': (e['restSeconds'] as num?)?.toInt() ?? 90,
                    },
                  )
                  .toList(growable: false),
            };
          })
          .toList(growable: false);

      await _pushSnapshot(pathOpenGymTemplates, <String, dynamic>{
        'templates': templates,
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {
    } finally {
      try {
        await store.close();
      } catch (_) {}
    }
  }

  Future<void> pushFoodSnapshot() async {
    if (!_isSupported) return;
    final store = LocalHealthDataStore();
    try {
      final repo = FoodTrackerRepository(store);
      final now = DateTime.now();
      final summary = await repo.loadDailySummary(now);
      final hydration = await repo.loadDailyHydrationSummary(now);
      final targets = await repo.loadNutritionTargets();
      final favoriteIds = await repo.loadFavoriteFoodIds();
      final recentIds = await repo.loadRecentFoodIds(limit: 8);
      final customFoods = await repo.loadCustomFoods();

      final foodById = <String, NutritionFood>{
        for (final f in customFoods) f.id: f,
      };
      try {
        final catalog = await NutritionCatalog.loadFromAsset();
        for (final f in catalog.foods) {
          foodById.putIfAbsent(f.id, () => f);
        }
      } catch (_) {}

      List<Map<String, dynamic>> serializeFoods(List<String> ids) {
        final out = <Map<String, dynamic>>[];
        for (final id in ids) {
          final food = foodById[id];
          if (food == null) continue;
          final macros = food.macrosForGrams(food.defaultServingGrams);
          out.add(<String, dynamic>{
            'id': food.id,
            'name': food.name,
            'defaultServingGrams': food.defaultServingGrams,
            'servingLabel': food.servingLabel,
            'kcalPerServing': macros.kcal,
            'proteinPerServing': macros.proteinGrams,
            'carbsPerServing': macros.carbsGrams,
            'fatPerServing': macros.fatGrams,
          });
        }
        return out;
      }

      final payload = <String, dynamic>{
        'totalKcal': summary.totalKcal,
        'dailyKcalGoal': summary.effectiveDailyKcalGoal,
        'remainingKcal': summary.remainingKcal,
        'goalProgress': summary.goalProgress,
        'isOverTarget': summary.isOverTarget,
        'totalProteinGrams': summary.totalProteinGrams,
        'proteinGoalGrams': targets.proteinGoalGrams,
        'totalCarbsGrams': summary.totalCarbsGrams,
        'carbsGoalGrams': targets.carbsGoalGrams,
        'totalFatGrams': summary.totalFatGrams,
        'fatGoalGrams': targets.fatGoalGrams,
        'totalWaterMl': hydration.totalWaterMl,
        'waterGoalMl': hydration.waterGoalMl,
        'totalCaffeineMg': hydration.totalCaffeineMg,
        'defaultMealType': MealType.defaultForLocalTime(now).name,
        'favorites': serializeFoods(favoriteIds.take(12).toList()),
        'recents': serializeFoods(recentIds),
        'updatedAtMs': now.millisecondsSinceEpoch,
      };
      await _pushSnapshot(pathFood, payload);
    } catch (_) {
    } finally {
      try {
        await store.close();
      } catch (_) {}
    }
  }

  /// Drains any watch mutations persisted in native SharedPreferences while the
  /// phone app was backgrounded or terminated.
  Future<void> processPendingMutations() async {
    if (!_isSupported || _processingMutations) return;
    _processingMutations = true;
    try {
      final raw = await _methodChannel.invokeMethod<List<dynamic>>(
        'consumePendingMutations',
      );
      if (raw == null || raw.isEmpty) return;
      final events = raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
      await _applyWatchEvents(events);
    } catch (_) {
    } finally {
      _processingMutations = false;
    }
  }

  Future<void> _applyWatchEvents(List<Map<String, dynamic>> events) async {
    if (events.isEmpty) return;
    final shoppingToggleIds = <String>[];
    var needsSyncAll = false;
    var foodUpdated = false;

    for (final event in events) {
      final path = (event['path'] ?? '').toString();
      final jsonStr = (event['json'] ?? '{}').toString();
      if (path == pathRpcSyncNow) {
        needsSyncAll = true;
        continue;
      }

      Map<String, dynamic> body;
      try {
        final decoded = jsonDecode(jsonStr);
        body = decoded is Map
            ? Map<String, dynamic>.from(decoded)
            : <String, dynamic>{};
      } catch (_) {
        continue;
      }

      if (path.startsWith('/housekeepr/mutations/shopping')) {
        await _handleShoppingMutation(body, shoppingToggleIds);
      } else if (path.startsWith('/housekeepr/mutations/food')) {
        final logged = await _handleFoodMutation(body);
        if (logged) foodUpdated = true;
      } else if (path.startsWith('/housekeepr/mutations/opengym')) {
        await _handleOpenGymMutation(body);
      }
    }

    // Batch all shopping check-off toggles into a single WriteBatch per guardrails.
    if (shoppingToggleIds.isNotEmpty) {
      try {
        await _shoppingCubit?.toggleItemsBatch(
          shoppingToggleIds.toSet().toList(growable: false),
        );
      } catch (_) {}
    }

    if (needsSyncAll) {
      await pushAllSnapshots();
    } else if (foodUpdated) {
      await pushFoodSnapshot();
    }
  }

  Future<void> _handleShoppingMutation(
    Map<String, dynamic> body,
    List<String> batchedToggleIds,
  ) async {
    final cubit = _shoppingCubit;
    if (cubit == null) return;
    final action = (body['action'] ?? body['type'] ?? '').toString();
    switch (action) {
      case 'toggle':
        final id = (body['itemId'] ?? '').toString();
        if (id.isNotEmpty) batchedToggleIds.add(id);
        break;
      case 'batch_toggle':
        final ids = (body['itemIds'] as List?) ?? const <dynamic>[];
        for (final rawId in ids) {
          final id = rawId.toString();
          if (id.isNotEmpty) batchedToggleIds.add(id);
        }
        break;
      case 'update_quantity':
        final id = (body['itemId'] ?? '').toString();
        final qty = (body['quantity'] as num?)?.toDouble();
        final unit = body['unit'] as String?;
        if (id.isNotEmpty && qty != null && qty > 0) {
          try {
            await cubit.updateQuantityAndUnit(id, qty, unit);
          } catch (_) {}
        }
        break;
      case 'add':
      case 'add_item':
        final name = (body['name'] ?? '').toString().trim();
        final qty = (body['quantity'] as num?)?.toDouble();
        final unit = (body['unit'] as String?)?.trim();
        if (name.isNotEmpty) {
          try {
            await cubit.addItem(
              name,
              quantity: qty,
              unit: (unit != null && unit.isNotEmpty) ? unit : null,
            );
          } catch (_) {}
        }
        break;
    }
  }

  Future<bool> _handleFoodMutation(Map<String, dynamic> body) async {
    final action = (body['action'] ?? body['type'] ?? '').toString();
    final mealType = MealType.fromString(body['mealType'] as String?);
    final store = LocalHealthDataStore();
    try {
      final repo = FoodTrackerRepository(store);
      if (action == 'log_water' || action == 'log_caffeine') {
        final waterMl = (body['waterMl'] as num?)?.round() ?? 0;
        final caffeineMg = (body['caffeineMg'] as num?)?.round() ?? 0;
        final label = body['label'] as String?;
        final loggedAtMs = (body['loggedAtMs'] as num?)?.toInt();
        if (waterMl <= 0 && caffeineMg <= 0) return false;
        await repo.saveHydrationEntry(
          HydrationEntry.create(
            waterMl: waterMl,
            caffeineMg: caffeineMg,
            label: label,
            loggedAt: loggedAtMs != null && loggedAtMs > 0
                ? DateTime.fromMillisecondsSinceEpoch(loggedAtMs, isUtc: true)
                : null,
          ),
        );
        return true;
      }
      if (action == 'log_food' || action == 'quick_kcal') {
        final foodName = (body['foodName'] ?? 'Quick Calories').toString();
        final foodId = body['foodId'] as String?;
        final servingGrams = (body['servingGrams'] as num?)?.toDouble() ?? 100;
        final kcal = (body['kcal'] as num?)?.toDouble() ?? 0;
        final protein = (body['proteinGrams'] as num?)?.toDouble() ?? 0;
        final carbs = (body['carbsGrams'] as num?)?.toDouble() ?? 0;
        final fat = (body['fatGrams'] as num?)?.toDouble() ?? 0;
        final loggedAtMs = (body['loggedAtMs'] as num?)?.toInt();
        if (kcal <= 0) return false;
        final log = MealLog.create(
          foodName: foodName,
          foodId: foodId,
          mealType: mealType,
          servingGrams: servingGrams,
          kcal: kcal,
          proteinGrams: protein,
          carbsGrams: carbs,
          fatGrams: fat,
          loggedAt: loggedAtMs != null && loggedAtMs > 0
              ? DateTime.fromMillisecondsSinceEpoch(loggedAtMs, isUtc: true)
              : null,
          estimationSource: 'wear_os',
        );
        await repo.saveMealLog(log);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      try {
        await store.close();
      } catch (_) {}
    }
  }

  Future<void> _handleOpenGymMutation(Map<String, dynamic> body) async {
    final action = (body['action'] ?? body['type'] ?? '').toString();
    if (action != 'save_workout_log' && action != 'finish_workout') return;
    final rawLog = body['workoutLog'] ?? body['workout'];
    if (rawLog is! Map) return;
    final store = LocalHealthDataStore();
    try {
      final record = Map<String, dynamic>.from(rawLog);
      record['id'] ??= record['workoutId'] ?? HealthRecordMetadata.generateId();
      record['updatedAt'] ??= HealthRecordMetadata.nowUtcIso();
      record['isSynced'] ??= false;
      await store.upsertRecord('open_gym', 'workouts', record);
    } catch (_) {
    } finally {
      try {
        await store.close();
      } catch (_) {}
    }
  }

  List<String> _topStaples() {
    return const <String>['Milk', 'Eggs', 'Bread', 'Bananas', 'Coffee beans'];
  }

  Future<void> _pushSnapshot(String path, Map<String, dynamic> payload) async {
    try {
      await _methodChannel.invokeMethod<bool>('pushSnapshot', <String, dynamic>{
        'path': path,
        'json': jsonEncode(payload),
      });
    } catch (_) {
      // Fail-silent on devices without Wear OS / Play Services Wearable.
    }
  }
}
