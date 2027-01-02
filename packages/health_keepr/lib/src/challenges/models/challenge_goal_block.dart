import '../../contracts/health_record_metadata.dart';
import 'challenge_goal_def.dart';
import 'challenge_template.dart';

/// A reusable achievement/goal block shown in the Challenge Builder library.
///
/// Built-in presets are defined in [builtInPresets]. User-created custom blocks
/// are persisted under `moduleId = 'challenges'`, collection `'custom_blocks'`.
class ChallengeGoalBlock with HealthRecordMetadata {
  const ChallengeGoalBlock({
    required this.id,
    required this.label,
    this.category = 'General',
    this.type = ChallengeGoalType.boolean,
    this.targetValue,
    this.isUpperBound = false,
    this.unit,
    this.cadence = ChallengeGoalCadence.daily,
    this.autofillSource = ChallengeAutofillSource.none,
    this.reminderTimes = const <String>[],
    this.isBuiltIn = false,
    required this.updatedAt,
    this.isSynced = false,
  });

  factory ChallengeGoalBlock.fromJson(Map<String, dynamic> json) {
    final rawTimes = json['reminderTimes'];
    return ChallengeGoalBlock(
      id: (json['id'] as String?) ?? HealthRecordMetadata.generateId(),
      label: (json['label'] as String?) ?? '',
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
      isBuiltIn: json['isBuiltIn'] == true,
      updatedAt:
          (json['updatedAt'] as String?) ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: (json['isSynced'] as bool?) ?? false,
    );
  }

  /// Curated built-in goal/achievement blocks available in every builder.
  static List<ChallengeGoalBlock> builtInPresets() {
    const ts = '2027-01-01T00:00:00Z';
    return const <ChallengeGoalBlock>[
      ChallengeGoalBlock(
        id: 'preset_kcal_1800',
        label: 'Calorie target (~1,800 kcal)',
        category: 'Nutrition',
        type: ChallengeGoalType.numeric,
        targetValue: 1800,
        isUpperBound: true,
        unit: 'kcal',
        autofillSource: ChallengeAutofillSource.foodCalories,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_skip_breakfast',
        label: 'Skip breakfast',
        category: 'Nutrition',
        type: ChallengeGoalType.boolean,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_meal_prep_lunch',
        label: 'Meal-prep lunch anchor',
        category: 'Nutrition',
        type: ChallengeGoalType.boolean,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_mindful_dinner',
        label: 'Mindful dinner',
        category: 'Nutrition',
        type: ChallengeGoalType.boolean,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_zero_snacks',
        label: 'Zero snacks',
        category: 'Nutrition',
        type: ChallengeGoalType.boolean,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_zero_alcohol',
        label: 'Zero alcohol',
        category: 'Nutrition',
        type: ChallengeGoalType.boolean,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_gym_ppl',
        label: 'Gym session (PPL)',
        category: 'Movement',
        type: ChallengeGoalType.boolean,
        cadence: ChallengeGoalCadence.gymDay,
        autofillSource: ChallengeAutofillSource.openGymWorkout,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_outdoor_block',
        label: 'Outdoor block (30–45 min walk/ride)',
        category: 'Movement',
        type: ChallengeGoalType.boolean,
        cadence: ChallengeGoalCadence.daily,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_water_3l',
        label: 'Plain water (3L)',
        category: 'Hydration',
        type: ChallengeGoalType.numeric,
        targetValue: 3000,
        unit: 'ml',
        autofillSource: ChallengeAutofillSource.foodHydration,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_read_coding',
        label: 'Read coding book (10 pages)',
        category: 'Reading',
        type: ChallengeGoalType.numeric,
        targetValue: 10,
        unit: 'pages',
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_daily_log',
        label: '1-line daily log',
        category: 'Check-in',
        type: ChallengeGoalType.note,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_mobility_rest',
        label: 'Mobility / stretching (15 min)',
        category: 'Movement',
        type: ChallengeGoalType.boolean,
        cadence: ChallengeGoalCadence.restDay,
        isBuiltIn: true,
        updatedAt: ts,
      ),
      ChallengeGoalBlock(
        id: 'preset_sleep_8h',
        label: 'In bed for 8h sleep',
        category: 'Recovery',
        type: ChallengeGoalType.boolean,
        isBuiltIn: true,
        updatedAt: ts,
      ),
    ];
  }

  @override
  final String id;
  final String label;
  final String category;
  final ChallengeGoalType type;
  final double? targetValue;
  final bool isUpperBound;
  final String? unit;
  final ChallengeGoalCadence cadence;
  final ChallengeAutofillSource autofillSource;
  final List<String> reminderTimes;
  final bool isBuiltIn;

  @override
  final String updatedAt;

  @override
  final bool isSynced;

  ChallengeGoalSpec toGoalSpec({required int sortOrder}) {
    return ChallengeGoalSpec(
      label: label,
      category: category,
      type: type,
      targetValue: targetValue,
      isUpperBound: isUpperBound,
      unit: unit,
      cadence: cadence,
      autofillSource: autofillSource,
      reminderTimes: reminderTimes,
      sortOrder: sortOrder,
    );
  }

  ChallengeGoalDef toGoalDef({
    required String runId,
    required String effectiveFrom,
    required int sortOrder,
  }) {
    return ChallengeGoalDef(
      id: HealthRecordMetadata.generateId(),
      runId: runId,
      label: label,
      category: category,
      type: type,
      targetValue: targetValue,
      isUpperBound: isUpperBound,
      unit: unit,
      cadence: cadence,
      autofillSource: autofillSource,
      reminderTimes: reminderTimes,
      effectiveFrom: effectiveFrom,
      sortOrder: sortOrder,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );
  }

  ChallengeGoalBlock copyWith({
    String? id,
    String? label,
    String? category,
    ChallengeGoalType? type,
    double? targetValue,
    bool clearTargetValue = false,
    bool? isUpperBound,
    String? unit,
    bool clearUnit = false,
    ChallengeGoalCadence? cadence,
    ChallengeAutofillSource? autofillSource,
    List<String>? reminderTimes,
    bool? isBuiltIn,
    String? updatedAt,
    bool? isSynced,
  }) {
    return ChallengeGoalBlock(
      id: id ?? this.id,
      label: label ?? this.label,
      category: category ?? this.category,
      type: type ?? this.type,
      targetValue: clearTargetValue ? null : (targetValue ?? this.targetValue),
      isUpperBound: isUpperBound ?? this.isUpperBound,
      unit: clearUnit ? null : (unit ?? this.unit),
      cadence: cadence ?? this.cadence,
      autofillSource: autofillSource ?? this.autofillSource,
      reminderTimes: reminderTimes != null
          ? normalizeChallengeReminderTimes(reminderTimes)
          : this.reminderTimes,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      updatedAt: updatedAt ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: isSynced ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    'label': label,
    'category': category,
    'type': type.name,
    if (targetValue != null) 'targetValue': targetValue,
    if (isUpperBound) 'isUpperBound': true,
    if (unit != null) 'unit': unit,
    'cadence': cadence.name,
    'autofillSource': autofillSource.name,
    if (reminderTimes.isNotEmpty) 'reminderTimes': reminderTimes,
    if (isBuiltIn) 'isBuiltIn': true,
  };
}
