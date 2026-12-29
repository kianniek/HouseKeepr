import 'package:flutter/foundation.dart';

import '../../contracts/health_record_metadata.dart';

/// Persisted water/hydration or caffeine intake entry.
@immutable
class HydrationEntry with HealthRecordMetadata {
  const HydrationEntry({
    required this.id,
    this.waterMl = 0,
    this.caffeineMg = 0,
    this.label,
    required this.loggedAt,
    required this.updatedAt,
    required this.isSynced,
  });

  factory HydrationEntry.create({
    int waterMl = 0,
    int caffeineMg = 0,
    String? label,
    DateTime? loggedAt,
  }) {
    final nowIso = HealthRecordMetadata.nowUtcIso();
    return HydrationEntry(
      id: HealthRecordMetadata.generateId(),
      waterMl: waterMl < 0 ? 0 : waterMl,
      caffeineMg: caffeineMg < 0 ? 0 : caffeineMg,
      label: label?.trim().isEmpty == true ? null : label?.trim(),
      loggedAt: (loggedAt ?? DateTime.now()).toUtc().toIso8601String(),
      updatedAt: nowIso,
      isSynced: false,
    );
  }

  factory HydrationEntry.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawUpdatedAt = json['updatedAt'];
    final updatedAt = rawUpdatedAt is String && rawUpdatedAt.isNotEmpty
        ? rawUpdatedAt
        : HealthRecordMetadata.nowUtcIso();
    final rawLoggedAt = json['loggedAt'];
    return HydrationEntry(
      id: rawId is String && rawId.isNotEmpty
          ? rawId
          : HealthRecordMetadata.generateId(),
      waterMl: _readNonNegativeInt(json['waterMl']),
      caffeineMg: _readNonNegativeInt(json['caffeineMg']),
      label: json['label'] is String ? json['label'] as String : null,
      loggedAt: rawLoggedAt is String && rawLoggedAt.isNotEmpty
          ? rawLoggedAt
          : updatedAt,
      updatedAt: updatedAt,
      isSynced: json['isSynced'] == true,
    );
  }

  @override
  final String id;
  final int waterMl;
  final int caffeineMg;
  final String? label;
  final String loggedAt;
  @override
  final String updatedAt;
  @override
  final bool isSynced;

  DateTime? get loggedAtLocal => DateTime.tryParse(loggedAt)?.toLocal();

  bool isOnLocalDate(DateTime date) {
    final local = loggedAtLocal;
    if (local == null) return false;
    final target = date.toLocal();
    return local.year == target.year &&
        local.month == target.month &&
        local.day == target.day;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    ...metadataToJson(),
    'waterMl': waterMl,
    'caffeineMg': caffeineMg,
    if (label != null) 'label': label,
    'loggedAt': loggedAt,
  };

  static int _readNonNegativeInt(Object? raw) {
    if (raw is num && raw.isFinite && raw > 0) return raw.round();
    return 0;
  }
}

/// Aggregated hydration and caffeine totals for a single local calendar day.
@immutable
class DailyHydrationSummary {
  const DailyHydrationSummary({
    required this.date,
    required this.totalWaterMl,
    required this.waterGoalMl,
    required this.totalCaffeineMg,
    required this.caffeineLimitMg,
    required this.entries,
  });

  static const int defaultWaterGoalMl = 2000;
  static const int defaultCaffeineLimitMg = 400;

  factory DailyHydrationSummary.fromEntries({
    required DateTime date,
    required List<HydrationEntry> entries,
    int waterGoalMl = defaultWaterGoalMl,
    int caffeineLimitMg = defaultCaffeineLimitMg,
  }) {
    final local = date.toLocal();
    final day = DateTime(local.year, local.month, local.day);
    final matching = entries.where((e) => e.isOnLocalDate(day)).toList();
    final totalWater = matching.fold<int>(0, (s, e) => s + e.waterMl);
    final totalCaffeine = matching.fold<int>(0, (s, e) => s + e.caffeineMg);
    return DailyHydrationSummary(
      date: day,
      totalWaterMl: totalWater,
      waterGoalMl: waterGoalMl > 0 ? waterGoalMl : defaultWaterGoalMl,
      totalCaffeineMg: totalCaffeine,
      caffeineLimitMg: caffeineLimitMg > 0
          ? caffeineLimitMg
          : defaultCaffeineLimitMg,
      entries: List<HydrationEntry>.unmodifiable(matching),
    );
  }

  final DateTime date;
  final int totalWaterMl;
  final int waterGoalMl;
  final int totalCaffeineMg;
  final int caffeineLimitMg;
  final List<HydrationEntry> entries;

  double get waterProgress =>
      waterGoalMl <= 0 ? 0.0 : (totalWaterMl / waterGoalMl).clamp(0.0, 1.0);
  bool get isOverCaffeineLimit =>
      caffeineLimitMg > 0 && totalCaffeineMg > caffeineLimitMg;
}
