import 'package:health_keepr/health_keepr.dart';

/// Optional self-hosted openGym server connection configuration.
///
/// OpenGym runs 100% offline by default; this config is only populated when
/// the user explicitly pairs or logs into a self-hosted server in Settings.
class ServerConnectionConfig with HealthRecordMetadata {
  const ServerConnectionConfig({
    this.id = 'default_server_connection',
    required this.serverUrl,
    this.authToken,
    this.cfAccessClientId,
    this.cfAccessClientSecret,
    this.lastSyncedAt,
    this.autoSync = false,
    required this.updatedAt,
    this.isSynced = false,
  });

  factory ServerConnectionConfig.fromJson(Map<String, dynamic> json) {
    return ServerConnectionConfig(
      id: (json['id'] as String?) ?? 'default_server_connection',
      serverUrl: (json['serverUrl'] as String?) ?? '',
      authToken: json['authToken'] as String?,
      cfAccessClientId: json['cfAccessClientId'] as String?,
      cfAccessClientSecret: json['cfAccessClientSecret'] as String?,
      lastSyncedAt: json['lastSyncedAt'] as String?,
      autoSync: (json['autoSync'] as bool?) ?? false,
      updatedAt:
          (json['updatedAt'] as String?) ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: (json['isSynced'] as bool?) ?? false,
    );
  }

  @override
  final String id;
  final String serverUrl;
  final String? authToken;
  final String? cfAccessClientId;
  final String? cfAccessClientSecret;
  final String? lastSyncedAt;
  final bool autoSync;
  @override
  final String updatedAt;
  @override
  final bool isSynced;

  bool get isConnected =>
      serverUrl.isNotEmpty && (authToken?.isNotEmpty ?? false);

  ServerConnectionConfig copyWith({
    String? serverUrl,
    String? authToken,
    String? cfAccessClientId,
    String? cfAccessClientSecret,
    String? lastSyncedAt,
    bool? autoSync,
  }) {
    return ServerConnectionConfig(
      id: id,
      serverUrl: serverUrl ?? this.serverUrl,
      authToken: authToken ?? this.authToken,
      cfAccessClientId: cfAccessClientId ?? this.cfAccessClientId,
      cfAccessClientSecret: cfAccessClientSecret ?? this.cfAccessClientSecret,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      autoSync: autoSync ?? this.autoSync,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
      isSynced: false,
    );
  }

  Map<String, dynamic> toJson({bool includeSecrets = true}) =>
      <String, dynamic>{
        ...metadataToJson(),
        'serverUrl': serverUrl,
        if (includeSecrets && authToken != null) 'authToken': authToken,
        if (cfAccessClientId != null) 'cfAccessClientId': cfAccessClientId,
        if (includeSecrets && cfAccessClientSecret != null)
          'cfAccessClientSecret': cfAccessClientSecret,
        if (lastSyncedAt != null) 'lastSyncedAt': lastSyncedAt,
        'autoSync': autoSync,
      };
}

/// Local user preferences for OpenGym.
class OpenGymPreferences with HealthRecordMetadata {
  static const Map<String, List<int>> defaultWeeklyMuscleRanges =
      <String, List<int>>{
        'chest': <int>[10, 20],
        'back': <int>[10, 20],
        'shoulders': <int>[8, 18],
        'biceps': <int>[6, 14],
        'triceps': <int>[6, 14],
        'forearms': <int>[4, 10],
        'quads': <int>[10, 20],
        'hamstrings': <int>[8, 16],
        'glutes': <int>[8, 16],
        'calves': <int>[6, 14],
        'abs': <int>[6, 16],
        'traps': <int>[4, 12],
        'lower_back': <int>[4, 10],
      };

  static const Map<String, bool> defaultModules = <String, bool>{
    'warmup_sets': true,
    'rest_timer': true,
    'progression': true,
    'personal_records': true,
    'body_tracking': true,
    'measurements': true,
    'progress_photos': true,
    'skill_ladders': true,
    'plate_calculator': true,
    'structural_balance': true,
    'fatigue_recovery': true,
    'health_connect': true,
  };

