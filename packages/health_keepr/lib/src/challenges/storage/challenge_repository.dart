import '../../contracts/health_data_store.dart';
import '../../contracts/health_record_metadata.dart';
import '../models/challenge_calendar_cache.dart';
import '../models/challenge_daily_log.dart';
import '../models/challenge_goal_block.dart';
import '../models/challenge_goal_def.dart';
import '../models/challenge_reminder_settings.dart';
import '../models/challenge_run.dart';
import '../models/challenge_template.dart';

/// Local-first repository for the 75-day custom challenge tracker.
///
/// Wraps [HealthDataStore] under [moduleId] (`'challenges'`) so production
/// code (`LocalHealthDataStore`) and unit tests share identical behavior.
class ChallengeRepository {
  ChallengeRepository(this._store);

  static const String moduleId = 'challenges';
  static const String templatesCollection = 'templates';
  static const String runsCollection = 'runs';
  static const String goalDefsCollection = 'goal_defs';
  static const String dailyLogsCollection = 'daily_logs';
  static const String calendarCacheCollection = 'calendar_cache';
  static const String customBlocksCollection = 'custom_blocks';
  static const String settingsCollection = 'settings';
  static const String reminderSettingsRecordId = 'challenge_reminder_settings';
  static const String calendarSettingsRecordId = 'challenge_calendar_settings';

  final HealthDataStore _store;

  HealthDataStore get store => _store;

  /// Ensures the built-in 75-day template exists and returns all templates.
  Future<List<ChallengeTemplate>> loadTemplates() async {
    final raw = await _store.readCollection(moduleId, templatesCollection);
    if (raw.isEmpty) {
      final seed = ChallengeTemplate.default75Day();
      await saveTemplate(seed);
      return <ChallengeTemplate>[seed];
    }
    final templates = raw.map(ChallengeTemplate.fromJson).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return templates;
  }

  Future<void> saveTemplate(ChallengeTemplate template) {
    return _store.upsertRecord(
      moduleId,
      templatesCollection,
      template.toJson(),
    );
  }

  /// Loads all challenge runs sorted active-first, then newest [startDate].
  Future<List<ChallengeRun>> loadRuns() async {
    final raw = await _store.readCollection(moduleId, runsCollection);
    final runs = raw.map(ChallengeRun.fromJson).toList();
    runs.sort((a, b) {
      final statusCmp = a.status.index.compareTo(b.status.index);
      if (statusCmp != 0) return statusCmp;
      return b.startDate.compareTo(a.startDate);
    });
    return runs;
  }

  Future<void> saveRun(ChallengeRun run) {
    return _store.upsertRecord(moduleId, runsCollection, run.toJson());
  }

  /// Deletes [runId] along with its associated `goal_defs` and `daily_logs`,
  /// leaving templates, custom blocks, and other runs untouched.
  Future<void> deleteRun(String runId) async {
    final goals = await loadGoalDefs(runId);
    for (final g in goals) {
      await _store.deleteRecord(moduleId, goalDefsCollection, g.id);
    }
    final logs = await loadDailyLogsForRun(runId);
    for (final l in logs) {
      await _store.deleteRecord(moduleId, dailyLogsCollection, l.id);
    }
    await _store.deleteRecord(moduleId, runsCollection, runId);
  }

  /// Spawns a new [ChallengeRun] from [template] and instantiates its initial
  /// versioned [ChallengeGoalDef] records starting on [startDate].
  Future<ChallengeRun> createRunFromTemplate(
    ChallengeTemplate template, {
    String? title,
    required String startDate,
    ChallengeDayRhythm dayRhythm = ChallengeDayRhythm.gymOnOddDays,
  }) async {
    final run = ChallengeRun(
      id: HealthRecordMetadata.generateId(),
      templateId: template.id,
      title: (title != null && title.trim().isNotEmpty)
          ? title.trim()
          : template.title,
      startDate: startDate,
      durationDays: template.durationDays,
      status: ChallengeRunStatus.active,
      dayRhythm: dayRhythm,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );
    await saveRun(run);
    for (final spec in template.defaultGoalSpecs) {
      final def = spec.toGoalDef(runId: run.id, effectiveFrom: startDate);
      await saveGoalDef(def);
    }
    return run;
  }

