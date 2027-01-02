import 'package:flutter/widgets.dart';

import '../services/notification_service.dart';

/// Default display names matching `health_keepr` constants without importing
/// the `health_keepr` package on web builds.
const String openGymModuleName = 'Gym Trackr';
const String foodTrackerModuleName = 'Food Trackr';

void registerHealthKeeprLaunchers(NotificationService notificationService) {}

Widget buildFoodTrackerScreen() => const SizedBox.shrink();

Future<void> syncHealthConnectIfEnabled({bool force = false}) async {}

Future<void> launchOpenGymModule(
  BuildContext context, {
  bool autoStartNextWorkout = false,
  bool openActiveWorkout = false,
  required NotificationService notificationService,
  ValueChanged<bool>? onWakeLockChanged,
}) async {}

Future<void> syncFoodRemindersFromStore(
  NotificationService notificationService,
) async {}

Future<void> markChallengeGoalsDoneFromNotification(
  List<({String runId, String goalId})> targets,
) async {}
