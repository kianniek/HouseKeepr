import 'package:flutter/foundation.dart';

import 'meal_type.dart';

/// Reminder schedule configuration for a single [MealType] slot.
@immutable
class MealReminderConfig {
  const MealReminderConfig({
    required this.enabled,
    required this.hour,
    required this.minute,
  });

  final bool enabled;
  final int hour;
  final int minute;

  MealReminderConfig copyWith({
    bool? enabled,
    int? hour,
    int? minute,
  }) {
    return MealReminderConfig(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
    );
  }

  factory MealReminderConfig.fromJson(
    Map<String, dynamic> json, {
    required MealReminderConfig fallback,
  }) {
    final rawEnabled = json['enabled'];
    final rawHour = json['hour'];
    final rawMinute = json['minute'];
    final hour = rawHour is int && rawHour >= 0 && rawHour <= 23
        ? rawHour
        : fallback.hour;
    final minute = rawMinute is int && rawMinute >= 0 && rawMinute <= 59
        ? rawMinute
        : fallback.minute;
    return MealReminderConfig(
      enabled: rawEnabled is bool ? rawEnabled : fallback.enabled,
      hour: hour,
      minute: minute,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'enabled': enabled,
      'hour': hour,
      'minute': minute,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MealReminderConfig &&
        other.enabled == enabled &&
        other.hour == hour &&
        other.minute == minute;
  }

  @override
  int get hashCode => Object.hash(enabled, hour, minute);
}

/// Customizable daily meal-time reminder preferences for Food Snap & Tracker.
@immutable
class FoodReminderSettings {
  const FoodReminderSettings({
    this.breakfast = defaultBreakfast,
    this.lunch = defaultLunch,
    this.dinner = defaultDinner,
  });

  static const MealReminderConfig defaultBreakfast = MealReminderConfig(
    enabled: true,
    hour: 9,
    minute: 0,
  );
  static const MealReminderConfig defaultLunch = MealReminderConfig(
    enabled: true,
    hour: 13,
    minute: 0,
  );
  static const MealReminderConfig defaultDinner = MealReminderConfig(
    enabled: true,
    hour: 19,
    minute: 0,
  );

  final MealReminderConfig breakfast;
  final MealReminderConfig lunch;
  final MealReminderConfig dinner;

  MealReminderConfig? configFor(MealType type) {
    return switch (type) {
      MealType.breakfast => breakfast,
      MealType.lunch => lunch,
      MealType.dinner => dinner,
      MealType.snack => null,
    };
  }

  FoodReminderSettings withMealConfig(
    MealType type,
    MealReminderConfig config,
  ) {
    return switch (type) {
      MealType.breakfast => copyWith(breakfast: config),
      MealType.lunch => copyWith(lunch: config),
      MealType.dinner => copyWith(dinner: config),
      MealType.snack => this,
    };
  }

  FoodReminderSettings copyWith({
    MealReminderConfig? breakfast,
    MealReminderConfig? lunch,
    MealReminderConfig? dinner,
  }) {
    return FoodReminderSettings(
      breakfast: breakfast ?? this.breakfast,
      lunch: lunch ?? this.lunch,
      dinner: dinner ?? this.dinner,
    );
  }

  factory FoodReminderSettings.fromJson(Map<String, dynamic> json) {
    final bRaw = json['breakfast'];
    final lRaw = json['lunch'];
    final dRaw = json['dinner'];
    return FoodReminderSettings(
      breakfast: bRaw is Map
          ? MealReminderConfig.fromJson(
              Map<String, dynamic>.from(bRaw),
              fallback: defaultBreakfast,
            )
          : defaultBreakfast,
      lunch: lRaw is Map
          ? MealReminderConfig.fromJson(
              Map<String, dynamic>.from(lRaw),
              fallback: defaultLunch,
            )
          : defaultLunch,
      dinner: dRaw is Map
          ? MealReminderConfig.fromJson(
              Map<String, dynamic>.from(dRaw),
              fallback: defaultDinner,
            )
          : defaultDinner,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'breakfast': breakfast.toJson(),
      'lunch': lunch.toJson(),
      'dinner': dinner.toJson(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FoodReminderSettings &&
        other.breakfast == breakfast &&
        other.lunch == lunch &&
        other.dinner == dinner;
  }

  @override
  int get hashCode => Object.hash(breakfast, lunch, dinner);
}
