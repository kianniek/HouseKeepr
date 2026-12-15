import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../contracts/health_record_metadata.dart';
import '../models/meal_log.dart';
import '../models/meal_type.dart';

/// Availability of Android Health Connect for Food Snap nutrition writes.
enum NutritionHealthConnectStatus {
  available,
  providerUpdateRequired,
  unavailable,
}

/// Daily nutrition & active energy snapshot read from Android Health Connect.
@immutable
class HealthConnectDailySyncData {
  const HealthConnectDailySyncData({
    this.externalMeals = const <MealLog>[],
    this.activeBurnedKcal = 0.0,
  });

  final List<MealLog> externalMeals;
  final double activeBurnedKcal;
}

/// Platform abstraction for bidirectional Food Snap sync with Android Health Connect.
abstract class NutritionHealthConnectGateway {
  Future<NutritionHealthConnectStatus> getSdkStatus();
  Future<bool> hasWriteNutritionPermission();
  Future<bool> requestWriteNutritionPermission();
  Future<bool> hasReadNutritionAndActivityPermissions();
  Future<bool> requestAllNutritionPermissions();
  Future<void> openHealthConnectSettings();
  Future<String?> writeNutritionRecord(MealLog log);
  Future<HealthConnectDailySyncData?> readNutritionAndActiveCalories(
    DateTime start,
    DateTime end,
  );
  Future<int> pruneOrphanedNutritionRecords({
    required List<String> validLocalIds,
    required List<String> validHcIds,
  });
}

