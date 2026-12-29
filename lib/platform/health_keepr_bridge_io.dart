import 'package:flutter/material.dart';
import 'package:health_keepr/health_keepr.dart';

import '../services/notification_service.dart';
import '../ui/features/food_tracker/food_barcode_scanner_page.dart';

const String openGymModuleName = OpenGymStrings.moduleName;
const String foodTrackerModuleName = FoodTrackerStrings.moduleName;

class _WorkoutNotificationSchedulerAdapter
    implements WorkoutNotificationScheduler {
  const _WorkoutNotificationSchedulerAdapter(this._service);

  final NotificationService _service;

  @override
  Future<void> scheduleRestEnd({
    required DateTime endsAt,
    required String soundProfileId,
    required bool soundEnabled,
    required bool hapticsEnabled,
    required String workoutTitle,
  }) => _service.scheduleRestEnd(
    endsAt: endsAt,
    soundProfileId: soundProfileId,
    soundEnabled: soundEnabled,
    hapticsEnabled: hapticsEnabled,
    workoutTitle: workoutTitle,
  );

  @override
  Future<void> cancelRestEnd() => _service.cancelRestEnd();
}

class _FoodReminderSchedulerAdapter implements FoodReminderScheduler {
  const _FoodReminderSchedulerAdapter(this._service);

  final NotificationService _service;

  @override
  Future<bool> isFoodRemindersEnabled() => _service.isFoodRemindersEnabled();

  @override
  Future<void> setFoodRemindersEnabled(bool enabled) =>
      _service.setFoodRemindersEnabled(enabled);

  @override
  Future<bool> wasFoodRemindersPrompted() =>
      _service.wasFoodRemindersPrompted();

  @override
  Future<void> markFoodRemindersPrompted() =>
      _service.markFoodRemindersPrompted();

  @override
  Future<void> cancelAllFoodReminders() => _service.cancelAllFoodReminders();

  @override
  Future<void> syncFoodReminders({
    required FoodReminderSettings settings,
    required Set<MealType> loggedMealTypesToday,
  }) => _service.syncFoodRemindersRaw(
    breakfast: (
      enabled: settings.breakfast.enabled,
      hour: settings.breakfast.hour,
      minute: settings.breakfast.minute,
    ),
    lunch: (
      enabled: settings.lunch.enabled,
      hour: settings.lunch.hour,
      minute: settings.lunch.minute,
    ),
    dinner: (
      enabled: settings.dinner.enabled,
      hour: settings.dinner.hour,
      minute: settings.dinner.minute,
    ),
    loggedMealNamesToday: loggedMealTypesToday.map((e) => e.name).toSet(),
  );
}

void registerHealthKeeprLaunchers(NotificationService notificationService) {
  OpenGymLauncher.registerDefaultNotificationScheduler(
    _WorkoutNotificationSchedulerAdapter(notificationService),
  );
  FoodTrackerLauncher.registerDefaultReminderScheduler(
    _FoodReminderSchedulerAdapter(notificationService),
  );
  FoodTrackerLauncher.registerDefaultBarcodeScanner(
    (ctx) => Navigator.of(ctx).push<String>(
      MaterialPageRoute<String>(builder: (_) => const FoodBarcodeScannerPage()),
    ),
  );
}

Widget buildFoodTrackerScreen() => const FoodTrackerScreen();

Future<void> syncHealthConnectIfEnabled({bool force = false}) async {
  final store = LocalHealthDataStore();
  try {
    await OpenGymLauncher.syncHealthConnectIfEnabled(store, force: force);
  } finally {
    await store.close();
  }
}

Future<void> launchOpenGymModule(
  BuildContext context, {
  bool autoStartNextWorkout = false,
  bool openActiveWorkout = false,
  required NotificationService notificationService,
  ValueChanged<bool>? onWakeLockChanged,
}) async {
  if (OpenGymLauncher.isOpen) return;
  final store = LocalHealthDataStore();
  try {
    await OpenGymLauncher.launch(
      context,
      store,
      autoStartNextWorkout: autoStartNextWorkout,
      openActiveWorkout: openActiveWorkout,
      notificationScheduler: _WorkoutNotificationSchedulerAdapter(
        notificationService,
      ),
      onWakeLockChanged: onWakeLockChanged,
    );
  } finally {
    await store.close();
  }
}

Future<void> syncFoodRemindersFromStore(
  NotificationService notificationService,
) async {
  final store = LocalHealthDataStore();
  try {
    final repo = FoodTrackerRepository(store);
    final reminderSettings = await repo.loadFoodReminderSettings();
    final todayLogs = await repo.loadMealLogsForDate(DateTime.now());
    final loggedNames = todayLogs.map((l) => l.mealType.name).toSet();
    await notificationService.syncFoodRemindersRaw(
      breakfast: (
        enabled: reminderSettings.breakfast.enabled,
        hour: reminderSettings.breakfast.hour,
        minute: reminderSettings.breakfast.minute,
      ),
      lunch: (
        enabled: reminderSettings.lunch.enabled,
        hour: reminderSettings.lunch.hour,
        minute: reminderSettings.lunch.minute,
      ),
      dinner: (
        enabled: reminderSettings.dinner.enabled,
        hour: reminderSettings.dinner.hour,
        minute: reminderSettings.dinner.minute,
      ),
      loggedMealNamesToday: loggedNames,
    );
  } finally {
    await store.close();
  }
}
