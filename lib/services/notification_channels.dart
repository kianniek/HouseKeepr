part of 'notification_service.dart';

/// Declarative channel configuration so new notification setups can easily
/// specify their own Android Importance/Priority, sound/vibration, and iOS
/// presentation rules in one place.
enum NotificationChannelType {
  taskDigest,
  taskReminders,
  medications,
  householdActivity,
  foodLogReminders,
}

class NotificationChannelConfig {
  final String id;
  final String name;
  final String description;
  final String groupId;
  final Importance androidImportance;
  final Priority androidPriority;
  final bool playSound;
  final bool enableVibration;
  final bool presentAlert;
  final bool presentSound;
  final bool presentBadge;

  const NotificationChannelConfig({
    required this.id,
    required this.name,
    required this.description,
    required this.groupId,
    this.androidImportance = Importance.defaultImportance,
    this.androidPriority = Priority.defaultPriority,
    this.playSound = true,
    this.enableVibration = true,
    this.presentAlert = true,
    this.presentSound = true,
    this.presentBadge = true,
  });
}

extension _NotificationChannelSetup on NotificationService {
  Future<void> _createNotificationChannels() async {
    final android = _plugin
        ?.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    try {
      await android.createNotificationChannelGroup(
        const AndroidNotificationChannelGroup(
          NotificationService.groupHouseholdTasks,
          'Household & Tasks',
        ),
      );
      await android.createNotificationChannelGroup(
        const AndroidNotificationChannelGroup(
          NotificationService.groupMedications,
          'Medications',
        ),
      );
      await android.createNotificationChannelGroup(
        const AndroidNotificationChannelGroup(
          NotificationService.groupOpenGym,
          '${OpenGymStrings.moduleName} Fitness',
        ),
      );
      await android.createNotificationChannelGroup(
        const AndroidNotificationChannelGroup(
          NotificationService.groupFoodSnap,
          FoodTrackerStrings.moduleName,
        ),
      );

      for (final cfg in NotificationService.channelConfigs.values) {
        await android.createNotificationChannel(
          AndroidNotificationChannel(
            cfg.id,
            cfg.name,
            description: cfg.description,
            groupId: cfg.groupId,
            importance: cfg.androidImportance,
            playSound: cfg.playSound,
            enableVibration: cfg.enableVibration,
          ),
        );
      }
      for (final profile in NotificationService._openGymRestProfiles) {
        await android.createNotificationChannel(
          AndroidNotificationChannel(
            'housekeepr_opengym_rest_$profile',
            '${OpenGymStrings.moduleName} Rest Timer ($profile)',
            description:
                'Rest timer completion alerts for ${OpenGymStrings.moduleName}',
            groupId: NotificationService.groupOpenGym,
            importance: Importance.high,
            playSound: true,
            sound: RawResourceAndroidNotificationSound('opengym_$profile'),
            audioAttributesUsage: AudioAttributesUsage.notification,
            enableVibration: true,
          ),
        );
      }
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          'housekeepr_opengym_rest_silent',
          '${OpenGymStrings.moduleName} Rest Timer (Silent)',
          description: 'Silent rest timer completion alerts for OpenGym',
          groupId: NotificationService.groupOpenGym,
          importance: Importance.high,
          playSound: false,
          enableVibration: true,
        ),
      );

      if (_prefs != null &&
          _prefs!.getBool(NotificationService._kLegacyChannelsCleanedKey) !=
              true) {
        await android.deleteNotificationChannel(channelId: 'task_reminders');
        await android.deleteNotificationChannel(channelId: 'daily_reminders');
        await _prefs!.setBool(
          NotificationService._kLegacyChannelsCleanedKey,
          true,
        );
      }
    } catch (_) {
      // ignore
    }
  }
}
