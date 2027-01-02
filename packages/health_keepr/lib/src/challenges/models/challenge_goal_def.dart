import '../../contracts/health_record_metadata.dart';

/// Supported daily rule types for a challenge goal.
enum ChallengeGoalType {
  /// Simple yes/no check-in (e.g., Skip breakfast, Zero snacks).
  boolean,

  /// Numeric target compared against [ChallengeGoalDef.targetValue]
  /// (e.g., 3000 ml water, 10 pages, ~1800 kcal).
  numeric,

  /// Free-text 1-line daily reflection/log note.
  note,
}

/// Which day cadence a goal applies to in an alternating Gym / Active Rest rhythm.
enum ChallengeGoalCadence {
  /// Applies every day of the challenge run.
  daily,

  /// Applies only on Gym Days.
  gymDay,

  /// Applies only on Active Rest Days.
  restDay,
}

/// Optional read-only local data source used to auto-fill a goal's value.
enum ChallengeAutofillSource {
  /// Always manual entry.
  none,

  /// Total calories logged today in `food_tracker` (`DailyNutritionSummary.totalKcal`).
  foodCalories,

  /// Total water logged today in `food_tracker` (`DailyHydrationSummary.totalWaterMl`).
  foodHydration,

  /// Whether at least one workout finished today in `open_gym`
  /// (`workouts` or `external_workouts`).
  openGymWorkout,
}

