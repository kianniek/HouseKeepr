import '../../contracts/health_data_store.dart';
import '../../contracts/health_record_metadata.dart';
import '../models/daily_nutrition_summary.dart';
import '../models/food_reminder_settings.dart';
import '../models/hydration_entry.dart';
import '../models/meal_log.dart';
import '../models/meal_type.dart';
import '../models/nutrition_food.dart';
import '../models/nutrition_targets.dart';
import '../models/saved_meal_template.dart';
import '../pipeline/food_recognition_settings.dart';
import '../pipeline/nutrition_database_client.dart';
import 'food_data_exporter.dart';

/// Repository for local-first Food Tracker meal logs and settings.
///
/// Wraps [HealthDataStore] under [moduleId] (`'food_tracker'`) so production
/// code (`LocalHealthDataStore`) and in-memory fake stores share identical
/// serialization, sorting, and local-calendar filtering logic.
class FoodTrackerRepository {
  FoodTrackerRepository(this._store);

  static const String moduleId = 'food_tracker';
  static const String mealLogsCollection = 'meal_logs';
  static const String customFoodsCollection = 'custom_foods';
  static const String savedTemplatesCollection = 'saved_meal_templates';
  static const String hydrationLogsCollection = 'hydration_logs';
  static const String activeCaloriesCacheCollection = 'active_calories_cache';
  static const String settingsCollection = 'settings';
  static const String dailyGoalRecordId = 'daily_goal';
  static const String hydrationGoalsRecordId = 'hydration_goals';
  static const String favoriteFoodIdsRecordId = 'favorite_food_ids';
  static const String healthConnectSettingsRecordId = 'health_connect_settings';
  static const String dismissedHcIdsRecordId = 'dismissed_health_connect_ids';
  static const String foodReminderSettingsRecordId = 'food_reminder_settings';
  static const String foodRecognitionSettingsRecordId =
      'food_recognition_settings';
  static const double defaultDailyKcalGoal = 2000.0;

  final HealthDataStore _store;

  /// Inserts or updates a [MealLog] record.
  Future<void> saveMealLog(MealLog log) {
    return _store.upsertRecord(moduleId, mealLogsCollection, log.toJson());
  }

  /// Loads all persisted [MealLog] records sorted newest-first by [MealLog.loggedAt].
  Future<List<MealLog>> loadMealLogs() async {
    final rawRecords = await _store.readCollection(
      moduleId,
      mealLogsCollection,
    );
    final entries = <(MealLog, DateTime?)>[
      for (final raw in rawRecords)
        () {
          final log = MealLog.fromJson(raw);
          return (log, DateTime.tryParse(log.loggedAt)?.toUtc());
        }(),
    ];
    entries.sort((a, b) {
      final aTime = a.$2;
      final bTime = b.$2;
      if (aTime != null && bTime != null) {
        return bTime.compareTo(aTime);
      }
      if (aTime != null) return -1;
      if (bTime != null) return 1;
      return b.$1.loggedAt.compareTo(a.$1.loggedAt);
    });
    return [for (final entry in entries) entry.$1];
  }

  /// Loads all [MealLog] records whose local calendar date matches [date].
  Future<List<MealLog>> loadMealLogsForDate(DateTime date) async {
    final logs = await loadMealLogs();
    return logs.where((log) => log.isOnLocalDate(date)).toList();
  }

  /// Loads [MealLog] records for a specific [mealType] on [date].
  Future<List<MealLog>> loadMealLogsForMealTypeOnDate(
    DateTime date,
    MealType mealType,
  ) async {
    final logs = await loadMealLogsForDate(date);
    return logs.where((log) => log.mealType == mealType).toList();
  }

