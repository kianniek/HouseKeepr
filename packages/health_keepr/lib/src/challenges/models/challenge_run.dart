import '../../contracts/health_record_metadata.dart';
import 'challenge_goal_def.dart';

/// Lifecycle status of a concrete [ChallengeRun].
enum ChallengeRunStatus { active, completed, archived }

/// Alternating Gym Day vs. Active Rest Day rhythm.
enum ChallengeDayRhythm {
  /// Day 1, 3, 5, ... are Gym Days; Day 2, 4, 6, ... are Active Rest Days.
  gymOnOddDays,

  /// Day 1, 3, 5, ... are Active Rest Days; Day 2, 4, 6, ... are Gym Days.
  gymOnEvenDays,
}

/// A concrete run instance of a challenge template (supports multiple
/// concurrent or repeatable runs).
class ChallengeRun with HealthRecordMetadata {
  const ChallengeRun({
    required this.id,
    this.templateId,
    required this.title,
    required this.startDate,
    this.anchorDate,
    this.durationDays = 75,
    this.status = ChallengeRunStatus.active,
    this.dayRhythm = ChallengeDayRhythm.gymOnOddDays,
    required this.updatedAt,
    this.isSynced = false,
  });

  factory ChallengeRun.fromJson(Map<String, dynamic> json) {
    return ChallengeRun(
      id: (json['id'] as String?) ?? HealthRecordMetadata.generateId(),
      templateId: json['templateId'] as String?,
      title: (json['title'] as String?) ?? '75-Day Challenge',
      startDate:
          (json['startDate'] as String?) ??
          formatChallengeDateKey(DateTime.now()),
      anchorDate: json['anchorDate'] as String?,
      durationDays: (json['durationDays'] as num?)?.toInt() ?? 75,
      status: ChallengeRunStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => ChallengeRunStatus.active,
      ),
      dayRhythm: ChallengeDayRhythm.values.firstWhere(
        (r) => r.name == json['dayRhythm'],
        orElse: () => ChallengeDayRhythm.gymOnOddDays,
      ),
      updatedAt:
          (json['updatedAt'] as String?) ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: (json['isSynced'] as bool?) ?? false,
    );
  }

  @override
  final String id;
  final String? templateId;
  final String title;

  /// Inclusive local start date key (`YYYY-MM-DD`).
  final String startDate;

  /// Optional rhythm anchor date (`YYYY-MM-DD`). When set, fallback
  /// alternating parity is computed from `(dateKey - anchorDate) % 2` so a
  /// mid-run schedule shift re-anchors cleanly without altering [startDate].
  final String? anchorDate;

  final int durationDays;
  final ChallengeRunStatus status;
  final ChallengeDayRhythm dayRhythm;

  @override
  final String updatedAt;

  @override
  final bool isSynced;

  /// 1-based day index for [dateKey] relative to [startDate], or `null` if
  /// [startDate] is malformed.
  int? dayNumberFor(String dateKey) {
    final start = parseChallengeDateKey(startDate);
    final current = parseChallengeDateKey(dateKey);
    if (start == null || current == null) return null;
    final diff = DateTime(
      current.year,
      current.month,
      current.day,
    ).difference(DateTime(start.year, start.month, start.day)).inDays;
    return diff + 1;
  }

  /// Whether [dateKey] is a Gym Day.
  ///
  /// Precedence:
  /// 1. Cached Google Calendar `"gym"` event ([calendarHasGymEvent]) when non-null.
  /// 2. Active unpaused OpenGym programme ([activeProgrammeWeekdays]) when non-null.
  /// 3. Fallback `(dateKey - anchorDate) % 2` parity (defaulting `anchorDate` to [startDate]).
  bool isGymDayFor(
    String dateKey, {
    bool? calendarHasGymEvent,
    Set<int>? activeProgrammeWeekdays,
  }) {
    if (calendarHasGymEvent != null) {
      return calendarHasGymEvent;
    }
    final current = parseChallengeDateKey(dateKey);
    if (activeProgrammeWeekdays != null && current != null) {
      return activeProgrammeWeekdays.contains(current.weekday);
    }
    final anchor = parseChallengeDateKey(anchorDate ?? startDate);
    if (anchor == null || current == null) {
      return dayRhythm == ChallengeDayRhythm.gymOnOddDays;
    }
    final deltaDays = DateTime(
      current.year,
      current.month,
      current.day,
    ).difference(DateTime(anchor.year, anchor.month, anchor.day)).inDays;
    final isEvenOffset = deltaDays.abs().isEven;
    return switch (dayRhythm) {
      ChallengeDayRhythm.gymOnOddDays => isEvenOffset,
      ChallengeDayRhythm.gymOnEvenDays => !isEvenOffset,
    };
  }

  ChallengeRun copyWith({
    String? title,
    String? startDate,
    String? anchorDate,
    int? durationDays,
    ChallengeRunStatus? status,
    ChallengeDayRhythm? dayRhythm,
    String? updatedAt,
    bool? isSynced,
  }) {
    return ChallengeRun(
      id: id,
      templateId: templateId,
      title: title ?? this.title,
      startDate: startDate ?? this.startDate,
      anchorDate: anchorDate ?? this.anchorDate,
      durationDays: durationDays ?? this.durationDays,
      status: status ?? this.status,
      dayRhythm: dayRhythm ?? this.dayRhythm,
      updatedAt: updatedAt ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: isSynced ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    if (templateId != null) 'templateId': templateId,
    'title': title,
    'startDate': startDate,
    if (anchorDate != null) 'anchorDate': anchorDate,
    'durationDays': durationDays,
    'status': status.name,
    'dayRhythm': dayRhythm.name,
  };
}