/// Default [NutritionHealthConnectGateway] backed by `housekeepr/health_connect`.
///
/// Degrades gracefully on non-Android platforms, missing plugins, or platform
/// exceptions so local food logging never fails.
class MethodChannelNutritionHealthConnectGateway
    implements NutritionHealthConnectGateway {
  MethodChannelNutritionHealthConnectGateway({
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel('housekeepr/health_connect');

  static const String writeNutritionPermissionKey = 'write_nutrition';
  static const String readNutritionPermissionKey = 'read_nutrition';
  static const String readActiveCaloriesPermissionKey = 'read_active_calories';
  static const List<String> allNutritionPermissionKeys = <String>[
    writeNutritionPermissionKey,
    readNutritionPermissionKey,
    readActiveCaloriesPermissionKey,
  ];
  static const List<String> readNutritionPermissionKeys = <String>[
    readNutritionPermissionKey,
    readActiveCaloriesPermissionKey,
  ];

  final MethodChannel _channel;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<NutritionHealthConnectStatus> getSdkStatus() async {
    if (!_isAndroid) {
      return NutritionHealthConnectStatus.unavailable;
    }
    try {
      final raw = await _channel.invokeMethod<String>('getSdkStatus');
      return switch (raw) {
        'available' => NutritionHealthConnectStatus.available,
        'providerUpdateRequired' =>
          NutritionHealthConnectStatus.providerUpdateRequired,
        _ => NutritionHealthConnectStatus.unavailable,
      };
    } on MissingPluginException {
      return NutritionHealthConnectStatus.unavailable;
    } on PlatformException {
      return NutritionHealthConnectStatus.unavailable;
    }
  }

  @override
  Future<bool> hasWriteNutritionPermission() async {
    if (!_isAndroid) {
      return false;
    }
    try {
      final granted = await _channel.invokeMethod<bool>(
        'hasPermissions',
        <String, dynamic>{
          'permissions': const <String>[writeNutritionPermissionKey],
        },
      );
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> requestWriteNutritionPermission() async {
    if (!_isAndroid) {
      return false;
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'requestPermissions',
        <String, dynamic>{
          'permissions': const <String>[writeNutritionPermissionKey],
        },
      );
      return (res?['granted'] as bool?) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> hasReadNutritionAndActivityPermissions() async {
    if (!_isAndroid) {
      return false;
    }
    try {
      final granted = await _channel.invokeMethod<bool>(
        'hasPermissions',
        <String, dynamic>{
          'permissions': readNutritionPermissionKeys,
        },
      );
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> requestAllNutritionPermissions() async {
    if (!_isAndroid) {
      return false;
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'requestPermissions',
        <String, dynamic>{
          'permissions': allNutritionPermissionKeys,
        },
      );
      return (res?['granted'] as bool?) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> openHealthConnectSettings() async {
    if (!_isAndroid) {
      return;
    }
    try {
      await _channel.invokeMethod<bool>('openHealthConnectSettings');
    } on MissingPluginException {
      // No-op when plugin is unavailable.
    } on PlatformException {
      // No-op when settings intent cannot be opened.
    }
  }

  @override
  Future<String?> writeNutritionRecord(MealLog log) async {
    if (!_isAndroid) {
      return null;
    }
    final trimmedName = log.foodName.trim();
    if (log.id.trim().isEmpty || trimmedName.isEmpty) {
      return null;
    }
    try {
      return await _channel.invokeMethod<String>(
        'writeNutrition',
        <String, dynamic>{
          'id': log.id,
          'name': trimmedName,
          'mealType': log.mealType.name,
          'timeIso': log.loggedAt,
          'kcal': _nonNegativeFinite(log.kcal),
          'proteinGrams': _nonNegativeFinite(log.proteinGrams),
          'carbsGrams': _nonNegativeFinite(log.carbsGrams),
          'fatGrams': _nonNegativeFinite(log.fatGrams),
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<HealthConnectDailySyncData?> readNutritionAndActiveCalories(
    DateTime start,
    DateTime end,
  ) async {
    if (!_isAndroid) {
      return null;
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'readRecords',
        <String, dynamic>{
          'startIso': start.toUtc().toIso8601String(),
          'endIso': end.toUtc().toIso8601String(),
        },
      );
      if (res == null) return null;

      final rawNutrition = res['nutrition'] as List<dynamic>? ?? const [];
      final externalMeals = <MealLog>[];
      for (final item in rawNutrition) {
        if (item is! Map) continue;
        final isExternal = item['isExternal'] as bool? ?? false;
        if (!isExternal) continue;
        final hcId = (item['id'] as String?)?.trim() ?? '';
        if (hcId.isEmpty) continue;
        final sourcePackage = (item['sourcePackage'] as String?)?.trim();
        if (sourcePackage == null || sourcePackage.isEmpty) continue;
        final name = (item['name'] as String?)?.trim();
        final timeIso = (item['timeIso'] as String?)?.trim();
        if (timeIso == null || timeIso.isEmpty) continue;

        final nowIso = HealthRecordMetadata.nowUtcIso();
        externalMeals.add(
          MealLog(
            id: HealthRecordMetadata.generateId(),
            foodName: (name != null && name.isNotEmpty) ? name : 'Meal',
            mealType: MealType.fromString(item['mealType'] as String?),
            servingGrams: 100.0,
            kcal: _nonNegativeFinite((item['kcal'] as num?)?.toDouble() ?? 0.0),
            proteinGrams: _nonNegativeFinite(
              (item['proteinGrams'] as num?)?.toDouble() ?? 0.0,
            ),
            carbsGrams: _nonNegativeFinite(
              (item['carbsGrams'] as num?)?.toDouble() ?? 0.0,
            ),
            fatGrams: _nonNegativeFinite(
              (item['fatGrams'] as num?)?.toDouble() ?? 0.0,
            ),
            loggedAt: timeIso,
            healthConnectId: hcId,
            sourcePackage: sourcePackage,
            estimationSource: 'health_connect',
            updatedAt: nowIso,
            isSynced: true,
          ),
        );
      }

      final rawActive = res['activeCalories'] as List<dynamic>? ?? const [];
      var activeBurnedKcal = 0.0;
      for (final item in rawActive) {
        if (item is! Map) continue;
        final kcal = (item['kcal'] as num?)?.toDouble() ?? 0.0;
        activeBurnedKcal += _nonNegativeFinite(kcal);
      }

      return HealthConnectDailySyncData(
        externalMeals: externalMeals,
        activeBurnedKcal: activeBurnedKcal,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<int> pruneOrphanedNutritionRecords({
    required List<String> validLocalIds,
    required List<String> validHcIds,
  }) async {
    if (!_isAndroid) return 0;
    try {
      final deleted = await _channel.invokeMethod<int>(
        'pruneOrphanedRecords',
        <String, dynamic>{
          'recordType': 'nutrition',
          'validIds': validLocalIds,
          'validHcIds': validHcIds,
        },
      );
      return deleted ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  static double _nonNegativeFinite(double value) {
    if (!value.isFinite || value <= 0) {
      return 0.0;
    }
    return value;
  }
}