  /// Loads non-expired, non-negative cached barcode/USDA foods from Hive.
  Future<List<NutritionFood>> loadCachedDatabaseFoods({DateTime? now}) async {
    final current = (now ?? DateTime.now()).toUtc();
    final rawRecords = await _store.readCollection(
      moduleId,
      HybridNutritionDatabaseClient.cacheCollection,
    );
    final foods = <NutritionFood>[];
    final seenIds = <String>{};
    for (final record in rawRecords) {
      if (record['negative'] == true) continue;
      final rawExpiresAt = record['expiresAt']?.toString();
      final expiresAt = rawExpiresAt != null
          ? DateTime.tryParse(rawExpiresAt)?.toUtc()
          : null;
      if (expiresAt != null && !current.isBefore(expiresAt)) continue;
      final rawFood = record['food'];
      if (rawFood is! Map) continue;
      final food = NutritionFood.fromJson(Map<String, dynamic>.from(rawFood));
      if (food.id.isNotEmpty && seenIds.add(food.id)) {
        foods.add(food);
      }
    }
    return foods;
  }

  /// Saves a reusable [SavedMealTemplate].
  Future<void> saveMealTemplate(SavedMealTemplate template) {
    return _store.upsertRecord(
      moduleId,
      savedTemplatesCollection,
      template.toJson(),
    );
  }

  /// Loads all saved meal templates sorted alphabetically by name.
  Future<List<SavedMealTemplate>> loadMealTemplates() async {
    final raw = await _store.readCollection(moduleId, savedTemplatesCollection);
    final templates = raw.map(SavedMealTemplate.fromJson).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return templates;
  }

  /// Deletes a saved meal template by [id].
  Future<void> deleteMealTemplate(String id) {
    return _store.deleteRecord(moduleId, savedTemplatesCollection, id);
  }

  /// Saves a [HydrationEntry] (water/caffeine).
  Future<void> saveHydrationEntry(HydrationEntry entry) {
    return _store.upsertRecord(
      moduleId,
      hydrationLogsCollection,
      entry.toJson(),
    );
  }

  /// Loads all hydration entries.
  Future<List<HydrationEntry>> loadHydrationEntries() async {
    final raw = await _store.readCollection(moduleId, hydrationLogsCollection);
    return raw.map(HydrationEntry.fromJson).toList();
  }

  /// Loads hydration entries for [date]'s local calendar day.
  Future<List<HydrationEntry>> loadHydrationEntriesForDate(
    DateTime date,
  ) async {
    final all = await loadHydrationEntries();
    return all.where((e) => e.isOnLocalDate(date)).toList();
  }

  /// Deletes a hydration entry by [id].
  Future<void> deleteHydrationEntry(String id) {
    return _store.deleteRecord(moduleId, hydrationLogsCollection, id);
  }

