import '../../contracts/health_record_metadata.dart';
import 'challenge_goal_def.dart';

/// A reusable blueprint for spawning one or more concurrent/repeatable
/// challenge runs.
class ChallengeTemplate with HealthRecordMetadata {
  const ChallengeTemplate({
    required this.id,
    required this.title,
    this.description = '',
    this.durationDays = 75,
    this.defaultGoalSpecs = const <ChallengeGoalSpec>[],
    required this.updatedAt,
    this.isSynced = false,
  });

  static const String default75DayTemplateId = 'template_75_custom_v1';

  factory ChallengeTemplate.fromJson(Map<String, dynamic> json) {
    final rawSpecs =
        json['defaultGoalSpecs'] as List<dynamic>? ?? const <dynamic>[];
    return ChallengeTemplate(
      id: (json['id'] as String?) ?? HealthRecordMetadata.generateId(),
      title: (json['title'] as String?) ?? '75-Day Challenge',
      description: (json['description'] as String?) ?? '',
      durationDays: (json['durationDays'] as num?)?.toInt() ?? 75,
      defaultGoalSpecs: rawSpecs
          .whereType<Map>()
          .map((m) => ChallengeGoalSpec.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      updatedAt:
          (json['updatedAt'] as String?) ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: (json['isSynced'] as bool?) ?? false,
    );
  }

  /// Built-in 75-day custom challenge blueprint matching the core daily rules
  /// (no daily photos).
  factory ChallengeTemplate.default75Day() {
    return ChallengeTemplate(
      id: default75DayTemplateId,
      title: '75-Day Custom Challenge',
      description:
          'Nutrition target, alternating PPL gym cadence, daily outdoor walk, '
          '3L water, 10 coding pages, and a 1-line daily log.',
      durationDays: 75,
      defaultGoalSpecs: const <ChallengeGoalSpec>[
        ChallengeGoalSpec(
          label: 'Calorie target (~1,800 kcal)',
          category: 'Nutrition',
          type: ChallengeGoalType.numeric,
          targetValue: 1800,
          isUpperBound: true,
          unit: 'kcal',
          autofillSource: ChallengeAutofillSource.foodCalories,
          sortOrder: 0,
        ),
        ChallengeGoalSpec(
          label: 'Skip breakfast',
          category: 'Nutrition',
          type: ChallengeGoalType.boolean,
          sortOrder: 1,
        ),
        ChallengeGoalSpec(
          label: 'Meal-prep lunch anchor',
          category: 'Nutrition',
          type: ChallengeGoalType.boolean,
          sortOrder: 2,
        ),
        ChallengeGoalSpec(
          label: 'Mindful dinner',
          category: 'Nutrition',
          type: ChallengeGoalType.boolean,
          sortOrder: 3,
        ),
        ChallengeGoalSpec(
          label: 'Zero snacks',
          category: 'Nutrition',
          type: ChallengeGoalType.boolean,
          sortOrder: 4,
        ),
        ChallengeGoalSpec(
          label: 'Zero alcohol',
          category: 'Nutrition',
          type: ChallengeGoalType.boolean,
          sortOrder: 5,
        ),
        ChallengeGoalSpec(
          label: 'Gym session (PPL)',
          category: 'Movement',
          type: ChallengeGoalType.boolean,
          cadence: ChallengeGoalCadence.gymDay,
          autofillSource: ChallengeAutofillSource.openGymWorkout,
          sortOrder: 6,
        ),
        ChallengeGoalSpec(
          label: 'Outdoor block (30–45 min walk/ride)',
          category: 'Movement',
          type: ChallengeGoalType.boolean,
          cadence: ChallengeGoalCadence.daily,
          sortOrder: 7,
        ),
        ChallengeGoalSpec(
          label: 'Plain water (3L)',
          category: 'Hydration',
          type: ChallengeGoalType.numeric,
          targetValue: 3000,
          unit: 'ml',
          autofillSource: ChallengeAutofillSource.foodHydration,
          sortOrder: 8,
        ),
        ChallengeGoalSpec(
          label: 'Read coding book (10 pages)',
          category: 'Reading',
          type: ChallengeGoalType.numeric,
          targetValue: 10,
          unit: 'pages',
          sortOrder: 9,
        ),
        ChallengeGoalSpec(
          label: '1-line daily log',
          category: 'Check-in',
          type: ChallengeGoalType.note,
          sortOrder: 10,
        ),
      ],
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );
  }

  @override
  final String id;
  final String title;
  final String description;
  final int durationDays;
  final List<ChallengeGoalSpec> defaultGoalSpecs;

  @override
  final String updatedAt;

  @override
  final bool isSynced;

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    'title': title,
    'description': description,
    'durationDays': durationDays,
    'defaultGoalSpecs': defaultGoalSpecs.map((s) => s.toJson()).toList(),
  };
}

/// Template-level goal spec instantiated into concrete [ChallengeGoalDef]
/// records when a run is created.
class ChallengeGoalSpec {
  const ChallengeGoalSpec({
    required this.label,
    this.category = 'General',
    this.type = ChallengeGoalType.boolean,
    this.targetValue,
    this.isUpperBound = false,
    this.unit,
    this.cadence = ChallengeGoalCadence.daily,
    this.autofillSource = ChallengeAutofillSource.none,
    this.reminderTimes = const <String>[],
    this.sortOrder = 0,
  });

  factory ChallengeGoalSpec.fromJson(Map<String, dynamic> json) {
    final rawTimes = json['reminderTimes'];
    return ChallengeGoalSpec(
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
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }

  final String label;
  final String category;
  final ChallengeGoalType type;
  final double? targetValue;
  final bool isUpperBound;
  final String? unit;
  final ChallengeGoalCadence cadence;
  final ChallengeAutofillSource autofillSource;
  final List<String> reminderTimes;
  final int sortOrder;

  ChallengeGoalDef toGoalDef({
    required String runId,
    required String effectiveFrom,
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

  Map<String, dynamic> toJson() => <String, dynamic>{
    'label': label,
    'category': category,
    'type': type.name,
    if (targetValue != null) 'targetValue': targetValue,
    if (isUpperBound) 'isUpperBound': true,
    if (unit != null) 'unit': unit,
    'cadence': cadence.name,
    'autofillSource': autofillSource.name,
    if (reminderTimes.isNotEmpty) 'reminderTimes': reminderTimes,
    'sortOrder': sortOrder,
  };
}
