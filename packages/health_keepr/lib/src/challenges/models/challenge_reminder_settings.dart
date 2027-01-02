/// Global reminder preferences for the single daily challenge check-in alert.
class ChallengeReminderSettings {
  const ChallengeReminderSettings({
    this.enabled = false,
    this.hour = 21,
    this.minute = 0,
  });

  factory ChallengeReminderSettings.fromJson(Map<String, dynamic> json) {
    final hour = ((json['hour'] as num?)?.toInt() ?? 21).clamp(0, 23);
    final minute = ((json['minute'] as num?)?.toInt() ?? 0).clamp(0, 59);
    return ChallengeReminderSettings(
      enabled: (json['enabled'] as bool?) ?? false,
      hour: hour,
      minute: minute,
    );
  }

  final bool enabled;
  final int hour;
  final int minute;

  ChallengeReminderSettings copyWith({bool? enabled, int? hour, int? minute}) {
    return ChallengeReminderSettings(
      enabled: enabled ?? this.enabled,
      hour: (hour ?? this.hour).clamp(0, 23),
      minute: (minute ?? this.minute).clamp(0, 59),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enabled': enabled,
    'hour': hour,
    'minute': minute,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ChallengeReminderSettings &&
        other.enabled == enabled &&
        other.hour == hour &&
        other.minute == minute;
  }

  @override
  int get hashCode => Object.hash(enabled, hour, minute);
}