  /// Persists daily water goal (ml) and caffeine limit (mg).
  Future<void> saveHydrationGoals({
    required int waterGoalMl,
    required int caffeineLimitMg,
  }) {
    return _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': hydrationGoalsRecordId,
      'waterGoalMl': waterGoalMl > 0
          ? waterGoalMl
          : DailyHydrationSummary.defaultWaterGoalMl,
      'caffeineLimitMg': caffeineLimitMg > 0
          ? caffeineLimitMg
          : DailyHydrationSummary.defaultCaffeineLimitMg,
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads daily hydration goals, falling back to defaults when unset.
  Future<({int waterGoalMl, int caffeineLimitMg})> loadHydrationGoals() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      hydrationGoalsRecordId,
    );
    final water = (raw?['waterGoalMl'] as num?)?.round();
    final caffeine = (raw?['caffeineLimitMg'] as num?)?.round();
    return (
      waterGoalMl: water != null && water > 0
          ? water
          : DailyHydrationSummary.defaultWaterGoalMl,
      caffeineLimitMg: caffeine != null && caffeine > 0
          ? caffeine
          : DailyHydrationSummary.defaultCaffeineLimitMg,
    );
  }

  /// Loads aggregated hydration & caffeine summary for [date].
  Future<DailyHydrationSummary> loadDailyHydrationSummary(DateTime date) async {
    final entries = await loadHydrationEntriesForDate(date);
    final goals = await loadHydrationGoals();
    return DailyHydrationSummary.fromEntries(
      date: date,
      entries: entries,
      waterGoalMl: goals.waterGoalMl,
      caffeineLimitMg: goals.caffeineLimitMg,
    );
  }

  /// Restores records from a parsed [FoodTrackerBackupBundle].
  Future<void> restoreBackup(FoodTrackerBackupBundle bundle) async {
    if (bundle.targets != null) {
      await saveNutritionTargets(bundle.targets!);
    }
    for (final food in bundle.customFoods) {
      await saveCustomFood(food);
    }
    for (final template in bundle.templates) {
      await saveMealTemplate(template);
    }
    for (final log in bundle.mealLogs) {
      await saveMealLog(log);
    }
    for (final entry in bundle.hydrationEntries) {
      await saveHydrationEntry(entry);
    }
  }

  /// Deletes the [MealLog] record with [id].
  Future<void> deleteMealLog(String id) {
    return _store.deleteRecord(moduleId, mealLogsCollection, id);
  }

  /// Persists the daily calorie goal in `'settings'` (`'daily_goal'`),
  /// preserving macro targets and shifting the on-target zone around [goal].
  Future<void> saveDailyKcalGoal(double goal) async {
    if (!goal.isFinite || goal <= 0) {
      throw ArgumentError.value(
        goal,
        'goal',
        'Daily kcal goal must be finite and positive.',
      );
    }
    final existing = await loadNutritionTargets();
    final minZone = goal > 100.0 ? goal - 100.0 : goal;
    final maxZone = goal + 100.0;
    await saveNutritionTargets(
      existing.copyWith(
        dailyKcalGoal: goal,
        kcalZoneMin: minZone,
        kcalZoneMax: maxZone,
      ),
    );
  }

  /// Loads the daily calorie goal, defaulting to [defaultDailyKcalGoal] (`2000.0`).
  Future<double> loadDailyKcalGoal() async {
    final targets = await loadNutritionTargets();
    return targets.dailyKcalGoal;
  }

  /// Persists [NutritionTargets] (calorie goal, on-target zone, macro goals).
  Future<void> saveNutritionTargets(NutritionTargets targets) {
    if (!targets.dailyKcalGoal.isFinite || targets.dailyKcalGoal <= 0) {
      throw ArgumentError.value(
        targets.dailyKcalGoal,
        'dailyKcalGoal',
        'Daily kcal goal must be finite and positive.',
      );
    }
    final zoneMin = targets.kcalZoneMin <= targets.kcalZoneMax
        ? targets.kcalZoneMin
        : targets.kcalZoneMax;
    final zoneMax = targets.kcalZoneMax >= targets.kcalZoneMin
        ? targets.kcalZoneMax
        : targets.kcalZoneMin;
    final normalized = targets.copyWith(
      kcalZoneMin: zoneMin,
      kcalZoneMax: zoneMax,
    );
    return _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': dailyGoalRecordId,
      ...normalized.toJson(),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads [NutritionTargets] from `'settings'` (`'daily_goal'`).
  Future<NutritionTargets> loadNutritionTargets() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      dailyGoalRecordId,
    );
    if (raw == null) {
      return const NutritionTargets();
    }
    return NutritionTargets.fromJson(raw);
  }

  /// Persists whether optional Health Connect nutrition sync is enabled.
  Future<void> saveHealthConnectSyncEnabled(bool enabled) async {
    final existing = await _store.readRecord(
      moduleId,
      settingsCollection,
      healthConnectSettingsRecordId,
    );
    await _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      ...?existing,
      'id': healthConnectSettingsRecordId,
      'enabled': enabled,
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads whether Health Connect nutrition sync is enabled (defaults to `false`).
  Future<bool> loadHealthConnectSyncEnabled() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      healthConnectSettingsRecordId,
    );
    final rawEnabled = raw?['enabled'];
    return rawEnabled is bool ? rawEnabled : false;
  }

  /// Persists whether active burned calories from Health Connect are added to the daily goal.
  Future<void> saveAdjustGoalWithActiveCalories(bool adjust) async {
    final existing = await _store.readRecord(
      moduleId,
      settingsCollection,
      healthConnectSettingsRecordId,
    );
    await _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      ...?existing,
      'id': healthConnectSettingsRecordId,
      'adjustGoalWithActiveCalories': adjust,
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads whether active burned calories are added to the daily goal (defaults to `false`).
  Future<bool> loadAdjustGoalWithActiveCalories() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      healthConnectSettingsRecordId,
    );
    final rawAdjust = raw?['adjustGoalWithActiveCalories'];
    return rawAdjust is bool ? rawAdjust : false;
  }

  static String _localDateKey(DateTime date) {
    final local = date.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Caches active burned calories for [date]'s local calendar day.
  Future<void> saveActiveBurnedKcalForDate(DateTime date, double kcal) {
    final sanitized = (kcal.isFinite && kcal > 0) ? kcal : 0.0;
    return _store.upsertRecord(
      moduleId,
      activeCaloriesCacheCollection,
      <String, dynamic>{
        'id': _localDateKey(date),
        'kcal': sanitized,
        'updatedAt': HealthRecordMetadata.nowUtcIso(),
        'isSynced': false,
      },
    );
  }

  /// Loads cached active burned calories for [date]'s local calendar day.
  Future<double> loadActiveBurnedKcalForDate(DateTime date) async {
    final raw = await _store.readRecord(
      moduleId,
      activeCaloriesCacheCollection,
      _localDateKey(date),
    );
    final val = raw?['kcal'];
    if (val is num && val.isFinite && val > 0) {
      return val.toDouble();
    }
    return 0.0;
  }

  /// Loads Health Connect record IDs that the user explicitly deleted locally.
  Future<Set<String>> loadDismissedHealthConnectIds() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      dismissedHcIdsRecordId,
    );
    final rawIds = raw?['ids'];
    if (rawIds is! List) return const <String>{};
    return rawIds.map((e) => e.toString()).where((id) => id.isNotEmpty).toSet();
  }

  /// Marks [hcId] as dismissed so it is not re-imported on future syncs.
  Future<void> addDismissedHealthConnectId(String hcId) async {
    if (hcId.trim().isEmpty) return;
    final current = (await loadDismissedHealthConnectIds()).toSet();
    if (!current.add(hcId)) return;
    await _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': dismissedHcIdsRecordId,
      'ids': current.toList(growable: false),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Removes [hcId] from the dismissed Health Connect IDs set (e.g. on Undo).
  Future<void> removeDismissedHealthConnectId(String hcId) async {
    if (hcId.trim().isEmpty) return;
    final current = (await loadDismissedHealthConnectIds()).toSet();
    if (!current.remove(hcId)) return;
    await _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': dismissedHcIdsRecordId,
      'ids': current.toList(growable: false),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  Future<void> _importChain = Future<void>.value();

  /// Imports [MealLog]s from Health Connect (both external apps and missing
  /// HouseKeepr records), deduplicating by `healthConnectId` and `id` and
  /// skipping dismissed IDs. Returns the count imported.
  Future<int> importExternalMealLogs(List<MealLog> externalLogs) {
    if (externalLogs.isEmpty) return Future<int>.value(0);
    final run = _importChain.then(
      (_) => _importExternalMealLogsImpl(externalLogs),
    );
    _importChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<int> _importExternalMealLogsImpl(List<MealLog> externalLogs) async {
    final existing = await loadMealLogs();
    final knownHcIds = existing
        .map((l) => l.healthConnectId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    final knownLocalIds = existing.map((l) => l.id).toSet();
    final dismissedIds = await loadDismissedHealthConnectIds();

    var importedCount = 0;
    for (final log in externalLogs) {
      final hcId = log.healthConnectId;
      if (hcId == null || hcId.isEmpty) continue;
      final deterministicId = 'hc_$hcId';
      if (knownHcIds.contains(hcId) ||
          knownLocalIds.contains(log.id) ||
          knownLocalIds.contains(deterministicId) ||
          dismissedIds.contains(hcId)) {
        continue;
      }
      final normalized = log.id == deterministicId
          ? log
          : log.copyWith(id: deterministicId);
      knownHcIds.add(hcId);
      knownLocalIds.add(normalized.id);
      await saveMealLog(normalized);
      importedCount++;
    }
    return importedCount;
  }

  /// Loads meal logs for [date] and the daily targets into a [DailyNutritionSummary].
  Future<DailyNutritionSummary> loadDailySummary(DateTime date) async {
    final logs = await loadMealLogsForDate(date);
    final targets = await loadNutritionTargets();
    final activeBurnedKcal = await loadActiveBurnedKcalForDate(date);
    final adjustGoal = await loadAdjustGoalWithActiveCalories();
    return DailyNutritionSummary.fromMealLogs(
      date: date,
      logs: logs,
      dailyKcalGoal: targets.dailyKcalGoal,
      targets: targets,
      activeBurnedKcal: activeBurnedKcal,
      adjustGoalWithActiveCalories: adjustGoal,
    );
  }

  /// Persists [FoodReminderSettings] in `'settings'` (`'food_reminder_settings'`).
  Future<void> saveFoodReminderSettings(FoodReminderSettings settings) {
    return _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': foodReminderSettingsRecordId,
      ...settings.toJson(),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads [FoodReminderSettings], defaulting to [FoodReminderSettings()] if unset.
  Future<FoodReminderSettings> loadFoodReminderSettings() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      foodReminderSettingsRecordId,
    );
    if (raw == null) return const FoodReminderSettings();
    return FoodReminderSettings.fromJson(raw);
  }

  /// Persists [FoodRecognitionSettings] controlling cloud lookup and thresholds.
  Future<void> saveFoodRecognitionSettings(FoodRecognitionSettings settings) {
    return _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': foodRecognitionSettingsRecordId,
      ...settings.toJson(),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads [FoodRecognitionSettings], defaulting to [FoodRecognitionSettings()].
  Future<FoodRecognitionSettings> loadFoodRecognitionSettings() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      foodRecognitionSettingsRecordId,
    );
    if (raw == null) return const FoodRecognitionSettings();
    return FoodRecognitionSettings.fromJson(raw);
  }

  /// Clears all locally stored Food Tracker data.
  Future<void> clearAllData() {
    return _store.clearModuleData(moduleId);
  }

  /// Saves a user-created [NutritionFood] profile in `'custom_foods'`.
  Future<void> saveCustomFood(NutritionFood food) {
    final json = food.toJson();
    json['updatedAt'] = HealthRecordMetadata.nowUtcIso();
    json['isSynced'] = false;
    return _store.upsertRecord(moduleId, customFoodsCollection, json);
  }

  /// Loads all user-created [NutritionFood] profiles.
  Future<List<NutritionFood>> loadCustomFoods() async {
    final rawRecords = await _store.readCollection(
      moduleId,
      customFoodsCollection,
    );
    return rawRecords.map(NutritionFood.fromJson).toList();
  }

  /// Deletes a user-created [NutritionFood] profile by [id].
  Future<void> deleteCustomFood(String id) {
    return _store.deleteRecord(moduleId, customFoodsCollection, id);
  }

  /// Persists the list of favorite food IDs.
  Future<void> saveFavoriteFoodIds(List<String> ids) {
    final deduplicated = ids.where((id) => id.isNotEmpty).toSet().toList();
    return _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': favoriteFoodIdsRecordId,
      'ids': deduplicated,
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads the persisted list of favorite food IDs.
  Future<List<String>> loadFavoriteFoodIds() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      favoriteFoodIdsRecordId,
    );
    final rawIds = raw?['ids'];
    if (rawIds is! List) return const <String>[];
    return rawIds
        .map((e) => e.toString())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
  }

  /// Toggles [foodId] in the persisted favorites list and returns the updated list.
  Future<List<String>> toggleFavoriteFoodId(String foodId) async {
    if (foodId.isEmpty) return loadFavoriteFoodIds();
    final current = (await loadFavoriteFoodIds()).toList();
    if (current.contains(foodId)) {
      current.remove(foodId);
    } else {
      current.insert(0, foodId);
    }
    await saveFavoriteFoodIds(current);
    return current;
  }

  /// Returns up to [limit] recently logged food IDs (newest-first, deduplicated).
  Future<List<String>> loadRecentFoodIds({int limit = 8}) async {
    if (limit <= 0) return const <String>[];
    final logs = await loadMealLogs();
    final seen = <String>{};
    final recent = <String>[];
    for (final log in logs) {
      final foodId = log.foodId;
      if (foodId == null || foodId.isEmpty) continue;
      if (seen.add(foodId)) {
        recent.add(foodId);
        if (recent.length >= limit) break;
      }
    }
    return recent;
  }
}