  const OpenGymPreferences({
    this.id = 'default_preferences',
    this.usePounds = false,
    this.oneRmFormula = 'epley',
    this.defaultRestSeconds = 90,
    this.barWeightKg = 20.0,
    this.goalWeightKg,
    this.trainingMode = 'fixed_week',
    this.rotationIndex = 0,
    this.soundEnabled = true,
    this.hapticsEnabled = true,
    this.prSoundEnabled = true,
    this.restSound = 'chime',
    this.flashScreen = false,
    this.keepScreenAwake = true,
    this.workoutLayout = 'cards',
    this.effortMode = 'rir',
    this.swipeActionsEnabled = true,
    this.exerciseAnimationSize = 'full',
    this.rotationSequence = const <String>[],
    this.rotationCompletedIndices = const <int>[],
    this.weeklySchedule = const <int, List<String>>{},
    this.weeklyTrainSeparately = const <int, bool>{},
    this.dayOverrides = const <String, String>{},
    this.folderOpenState = const <String, bool>{},
    this.favoriteExerciseIds = const <String>[],
    this.weekStartsOn = 1,
    this.countWarmupsInVolume = false,
    this.countBodyweightInLifts = false,
    this.restBetweenWarmups = 45,
    this.restBeforeNextExercise = 90,
    this.restPauseSeconds = 15,
    this.rateWarmupsToo = false,
    this.compareSetsWithLastTime = true,
    this.recordTrophies = true,
    this.cheerOnRecord = true,
    this.howCloseToRecord = true,
    this.collapseCompleted = false,
    this.skipCompleted = false,
    this.nextExerciseWhenRestEnds = false,
    this.deloadWeeks = 6,
    this.suggestDeload = true,
    this.keepTimingAfterTarget = true,
    this.timedHoldsAutoStart = false,
    this.weightDecimals = 1,
    this.speedUnit = 'km/h',
    this.dailyWeighInValue,
    this.aboutYouSex,
    this.aboutYouBirthYear,
    this.weeklyMuscleRanges = defaultWeeklyMuscleRanges,
    this.equipmentProfiles = const <Map<String, dynamic>>[],
    this.ownedPlates = const <double>[25, 20, 15, 10, 5, 2.5, 1.25],
    this.ownedDumbbells = const <double>[],
    this.barWeights = const <double>[20.0, 15.0, 10.0],
    this.resistanceBands = const <String>[],
    this.benchType = 'adjustable',
    this.modules = defaultModules,
    this.customSkillLadders = const <Map<String, dynamic>>[],
    this.skillLadderRungs = const <String, int>{},
    this.streakFreezes = const <String>[],
    this.sickTravelWeeks = const <String>[],
    this.liveWidgetConfig = const <String, dynamic>{},
    required this.updatedAt,
    this.isSynced = false,
  });