/// Formats a local calendar [DateTime] as `YYYY-MM-DD`.
String formatChallengeDateKey(DateTime date) {
  final local = date.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Parses a `YYYY-MM-DD` date key into a local midnight [DateTime], or `null`.
DateTime? parseChallengeDateKey(String key) {
  final parts = key.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// Versioned definition of a single daily goal within a challenge run or template.
///
/// Goals are never mutated destructively across historical logs: adding or
/// archiving a goal mid-run uses [effectiveFrom] and [archivedFrom] date keys
/// (`YYYY-MM-DD`) so past days are always evaluated against the rules active
/// on that day.
/// Normalizes a list of `"HH:mm"` strings (deduplicated, validated, sorted).
List<String> normalizeChallengeReminderTimes(Iterable<String> raw) {
  final valid = <String>{};
  for (final item in raw) {
    final parts = item.trim().split(':');
    if (parts.length != 2) continue;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) continue;
    valid.add(
      '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}',
    );
  }
  final list = valid.toList()..sort();
  return list;
}

class ChallengeGoalDef with HealthRecordMetadata {
  const ChallengeGoalDef({
    required this.id,
    required this.runId,
    required this.label,
    this.version = 1,
    this.category = 'General',
    this.type = ChallengeGoalType.boolean,
    this.targetValue,
    this.isUpperBound = false,
    this.unit,
    this.cadence = ChallengeGoalCadence.daily,
    this.autofillSource = ChallengeAutofillSource.none,
    this.reminderTimes = const <String>[],
    required this.effectiveFrom,
    this.archivedFrom,
    this.sortOrder = 0,
    required this.updatedAt,
    this.isSynced = false,
  });

  factory ChallengeGoalDef.fromJson(Map<String, dynamic> json) {
    final rawTimes = json['reminderTimes'];
    return ChallengeGoalDef(
      id: (json['id'] as String?) ?? HealthRecordMetadata.generateId(),
      runId: (json['runId'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      version: (json['version'] as num?)?.toInt() ?? 1,
      category: (json['category'] as String?) ?? 'General',
      type: ChallengeGoalType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => ChallengeGoalType.boolean,
      ),
      targetValue: (json['targetValue'] as num?)?.toDouble(),
      isUpperBound: (json['isUpperBound'] as bool?) ?? false,
      unit: json['unit'] as String?,
      cadence: ChallengeGoalCadence.values.firstWhere(
        (c) => c.name == json['cadence'],
        orElse: () => ChallengeGoalCadence.daily,
      ),
      autofillSource: ChallengeAutofillSource.values.firstWhere(
        (s) => s.name == json['autofillSource'],
        orElse: () => ChallengeAutofillSource.none,
      ),
      reminderTimes: rawTimes is List
          ? normalizeChallengeReminderTimes(rawTimes.map((e) => e.toString()))
          : const <String>[],
      effectiveFrom:
          (json['effectiveFrom'] as String?) ??
          formatChallengeDateKey(DateTime.now()),
      archivedFrom: json['archivedFrom'] as String?,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      updatedAt:
          (json['updatedAt'] as String?) ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: (json['isSynced'] as bool?) ?? false,
    );
  }

  @override
  final String id;
  final String runId;
  final String label;
  final int version;
  final String category;
  final ChallengeGoalType type;
  final double? targetValue;

  /// When `true` on a [ChallengeGoalType.numeric] goal (e.g., `<= 1800 kcal`),
  /// values `> 0 && <= targetValue` satisfy the goal.
  /// When `false` (default, e.g., `>= 3000 ml`, `>= 10 pages`), values
  /// `>= targetValue` satisfy the goal.
  final bool isUpperBound;

  final String? unit;
  final ChallengeGoalCadence cadence;
  final ChallengeAutofillSource autofillSource;

  /// Optional list of daily reminder times (`"HH:mm"`, sorted & deduplicated).
  /// Non-evaluative metadata: edited in-place without bumping [version].
  final List<String> reminderTimes;

  /// Inclusive local date key (`YYYY-MM-DD`) when this goal starts applying.
  final String effectiveFrom;

  /// Exclusive local date key (`YYYY-MM-DD`) when this goal stops applying.
  final String? archivedFrom;

  final int sortOrder;

  @override
  final String updatedAt;

  @override
  final bool isSynced;

  /// Whether this goal definition is active on [dateKey] (ignoring cadence).
  bool isActiveOn(String dateKey) {
    if (dateKey.compareTo(effectiveFrom) < 0) return false;
    final archived = archivedFrom;
    if (archived != null && dateKey.compareTo(archived) >= 0) return false;
    return true;
  }

  /// Whether this goal applies on [dateKey] given [isGymDay].
  bool appliesOn(String dateKey, {required bool isGymDay}) {
    if (!isActiveOn(dateKey)) return false;
    return switch (cadence) {
      ChallengeGoalCadence.daily => true,
      ChallengeGoalCadence.gymDay => isGymDay,
      ChallengeGoalCadence.restDay => !isGymDay,
    };
  }

  ChallengeGoalDef copyWith({
    String? id,
    String? runId,
    String? label,
    int? version,
    String? category,
    ChallengeGoalType? type,
    double? targetValue,
    bool? isUpperBound,
    String? unit,
    ChallengeGoalCadence? cadence,
    ChallengeAutofillSource? autofillSource,
    List<String>? reminderTimes,
    String? effectiveFrom,
    String? archivedFrom,
    bool clearArchivedFrom = false,
    int? sortOrder,
    String? updatedAt,
    bool? isSynced,
  }) {
    return ChallengeGoalDef(
      id: id ?? this.id,
      runId: runId ?? this.runId,
      label: label ?? this.label,
      version: version ?? this.version,
      category: category ?? this.category,
      type: type ?? this.type,
      targetValue: targetValue ?? this.targetValue,
      isUpperBound: isUpperBound ?? this.isUpperBound,
      unit: unit ?? this.unit,
      cadence: cadence ?? this.cadence,
      autofillSource: autofillSource ?? this.autofillSource,
      reminderTimes: reminderTimes != null
          ? normalizeChallengeReminderTimes(reminderTimes)
          : this.reminderTimes,
      effectiveFrom: effectiveFrom ?? this.effectiveFrom,
      archivedFrom: clearArchivedFrom
          ? null
          : (archivedFrom ?? this.archivedFrom),
      sortOrder: sortOrder ?? this.sortOrder,
      updatedAt: updatedAt ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: isSynced ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    'runId': runId,
    'label': label,
    'version': version,
    'category': category,
    'type': type.name,
    if (targetValue != null) 'targetValue': targetValue,
    if (isUpperBound) 'isUpperBound': true,
    if (unit != null) 'unit': unit,
    'cadence': cadence.name,
    'autofillSource': autofillSource.name,
    if (reminderTimes.isNotEmpty) 'reminderTimes': reminderTimes,
    'effectiveFrom': effectiveFrom,
    if (archivedFrom != null) 'archivedFrom': archivedFrom,
    'sortOrder': sortOrder,
  };
}