  /// Loads all goal definitions for [runId], ordered by `sortOrder`.
  Future<List<ChallengeGoalDef>> loadGoalDefs(String runId) async {
    final raw = await _store.readCollection(moduleId, goalDefsCollection);
    final defs = raw
        .map(ChallengeGoalDef.fromJson)
        .where((g) => g.runId == runId)
        .toList();
    defs.sort((a, b) {
      final orderCmp = a.sortOrder.compareTo(b.sortOrder);
      if (orderCmp != 0) return orderCmp;
      return a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
    return defs;
  }

  Future<void> saveGoalDef(ChallengeGoalDef goalDef) {
    return _store.upsertRecord(moduleId, goalDefsCollection, goalDef.toJson());
  }

  /// Archives [goal] starting on [archivedFromDateKey] without mutating prior
  /// daily logs.
  Future<ChallengeGoalDef> archiveGoal(
    ChallengeGoalDef goal, {
    required String archivedFromDateKey,
  }) async {
    final archived = goal.copyWith(archivedFrom: archivedFromDateKey);
    await saveGoalDef(archived);
    return archived;
  }

  /// Updates [goal]'s reminder times **in-place** without bumping [version] or
  /// altering `effectiveFrom` / historical completion.
  Future<ChallengeGoalDef> updateGoalReminderTimes(
    ChallengeGoalDef goal,
    List<String> reminderTimes,
  ) async {
    final updated = goal.copyWith(reminderTimes: reminderTimes);
    await saveGoalDef(updated);
    return updated;
  }

  /// Append-only goal edit: archives [previous] at [effectiveFromDateKey] and
  /// inserts a new versioned [ChallengeGoalDef] starting on
  /// [effectiveFromDateKey] so historical targets are never mutated in place.
  Future<ChallengeGoalDef> replaceGoalVersion({
    required ChallengeGoalDef previous,
    required String effectiveFromDateKey,
    String? label,
    String? category,
    ChallengeGoalType? type,
    double? targetValue,
    bool? isUpperBound,
    String? unit,
    ChallengeGoalCadence? cadence,
    ChallengeAutofillSource? autofillSource,
  }) async {
    final archived = previous.copyWith(archivedFrom: effectiveFromDateKey);
    await saveGoalDef(archived);
    final nextVersion = previous.copyWith(
      id: HealthRecordMetadata.generateId(),
      version: previous.version + 1,
      label: label ?? previous.label,
      category: category ?? previous.category,
      type: type ?? previous.type,
      targetValue: targetValue ?? previous.targetValue,
      isUpperBound: isUpperBound ?? previous.isUpperBound,
      unit: unit ?? previous.unit,
      cadence: cadence ?? previous.cadence,
      autofillSource: autofillSource ?? previous.autofillSource,
      effectiveFrom: effectiveFromDateKey,
      clearArchivedFrom: true,
    );
    await saveGoalDef(nextVersion);
    return nextVersion;
  }

  /// Loads a single daily log by ([runId], [dateKey]), or `null`.
  Future<ChallengeDailyLog?> loadDailyLog(String runId, String dateKey) async {
    final raw = await _store.readRecord(
      moduleId,
      dailyLogsCollection,
      ChallengeDailyLog.recordIdFor(runId, dateKey),
    );
    if (raw == null) return null;
    return ChallengeDailyLog.fromJson(raw);
  }

  /// Loads all daily logs for [runId].
  Future<List<ChallengeDailyLog>> loadDailyLogsForRun(String runId) async {
    final raw = await _store.readCollection(moduleId, dailyLogsCollection);
    return raw
        .map(ChallengeDailyLog.fromJson)
        .where((log) => log.runId == runId)
        .toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
  }

  Future<void> saveDailyLog(ChallengeDailyLog log) {
    return _store.upsertRecord(moduleId, dailyLogsCollection, log.toJson());
  }

  /// Loads global daily reminder settings.
  Future<ChallengeReminderSettings> loadReminderSettings() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      reminderSettingsRecordId,
    );
    if (raw == null) return const ChallengeReminderSettings();
    return ChallengeReminderSettings.fromJson(raw);
  }

  /// Persists global daily reminder settings.
  Future<void> saveReminderSettings(ChallengeReminderSettings settings) {
    return _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': reminderSettingsRecordId,
      ...settings.toJson(),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads opt-in read-only calendar integration settings.
  Future<ChallengeCalendarSettings> loadCalendarSettings() async {
    final raw = await _store.readRecord(
      moduleId,
      settingsCollection,
      calendarSettingsRecordId,
    );
    if (raw == null) return const ChallengeCalendarSettings();
    return ChallengeCalendarSettings.fromJson(raw);
  }

  /// Persists opt-in read-only calendar integration settings.
  Future<void> saveCalendarSettings(ChallengeCalendarSettings settings) {
    return _store.upsertRecord(moduleId, settingsCollection, <String, dynamic>{
      'id': calendarSettingsRecordId,
      ...settings.toJson(),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  /// Loads the cached calendar snapshot for local [dateKey], or `null`.
  Future<ChallengeCalendarDayCache?> loadCalendarDayCache(
    String dateKey,
  ) async {
    final raw = await _store.readRecord(
      moduleId,
      calendarCacheCollection,
      dateKey,
    );
    if (raw == null) return null;
    return ChallengeCalendarDayCache.fromJson(raw);
  }

  /// Persists a minimal per-day calendar snapshot in `'calendar_cache'`.
  Future<void> saveCalendarDayCache(ChallengeCalendarDayCache dayCache) {
    return _store.upsertRecord(
      moduleId,
      calendarCacheCollection,
      dayCache.toJson(),
    );
  }

  /// Updates `sortOrder` in-place on [orderedGoals] without bumping `version`.
  Future<void> saveGoalSortOrders(List<ChallengeGoalDef> orderedGoals) async {
    for (var i = 0; i < orderedGoals.length; i++) {
      final goal = orderedGoals[i];
      if (goal.sortOrder == i) continue;
      await saveGoalDef(goal.copyWith(sortOrder: i));
    }
  }

  /// Loads user-created reusable custom blocks sorted alphabetically.
  Future<List<ChallengeGoalBlock>> loadCustomBlocks() async {
    final raw = await _store.readCollection(moduleId, customBlocksCollection);
    final blocks = raw.map(ChallengeGoalBlock.fromJson).toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return blocks;
  }

  /// Saves a user-created reusable custom block to `'custom_blocks'`.
  Future<void> saveCustomBlock(ChallengeGoalBlock block) {
    return _store.upsertRecord(
      moduleId,
      customBlocksCollection,
      block.copyWith(isBuiltIn: false).toJson(),
    );
  }

  /// Deletes a reusable custom block by [id].
  Future<void> deleteCustomBlock(String id) {
    return _store.deleteRecord(moduleId, customBlocksCollection, id);
  }

  /// Clears all locally stored challenge data.
  Future<void> clearAllData() {
    return _store.clearModuleData(moduleId);
  }
}
