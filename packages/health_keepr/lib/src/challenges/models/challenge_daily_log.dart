import '../../contracts/health_record_metadata.dart';
import 'challenge_goal_def.dart';

/// Origin of a single goal entry value inside a [ChallengeDailyLog].
enum ChallengeEntrySource { manual, autofill }

/// Immutable snapshot of a goal's rule/target stored inside a frozen
/// [ChallengeDailyLog] entry so historical completion stays deterministic even
/// if the user later adds a new version with a different target.
class ChallengeGoalTargetSnapshot {
  const ChallengeGoalTargetSnapshot({
    required this.type,
    this.targetValue,
    this.isUpperBound = false,
    this.unit,
  });

  factory ChallengeGoalTargetSnapshot.fromGoal(ChallengeGoalDef goal) {
    return ChallengeGoalTargetSnapshot(
      type: goal.type,
      targetValue: goal.targetValue,
      isUpperBound: goal.isUpperBound,
      unit: goal.unit,
    );
  }

  factory ChallengeGoalTargetSnapshot.fromJson(Map<String, dynamic> json) {
    return ChallengeGoalTargetSnapshot(
      type: ChallengeGoalType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => ChallengeGoalType.boolean,
      ),
      targetValue: (json['targetValue'] as num?)?.toDouble(),
      isUpperBound: (json['isUpperBound'] as bool?) ?? false,
      unit: json['unit'] as String?,
    );
  }

  final ChallengeGoalType type;
  final double? targetValue;
  final bool isUpperBound;
  final String? unit;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': type.name,
    if (targetValue != null) 'targetValue': targetValue,
    if (isUpperBound) 'isUpperBound': true,
    if (unit != null) 'unit': unit,
  };
}

/// Value recorded for one goal on one calendar date.
class ChallengeGoalEntry {
  const ChallengeGoalEntry({
    this.value,
    this.source = ChallengeEntrySource.manual,
    this.overridden = false,
    this.targetSnapshot,
  });

  factory ChallengeGoalEntry.fromJson(Map<String, dynamic> json) {
    final rawSnapshot = json['targetSnapshot'];
    return ChallengeGoalEntry(
      value: json['value'],
      source: ChallengeEntrySource.values.firstWhere(
        (s) => s.name == json['source'],
        orElse: () => ChallengeEntrySource.manual,
      ),
      overridden: (json['overridden'] as bool?) ?? false,
      targetSnapshot: rawSnapshot is Map
          ? ChallengeGoalTargetSnapshot.fromJson(
              Map<String, dynamic>.from(rawSnapshot),
            )
          : null,
    );
  }

  /// Typed value: `bool` for boolean goals, `num` for numeric goals,
  /// `String` for note goals.
  final Object? value;
  final ChallengeEntrySource source;

  /// `true` when the user explicitly overrode an auto-filled value for this day.
  final bool overridden;

  /// Frozen snapshot of the rule target that applied when this entry was frozen.
  final ChallengeGoalTargetSnapshot? targetSnapshot;

  bool get boolValue => value is bool ? value as bool : false;

  double? get numericValue {
    final v = value;
    if (v is num && v.isFinite) return v.toDouble();
    if (v is String) return double.tryParse(v.trim());
    return null;
  }

  String get textValue => value is String ? value as String : '';

  ChallengeGoalEntry copyWith({
    Object? value,
    ChallengeEntrySource? source,
    bool? overridden,
    ChallengeGoalTargetSnapshot? targetSnapshot,
  }) {
    return ChallengeGoalEntry(
      value: value ?? this.value,
      source: source ?? this.source,
      overridden: overridden ?? this.overridden,
      targetSnapshot: targetSnapshot ?? this.targetSnapshot,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'value': value,
    'source': source.name,
    if (overridden) 'overridden': true,
    if (targetSnapshot != null) 'targetSnapshot': targetSnapshot!.toJson(),
  };
}

/// Date-keyed (`YYYY-MM-DD`) daily check-in log for a single [ChallengeRun].
///
/// Record ID is deterministic: `${runId}__${dateKey}`.
class ChallengeDailyLog with HealthRecordMetadata {
  const ChallengeDailyLog({
    required this.id,
    required this.runId,
    required this.dateKey,
    this.entries = const <String, ChallengeGoalEntry>{},
    this.oneLineLog = '',
    this.isFrozen = false,
    this.evaluatedComplete = false,
    required this.updatedAt,
    this.isSynced = false,
  });

  /// Builds the deterministic storage record ID for ([runId], [dateKey]).
  static String recordIdFor(String runId, String dateKey) =>
      '${runId}__$dateKey';

  factory ChallengeDailyLog.fromJson(Map<String, dynamic> json) {
    final rawEntries =
        json['entries'] as Map<dynamic, dynamic>? ?? const <dynamic, dynamic>{};
    final parsedEntries = <String, ChallengeGoalEntry>{};
    rawEntries.forEach((key, value) {
      if (value is Map) {
        parsedEntries[key.toString()] = ChallengeGoalEntry.fromJson(
          Map<String, dynamic>.from(value),
        );
      }
    });
    final runId = (json['runId'] as String?) ?? '';
    final dateKey = (json['dateKey'] as String?) ?? '';
    return ChallengeDailyLog(
      id: (json['id'] as String?) ?? recordIdFor(runId, dateKey),
      runId: runId,
      dateKey: dateKey,
      entries: parsedEntries,
      oneLineLog: (json['oneLineLog'] as String?) ?? '',
      isFrozen: (json['isFrozen'] as bool?) ?? false,
      evaluatedComplete: (json['evaluatedComplete'] as bool?) ?? false,
      updatedAt:
          (json['updatedAt'] as String?) ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: (json['isSynced'] as bool?) ?? false,
    );
  }

  @override
  final String id;
  final String runId;
  final String dateKey;
  final Map<String, ChallengeGoalEntry> entries;
  final String oneLineLog;

  /// When `true`, auto-fill values and target snapshots are frozen as a
  /// historical snapshot and will no longer change when `food_tracker`,
  /// `open_gym`, or `goal_defs` mutate.
  final bool isFrozen;

  /// Cached result from [ChallengeEvaluator] at the time of last check-in/save.
  final bool evaluatedComplete;

  @override
  final String updatedAt;

  @override
  final bool isSynced;

  ChallengeDailyLog copyWith({
    Map<String, ChallengeGoalEntry>? entries,
    String? oneLineLog,
    bool? isFrozen,
    bool? evaluatedComplete,
    String? updatedAt,
    bool? isSynced,
  }) {
    return ChallengeDailyLog(
      id: id,
      runId: runId,
      dateKey: dateKey,
      entries: entries ?? this.entries,
      oneLineLog: oneLineLog ?? this.oneLineLog,
      isFrozen: isFrozen ?? this.isFrozen,
      evaluatedComplete: evaluatedComplete ?? this.evaluatedComplete,
      updatedAt: updatedAt ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: isSynced ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    'runId': runId,
    'dateKey': dateKey,
    'entries': entries.map((k, v) => MapEntry(k, v.toJson())),
    if (oneLineLog.isNotEmpty) 'oneLineLog': oneLineLog,
    if (isFrozen) 'isFrozen': true,
    if (evaluatedComplete) 'evaluatedComplete': true,
  };
}