  factory OpenGymPreferences.fromJson(Map<String, dynamic> json) {
    final rawSeq =
        json['rotationSequence'] as List<dynamic>? ?? const <dynamic>[];
    final rawCompleted =
        json['rotationCompletedIndices'] as List<dynamic>? ?? const <dynamic>[];
    final rawWeekly =
        json['weeklySchedule'] as Map? ?? const <String, dynamic>{};
    final parsedWeekly = <int, List<String>>{};
    for (final entry in rawWeekly.entries) {
      final day = int.tryParse(entry.key.toString());
      if (day != null && entry.value is List) {
        parsedWeekly[day] = (entry.value as List<dynamic>)
            .whereType<String>()
            .toList();
      }
    }
    final rawApart =
        json['weeklyTrainSeparately'] as Map? ?? const <String, dynamic>{};
    final parsedApart = <int, bool>{};
    for (final entry in rawApart.entries) {
      final day = int.tryParse(entry.key.toString());
      if (day != null && entry.value is bool) {
        parsedApart[day] = entry.value as bool;
      }
    }
    final rawOverrides =
        json['dayOverrides'] as Map? ?? const <String, dynamic>{};
    final parsedOverrides = <String, String>{
      for (final e in rawOverrides.entries)
        if (e.value is String) e.key.toString(): e.value as String,
    };
    final rawFolders =
        json['folderOpenState'] as Map? ?? const <String, dynamic>{};
    final parsedFolders = <String, bool>{
      for (final e in rawFolders.entries)
        if (e.value is bool) e.key.toString(): e.value as bool,
    };
    final rawFavEx =
        json['favoriteExerciseIds'] as List<dynamic>? ?? const <dynamic>[];

    final rawMuscleRanges = json['weeklyMuscleRanges'] as Map?;
    final parsedMuscleRanges = Map<String, List<int>>.from(
      defaultWeeklyMuscleRanges.map(
        (k, v) => MapEntry<String, List<int>>(k, List<int>.from(v)),
      ),
    );
    if (rawMuscleRanges != null) {
      for (final entry in rawMuscleRanges.entries) {
        if (entry.value is List) {
          final nums = (entry.value as List<dynamic>)
              .whereType<num>()
              .map((n) => n.toInt())
              .toList();
          if (nums.length >= 2) {
            parsedMuscleRanges[entry.key.toString()] = <int>[nums[0], nums[1]];
          }
        }
      }
    }

    final rawModules = json['modules'] as Map?;
    final parsedModules = Map<String, bool>.from(defaultModules);
    if (rawModules != null) {
      for (final entry in rawModules.entries) {
        if (entry.value is bool) {
          parsedModules[entry.key.toString()] = entry.value as bool;
        }
      }
    }

    final rawRungs = json['skillLadderRungs'] as Map?;
    final parsedRungs = <String, int>{
      if (rawRungs != null)
        for (final e in rawRungs.entries)
          if (e.value is num) e.key.toString(): (e.value as num).toInt(),
    };

    return OpenGymPreferences(
      id: (json['id'] as String?) ?? 'default_preferences',
      usePounds: (json['usePounds'] as bool?) ?? false,
      oneRmFormula: (json['oneRmFormula'] as String?) ?? 'epley',
      defaultRestSeconds: (json['defaultRestSeconds'] as num?)?.toInt() ?? 90,
      barWeightKg: (json['barWeightKg'] as num?)?.toDouble() ?? 20.0,
      goalWeightKg: (json['goalWeightKg'] as num?)?.toDouble(),
      trainingMode: (json['trainingMode'] as String?) ?? 'fixed_week',
      rotationIndex: (json['rotationIndex'] as num?)?.toInt() ?? 0,
      soundEnabled: (json['soundEnabled'] as bool?) ?? true,
      hapticsEnabled: (json['hapticsEnabled'] as bool?) ?? true,
      prSoundEnabled: (json['prSoundEnabled'] as bool?) ?? true,
      restSound: (json['restSound'] as String?) ?? 'chime',
      flashScreen: (json['flashScreen'] as bool?) ?? false,
      keepScreenAwake: (json['keepScreenAwake'] as bool?) ?? true,
      workoutLayout: (json['workoutLayout'] as String?) ?? 'cards',
      effortMode: (json['effortMode'] as String?) ?? 'rir',
      swipeActionsEnabled: (json['swipeActionsEnabled'] as bool?) ?? true,
      exerciseAnimationSize:
          (json['exerciseAnimationSize'] as String?) ?? 'full',
      rotationSequence: rawSeq.whereType<String>().toList(),
      rotationCompletedIndices: rawCompleted
          .whereType<num>()
          .map((e) => e.toInt())
          .toList(),
      weeklySchedule: parsedWeekly,
      weeklyTrainSeparately: parsedApart,
      dayOverrides: parsedOverrides,
      folderOpenState: parsedFolders,
      favoriteExerciseIds: rawFavEx.whereType<String>().toList(),
      weekStartsOn: (json['weekStartsOn'] as num?)?.toInt() ?? 1,
      countWarmupsInVolume: (json['countWarmupsInVolume'] as bool?) ?? false,
      countBodyweightInLifts:
          (json['countBodyweightInLifts'] as bool?) ?? false,
      restBetweenWarmups: (json['restBetweenWarmups'] as num?)?.toInt() ?? 45,
      restBeforeNextExercise:
          (json['restBeforeNextExercise'] as num?)?.toInt() ?? 90,
      restPauseSeconds: (json['restPauseSeconds'] as num?)?.toInt() ?? 15,
      rateWarmupsToo: (json['rateWarmupsToo'] as bool?) ?? false,
      compareSetsWithLastTime:
          (json['compareSetsWithLastTime'] as bool?) ?? true,
      recordTrophies: (json['recordTrophies'] as bool?) ?? true,
      cheerOnRecord: (json['cheerOnRecord'] as bool?) ?? true,
      howCloseToRecord: (json['howCloseToRecord'] as bool?) ?? true,
      collapseCompleted: (json['collapseCompleted'] as bool?) ?? false,
      skipCompleted: (json['skipCompleted'] as bool?) ?? false,
      nextExerciseWhenRestEnds:
          (json['nextExerciseWhenRestEnds'] as bool?) ?? false,
      deloadWeeks: (json['deloadWeeks'] as num?)?.toInt() ?? 6,
      suggestDeload: (json['suggestDeload'] as bool?) ?? true,
      keepTimingAfterTarget: (json['keepTimingAfterTarget'] as bool?) ?? true,
      timedHoldsAutoStart: (json['timedHoldsAutoStart'] as bool?) ?? false,
      weightDecimals: (json['weightDecimals'] as num?)?.toInt() ?? 1,
      speedUnit: (json['speedUnit'] as String?) ?? 'km/h',
      dailyWeighInValue: (json['dailyWeighInValue'] as num?)?.toDouble(),
      aboutYouSex: json['aboutYouSex'] as String?,
      aboutYouBirthYear: (json['aboutYouBirthYear'] as num?)?.toInt(),
      weeklyMuscleRanges: parsedMuscleRanges,
      equipmentProfiles:
          (json['equipmentProfiles'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          const <Map<String, dynamic>>[],
      ownedPlates:
          (json['ownedPlates'] as List<dynamic>?)
              ?.whereType<num>()
              .map((e) => e.toDouble())
              .toList() ??
          const <double>[25, 20, 15, 10, 5, 2.5, 1.25],
      ownedDumbbells:
          (json['ownedDumbbells'] as List<dynamic>?)
              ?.whereType<num>()
              .map((e) => e.toDouble())
              .toList() ??
          const <double>[],
      barWeights:
          (json['barWeights'] as List<dynamic>?)
              ?.whereType<num>()
              .map((e) => e.toDouble())
              .toList() ??
          const <double>[20.0, 15.0, 10.0],
      resistanceBands:
          (json['resistanceBands'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const <String>[],
      benchType: (json['benchType'] as String?) ?? 'adjustable',
      modules: parsedModules,
      customSkillLadders:
          (json['customSkillLadders'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          const <Map<String, dynamic>>[],
      skillLadderRungs: parsedRungs,
      streakFreezes:
          (json['streakFreezes'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const <String>[],
      sickTravelWeeks:
          (json['sickTravelWeeks'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const <String>[],
      liveWidgetConfig: json['liveWidgetConfig'] is Map
          ? Map<String, dynamic>.from(json['liveWidgetConfig'] as Map)
          : const <String, dynamic>{},
      updatedAt:
          (json['updatedAt'] as String?) ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: (json['isSynced'] as bool?) ?? false,
    );
  }

  @override
  final String id;
  final bool usePounds;
  final String oneRmFormula;
  final int defaultRestSeconds;
  final double barWeightKg;
  final double? goalWeightKg;
  final String trainingMode;
  final int rotationIndex;
  final bool soundEnabled;
  final bool hapticsEnabled;
  final bool prSoundEnabled;
  final String restSound;
  final bool flashScreen;
  final bool keepScreenAwake;
  final String workoutLayout;
  final String effortMode;
  final bool swipeActionsEnabled;
  final String exerciseAnimationSize;
  final List<String> rotationSequence;
  final List<int> rotationCompletedIndices;
  final Map<int, List<String>> weeklySchedule;
  final Map<int, bool> weeklyTrainSeparately;
  final Map<String, String> dayOverrides;
  final Map<String, bool> folderOpenState;
  final List<String> favoriteExerciseIds;
  final int weekStartsOn;
  final bool countWarmupsInVolume;
  final bool countBodyweightInLifts;
  final int restBetweenWarmups;
  final int restBeforeNextExercise;
  final int restPauseSeconds;
  final bool rateWarmupsToo;
  final bool compareSetsWithLastTime;
  final bool recordTrophies;
  final bool cheerOnRecord;
  final bool howCloseToRecord;
  final bool collapseCompleted;
  final bool skipCompleted;
  final bool nextExerciseWhenRestEnds;
  final int deloadWeeks;
  final bool suggestDeload;
  final bool keepTimingAfterTarget;
  final bool timedHoldsAutoStart;
  final int weightDecimals;
  final String speedUnit;
  final double? dailyWeighInValue;
  final String? aboutYouSex;
  final int? aboutYouBirthYear;
  final Map<String, List<int>> weeklyMuscleRanges;
  final List<Map<String, dynamic>> equipmentProfiles;
  final List<double> ownedPlates;
  final List<double> ownedDumbbells;
  final List<double> barWeights;
  final List<String> resistanceBands;
  final String benchType;
  final Map<String, bool> modules;
  final List<Map<String, dynamic>> customSkillLadders;
  final Map<String, int> skillLadderRungs;
  final List<String> streakFreezes;
  final List<String> sickTravelWeeks;
  final Map<String, dynamic> liveWidgetConfig;
  @override
  final String updatedAt;
  @override
  final bool isSynced;

  String get weightUnit => usePounds ? 'lb' : 'kg';

  OpenGymPreferences copyWith({
    bool? usePounds,
    String? oneRmFormula,
    int? defaultRestSeconds,
    double? barWeightKg,
    double? goalWeightKg,
    String? trainingMode,
    int? rotationIndex,
    bool? soundEnabled,
    bool? hapticsEnabled,
    bool? prSoundEnabled,
    String? restSound,
    bool? flashScreen,
    bool? keepScreenAwake,
    String? workoutLayout,
    String? effortMode,
    bool? swipeActionsEnabled,
    String? exerciseAnimationSize,
    List<String>? rotationSequence,
    List<int>? rotationCompletedIndices,
    Map<int, List<String>>? weeklySchedule,
    Map<int, bool>? weeklyTrainSeparately,
    Map<String, String>? dayOverrides,
    Map<String, bool>? folderOpenState,
    List<String>? favoriteExerciseIds,
    int? weekStartsOn,
    bool? countWarmupsInVolume,
    bool? countBodyweightInLifts,
    int? restBetweenWarmups,
    int? restBeforeNextExercise,
    int? restPauseSeconds,
    bool? rateWarmupsToo,
    bool? compareSetsWithLastTime,
    bool? recordTrophies,
    bool? cheerOnRecord,
    bool? howCloseToRecord,
    bool? collapseCompleted,
    bool? skipCompleted,
    bool? nextExerciseWhenRestEnds,
    int? deloadWeeks,
    bool? suggestDeload,
    bool? keepTimingAfterTarget,
    bool? timedHoldsAutoStart,
    int? weightDecimals,
    String? speedUnit,
    double? dailyWeighInValue,
    String? aboutYouSex,
    int? aboutYouBirthYear,
    Map<String, List<int>>? weeklyMuscleRanges,
    List<Map<String, dynamic>>? equipmentProfiles,
    List<double>? ownedPlates,
    List<double>? ownedDumbbells,
    List<double>? barWeights,
    List<String>? resistanceBands,
    String? benchType,
    Map<String, bool>? modules,
    List<Map<String, dynamic>>? customSkillLadders,
    Map<String, int>? skillLadderRungs,
    List<String>? streakFreezes,
    List<String>? sickTravelWeeks,
    Map<String, dynamic>? liveWidgetConfig,
  }) {
    return OpenGymPreferences(
      id: id,
      usePounds: usePounds ?? this.usePounds,
      oneRmFormula: oneRmFormula ?? this.oneRmFormula,
      defaultRestSeconds: defaultRestSeconds ?? this.defaultRestSeconds,
      barWeightKg: barWeightKg ?? this.barWeightKg,
      goalWeightKg: goalWeightKg ?? this.goalWeightKg,
      trainingMode: trainingMode ?? this.trainingMode,
      rotationIndex: rotationIndex ?? this.rotationIndex,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      prSoundEnabled: prSoundEnabled ?? this.prSoundEnabled,
      restSound: restSound ?? this.restSound,
      flashScreen: flashScreen ?? this.flashScreen,
      keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
      workoutLayout: workoutLayout ?? this.workoutLayout,
      effortMode: effortMode ?? this.effortMode,
      swipeActionsEnabled: swipeActionsEnabled ?? this.swipeActionsEnabled,
      exerciseAnimationSize:
          exerciseAnimationSize ?? this.exerciseAnimationSize,
      rotationSequence: rotationSequence ?? this.rotationSequence,
      rotationCompletedIndices:
          rotationCompletedIndices ?? this.rotationCompletedIndices,
      weeklySchedule: weeklySchedule ?? this.weeklySchedule,
      weeklyTrainSeparately:
          weeklyTrainSeparately ?? this.weeklyTrainSeparately,
      dayOverrides: dayOverrides ?? this.dayOverrides,
      folderOpenState: folderOpenState ?? this.folderOpenState,
      favoriteExerciseIds: favoriteExerciseIds ?? this.favoriteExerciseIds,
      weekStartsOn: weekStartsOn ?? this.weekStartsOn,
      countWarmupsInVolume: countWarmupsInVolume ?? this.countWarmupsInVolume,
      countBodyweightInLifts:
          countBodyweightInLifts ?? this.countBodyweightInLifts,
      restBetweenWarmups: restBetweenWarmups ?? this.restBetweenWarmups,
      restBeforeNextExercise:
          restBeforeNextExercise ?? this.restBeforeNextExercise,
      restPauseSeconds: restPauseSeconds ?? this.restPauseSeconds,
      rateWarmupsToo: rateWarmupsToo ?? this.rateWarmupsToo,
      compareSetsWithLastTime:
          compareSetsWithLastTime ?? this.compareSetsWithLastTime,
      recordTrophies: recordTrophies ?? this.recordTrophies,
      cheerOnRecord: cheerOnRecord ?? this.cheerOnRecord,
      howCloseToRecord: howCloseToRecord ?? this.howCloseToRecord,
      collapseCompleted: collapseCompleted ?? this.collapseCompleted,
      skipCompleted: skipCompleted ?? this.skipCompleted,
      nextExerciseWhenRestEnds:
          nextExerciseWhenRestEnds ?? this.nextExerciseWhenRestEnds,
      deloadWeeks: deloadWeeks ?? this.deloadWeeks,
      suggestDeload: suggestDeload ?? this.suggestDeload,
      keepTimingAfterTarget:
          keepTimingAfterTarget ?? this.keepTimingAfterTarget,
      timedHoldsAutoStart: timedHoldsAutoStart ?? this.timedHoldsAutoStart,
      weightDecimals: weightDecimals ?? this.weightDecimals,
      speedUnit: speedUnit ?? this.speedUnit,
      dailyWeighInValue: dailyWeighInValue ?? this.dailyWeighInValue,
      aboutYouSex: aboutYouSex ?? this.aboutYouSex,
      aboutYouBirthYear: aboutYouBirthYear ?? this.aboutYouBirthYear,
      weeklyMuscleRanges: weeklyMuscleRanges ?? this.weeklyMuscleRanges,
      equipmentProfiles: equipmentProfiles ?? this.equipmentProfiles,
      ownedPlates: ownedPlates ?? this.ownedPlates,
      ownedDumbbells: ownedDumbbells ?? this.ownedDumbbells,
      barWeights: barWeights ?? this.barWeights,
      resistanceBands: resistanceBands ?? this.resistanceBands,
      benchType: benchType ?? this.benchType,
      modules: modules ?? this.modules,
      customSkillLadders: customSkillLadders ?? this.customSkillLadders,
      skillLadderRungs: skillLadderRungs ?? this.skillLadderRungs,
      streakFreezes: streakFreezes ?? this.streakFreezes,
      sickTravelWeeks: sickTravelWeeks ?? this.sickTravelWeeks,
      liveWidgetConfig: liveWidgetConfig ?? this.liveWidgetConfig,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
      isSynced: false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    'usePounds': usePounds,
    'oneRmFormula': oneRmFormula,
    'defaultRestSeconds': defaultRestSeconds,
    'barWeightKg': barWeightKg,
    if (goalWeightKg != null) 'goalWeightKg': goalWeightKg,
    'trainingMode': trainingMode,
    'rotationIndex': rotationIndex,
    'soundEnabled': soundEnabled,
    'hapticsEnabled': hapticsEnabled,
    'prSoundEnabled': prSoundEnabled,
    'restSound': restSound,
    'flashScreen': flashScreen,
    'keepScreenAwake': keepScreenAwake,
    'workoutLayout': workoutLayout,
    'effortMode': effortMode,
    'swipeActionsEnabled': swipeActionsEnabled,
    'exerciseAnimationSize': exerciseAnimationSize,
    if (rotationSequence.isNotEmpty) 'rotationSequence': rotationSequence,
    if (rotationCompletedIndices.isNotEmpty)
      'rotationCompletedIndices': rotationCompletedIndices,
    if (weeklySchedule.isNotEmpty)
      'weeklySchedule': weeklySchedule.map(
        (k, v) => MapEntry<String, List<String>>(k.toString(), v),
      ),
    if (weeklyTrainSeparately.isNotEmpty)
      'weeklyTrainSeparately': weeklyTrainSeparately.map(
        (k, v) => MapEntry<String, bool>(k.toString(), v),
      ),
    if (dayOverrides.isNotEmpty) 'dayOverrides': dayOverrides,
    if (folderOpenState.isNotEmpty) 'folderOpenState': folderOpenState,
    if (favoriteExerciseIds.isNotEmpty)
      'favoriteExerciseIds': favoriteExerciseIds,
    'weekStartsOn': weekStartsOn,
    'countWarmupsInVolume': countWarmupsInVolume,
    'countBodyweightInLifts': countBodyweightInLifts,
    'restBetweenWarmups': restBetweenWarmups,
    'restBeforeNextExercise': restBeforeNextExercise,
    'restPauseSeconds': restPauseSeconds,
    'rateWarmupsToo': rateWarmupsToo,
    'compareSetsWithLastTime': compareSetsWithLastTime,
    'recordTrophies': recordTrophies,
    'cheerOnRecord': cheerOnRecord,
    'howCloseToRecord': howCloseToRecord,
    'collapseCompleted': collapseCompleted,
    'skipCompleted': skipCompleted,
    'nextExerciseWhenRestEnds': nextExerciseWhenRestEnds,
    'deloadWeeks': deloadWeeks,
    'suggestDeload': suggestDeload,
    'keepTimingAfterTarget': keepTimingAfterTarget,
    'timedHoldsAutoStart': timedHoldsAutoStart,
    'weightDecimals': weightDecimals,
    'speedUnit': speedUnit,
    if (dailyWeighInValue != null) 'dailyWeighInValue': dailyWeighInValue,
    if (aboutYouSex != null) 'aboutYouSex': aboutYouSex,
    if (aboutYouBirthYear != null) 'aboutYouBirthYear': aboutYouBirthYear,
    'weeklyMuscleRanges': weeklyMuscleRanges,
    if (equipmentProfiles.isNotEmpty) 'equipmentProfiles': equipmentProfiles,
    'ownedPlates': ownedPlates,
    if (ownedDumbbells.isNotEmpty) 'ownedDumbbells': ownedDumbbells,
    'barWeights': barWeights,
    if (resistanceBands.isNotEmpty) 'resistanceBands': resistanceBands,
    'benchType': benchType,
    'modules': modules,
    if (customSkillLadders.isNotEmpty) 'customSkillLadders': customSkillLadders,
    if (skillLadderRungs.isNotEmpty) 'skillLadderRungs': skillLadderRungs,
    if (streakFreezes.isNotEmpty) 'streakFreezes': streakFreezes,
    if (sickTravelWeeks.isNotEmpty) 'sickTravelWeeks': sickTravelWeeks,
    if (liveWidgetConfig.isNotEmpty) 'liveWidgetConfig': liveWidgetConfig,
  };
}
