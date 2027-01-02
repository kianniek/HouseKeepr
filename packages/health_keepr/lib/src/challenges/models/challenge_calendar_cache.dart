import '../../contracts/health_record_metadata.dart';

/// A single local-time busy interval within a calendar day, stored as minutes
/// from local midnight (`0..1440`).
///
/// Intentionally stores NO event title, description, or attendee metadata.
class ChallengeBusyBlock {
  const ChallengeBusyBlock({
    required this.startMinute,
    required this.endMinute,
  });

  factory ChallengeBusyBlock.fromJson(Map<String, dynamic> json) {
    final start = ((json['startMinute'] as num?)?.toInt() ?? 0).clamp(0, 1440);
    final end = ((json['endMinute'] as num?)?.toInt() ?? start).clamp(0, 1440);
    return ChallengeBusyBlock(
      startMinute: start,
      endMinute: end < start ? start : end,
    );
  }

  final int startMinute;
  final int endMinute;

  int get durationMinutes => endMinute - startMinute;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'startMinute': startMinute,
    'endMinute': endMinute,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ChallengeBusyBlock &&
        other.startMinute == startMinute &&
        other.endMinute == endMinute;
  }

  @override
  int get hashCode => Object.hash(startMinute, endMinute);
}

/// Minimal per-day cached calendar snapshot stored locally under
/// `moduleId = 'challenges'`, collection `'calendar_cache'`.
class ChallengeCalendarDayCache with HealthRecordMetadata {
  const ChallengeCalendarDayCache({
    required this.dateKey,
    this.busyBlocks = const <ChallengeBusyBlock>[],
    this.hasGymEvent = false,
    required this.updatedAt,
    this.isSynced = false,
  });

  factory ChallengeCalendarDayCache.fromJson(Map<String, dynamic> json) {
    final rawBlocks = json['busyBlocks'];
    final blocks = <ChallengeBusyBlock>[];
    if (rawBlocks is List) {
      for (final item in rawBlocks) {
        if (item is Map) {
          blocks.add(
            ChallengeBusyBlock.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final dateKey =
        (json['dateKey'] as String?) ?? (json['id'] as String?) ?? '';
    return ChallengeCalendarDayCache(
      dateKey: dateKey,
      busyBlocks: blocks,
      hasGymEvent: json['hasGymEvent'] == true,
      updatedAt:
          (json['updatedAt'] as String?) ?? HealthRecordMetadata.nowUtcIso(),
      isSynced: (json['isSynced'] as bool?) ?? false,
    );
  }

  @override
  String get id => dateKey;

  final String dateKey;
  final List<ChallengeBusyBlock> busyBlocks;
  final bool hasGymEvent;

  @override
  final String updatedAt;

  @override
  final bool isSynced;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': dateKey,
    'dateKey': dateKey,
    'busyBlocks': busyBlocks.map((b) => b.toJson()).toList(),
    'hasGymEvent': hasGymEvent,
    'updatedAt': updatedAt,
    'isSynced': isSynced,
  };
}

/// User preferences for opt-in read-only Google Calendar integration.
class ChallengeCalendarSettings {
  const ChallengeCalendarSettings({
    this.enabled = false,
    this.schoolCalendarId,
    this.gymCalendarId,
    this.lastSyncedAt,
  });

  factory ChallengeCalendarSettings.fromJson(Map<String, dynamic> json) {
    return ChallengeCalendarSettings(
      enabled: json['enabled'] == true,
      schoolCalendarId: json['schoolCalendarId'] as String?,
      gymCalendarId: json['gymCalendarId'] as String?,
      lastSyncedAt: json['lastSyncedAt'] as String?,
    );
  }

  final bool enabled;
  final String? schoolCalendarId;
  final String? gymCalendarId;
  final String? lastSyncedAt;

  /// Whether a silent refresh should run now (throttled to at most once/hour).
  bool shouldRefresh({
    required DateTime nowUtc,
    Duration minInterval = const Duration(hours: 1),
  }) {
    if (!enabled) return false;
    if ((schoolCalendarId == null || schoolCalendarId!.isEmpty) &&
        (gymCalendarId == null || gymCalendarId!.isEmpty)) {
      return false;
    }
    final raw = lastSyncedAt;
    if (raw == null || raw.isEmpty) return true;
    final parsed = DateTime.tryParse(raw)?.toUtc();
    if (parsed == null) return true;
    return nowUtc.difference(parsed) >= minInterval;
  }

  ChallengeCalendarSettings copyWith({
    bool? enabled,
    String? schoolCalendarId,
    bool clearSchoolCalendar = false,
    String? gymCalendarId,
    bool clearGymCalendar = false,
    String? lastSyncedAt,
  }) {
    return ChallengeCalendarSettings(
      enabled: enabled ?? this.enabled,
      schoolCalendarId: clearSchoolCalendar
          ? null
          : (schoolCalendarId ?? this.schoolCalendarId),
      gymCalendarId: clearGymCalendar
          ? null
          : (gymCalendarId ?? this.gymCalendarId),
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enabled': enabled,
    if (schoolCalendarId != null) 'schoolCalendarId': schoolCalendarId,
    if (gymCalendarId != null) 'gymCalendarId': gymCalendarId,
    if (lastSyncedAt != null) 'lastSyncedAt': lastSyncedAt,
  };
}

/// A suggested free time window computed from today's merged school blocks.
class ChallengeFreeGap {
  const ChallengeFreeGap({required this.startMinute, required this.endMinute});

  final int startMinute;
  final int endMinute;

  int get durationMinutes => endMinute - startMinute;

  String get formattedStart => _fmt(startMinute);
  String get formattedRange => '${_fmt(startMinute)}–${_fmt(endMinute)}';

  static String _fmt(int totalMinutes) {
    final clamped = totalMinutes.clamp(0, 1440);
    final h = (clamped ~/ 60).clamp(0, 23);
    final m = clamped % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
}
