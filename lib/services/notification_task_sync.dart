part of 'notification_service.dart';

extension _NotificationTaskSync on NotificationService {
  Future<void> _runSyncTaskNotifications({
    required List<Task> tasks,
    required SettingsRepository settings,
  }) async {
    if (_syncInProgress) {
      _queuedSyncTasks = tasks;
      _queuedSyncSettings = settings;
      return;
    }

    _syncInProgress = true;
    var currentTasks = tasks;
    var currentSettings = settings;
    try {
      while (true) {
        await _performSyncTaskNotifications(
          tasks: currentTasks,
          settings: currentSettings,
        );
        final nextTasks = _queuedSyncTasks;
        final nextSettings = _queuedSyncSettings;
        _queuedSyncTasks = null;
        _queuedSyncSettings = null;
        if (nextTasks == null || nextSettings == null) break;
        currentTasks = nextTasks;
        currentSettings = nextSettings;
      }
    } finally {
      _syncInProgress = false;
    }
  }

  Future<void> _performSyncTaskNotifications({
    required List<Task> tasks,
    required SettingsRepository settings,
  }) async {
    // Cancel legacy start-of-day ID once per install from older app versions.
    final alreadyCleaned =
        _legacyStartCleaned ||
        (_prefs?.getBool(NotificationService._kLegacyStartCleanedKey) == true);
    if (!alreadyCleaned) {
      _legacyStartCleaned = true;
      await _cancelPlatformId(NotificationService._kLegacyStartNotificationId);
      if (_prefs != null) {
        await _prefs!.setBool(
          NotificationService._kLegacyStartCleanedKey,
          true,
        );
      }
    }

    // 1. Respect master & per-feature switches for individual reminders.
    if (!settings.taskRemindersEnabled()) {
      await cancelAllTaskReminders();
    } else {
      final now = DateTime.now();
      final activeIds = <int>{};

      for (final task in tasks) {
        if (task.archived || task.completed || !task.reminderEnabled) continue;

        final due = effectiveDueDate(task, now: now);
        if (due == null) continue;

        final offset = Duration(minutes: task.reminderOffsetMinutes ?? 60);
        final triggerAt = due.toLocal().subtract(offset);

        // Never fire stale past reminders; let the morning digest handle overdue items.
        if (triggerAt.isBefore(now)) continue;

        final notifId = NotificationService.taskNotificationId(task.id);
        activeIds.add(notifId);

        await _scheduleSingleTaskReminder(
          id: notifId,
          task: task,
          triggerAt: triggerAt,
        );
      }

      // Cancel any scheduled task reminders whose tasks were completed, deleted, or turned off.
      await _cancelOrphanedTaskReminders(keepIds: activeIds);
    }

    // 2. Refresh daily digest & evening pile-up check-in.
    if (settings.taskDailyDigestEnabled()) {
      await _scheduleMorningDigest(tasks, settings.notificationStart());
    } else {
      await _cancelPlatformId(NotificationService.morningDigestNotificationId);
    }

    if (settings.taskPileupNudgeEnabled()) {
      await _scheduleEveningPileupCheck(tasks, settings.notificationEnd());
    } else {
      await _cancelPlatformId(NotificationService.eveningPileupNotificationId);
    }
  }

  Future<void> _cancelPlatformId(int id) async {
    if (_pluginAvailable && _plugin != null) {
      try {
        await _plugin!.cancel(id: id);
      } catch (_) {}
    }
  }

  Future<void> _cancelOrphanedTaskReminders({required Set<int> keepIds}) async {
    if (_prefs == null) return;
    final rawIds =
        _prefs!.getStringList(
          NotificationService._kScheduledTaskReminderIdsKey,
        ) ??
        <String>[];
    for (final raw in rawIds) {
      final id = int.tryParse(raw);
      if (id != null && !keepIds.contains(id)) {
        await _cancelPlatformId(id);
      }
    }
    await _prefs!.setStringList(
      NotificationService._kScheduledTaskReminderIdsKey,
      keepIds.map((e) => e.toString()).toList(),
    );
  }

  Future<void> _scheduleSingleTaskReminder({
    required int id,
    required Task task,
    required DateTime triggerAt,
  }) async {
    if (!_pluginAvailable || _plugin == null) return;
    try {
      final scheduled = tz.TZDateTime.from(triggerAt.toUtc(), tz.local);
      final color = _getColorForPriority(task.priority.index);
      final details = NotificationService.buildNotificationDetails(
        NotificationChannelType.taskReminders,
        color: color,
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            NotificationService._kActionTaskDone,
            'Done',
            cancelNotification: true,
            showsUserInterface: false,
          ),
          AndroidNotificationAction(
            NotificationService._kActionTaskSmartReschedule,
            'Smart Reschedule',
            cancelNotification: true,
            showsUserInterface: false,
          ),
        ],
      );
      final payload = jsonEncode({
        'action': NotificationService._kPayloadOpenTasks,
        'taskId': task.id,
      });
      await _zonedScheduleWithFallback(
        id: id,
        title: 'Task due',
        body: task.title,
        scheduledDate: scheduled,
        notificationDetails: details,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Failed to schedule single task reminder: $e');
    }
  }

  Future<void> _scheduleMorningDigest(List<Task> tasks, TimeOfDay start) async {
    final content = NotificationService.buildMorningDigestContent(tasks);
    if (content == null) {
      await _cancelPlatformId(NotificationService.morningDigestNotificationId);
      return;
    }
    if (!_pluginAvailable || _plugin == null) return;

    final now = tz.TZDateTime.now(tz.local);
    var nextStart = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      start.hour,
      start.minute,
    );
    if (!nextStart.isAfter(now)) {
      nextStart = nextStart.add(const Duration(days: 1));
    }

    try {
      await _zonedScheduleWithFallback(
        id: NotificationService.morningDigestNotificationId,
        title: content.title,
        body: content.body,
        scheduledDate: nextStart,
        notificationDetails: NotificationService.buildNotificationDetails(
          NotificationChannelType.taskDigest,
        ),
        payload: content.payload,
      );
    } catch (e) {
      debugPrint('Failed to schedule morning digest: $e');
    }
  }

  Future<void> _scheduleEveningPileupCheck(
    List<Task> tasks,
    TimeOfDay end,
  ) async {
    final ref = DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    int unfinishedCount = 0;

    for (final t in tasks) {
      if (t.archived || t.completed) continue;
      final due = effectiveDueDate(t, now: ref);
      if (due == null) continue;
      final localDue = due.toLocal();
      final day = DateTime(localDue.year, localDue.month, localDue.day);
      if (!day.isAfter(today)) {
        unfinishedCount++;
      }
    }

    if (unfinishedCount < 3) {
      await _cancelPlatformId(NotificationService.eveningPileupNotificationId);
      return;
    }
    if (!_pluginAvailable || _plugin == null) return;

    final now = tz.TZDateTime.now(tz.local);
    var nextEnd = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      end.hour,
      end.minute,
    );
    if (!nextEnd.isAfter(now)) {
      nextEnd = nextEnd.add(const Duration(days: 1));
    }

    try {
      await _zonedScheduleWithFallback(
        id: NotificationService.eveningPileupNotificationId,
        title: '$unfinishedCount tasks still open today',
        body: 'Tap to auto-balance unfinished tasks into lighter days.',
        scheduledDate: nextEnd,
        notificationDetails: NotificationService.buildNotificationDetails(
          NotificationChannelType.taskDigest,
        ),
        payload: jsonEncode({
          'action': NotificationService._kPayloadOpenTasksRebalance,
        }),
      );
    } catch (e) {
      debugPrint('Failed to schedule evening pile-up nudge: $e');
    }
  }

  Future<void> _ensureTaskHiveBoxesOpen() async {
    try {
      if (!Hive.isBoxOpen('tasks')) {
        await Hive.initFlutter();
      }
      await Future.wait([
        if (!Hive.isBoxOpen('tasks')) Hive.openBox('tasks'),
        if (!Hive.isBoxOpen('tasks_meta')) Hive.openBox('tasks_meta'),
        if (!Hive.isBoxOpen('history')) Hive.openBox('history'),
      ]);
    } catch (e) {
      debugPrint('Failed to open Hive boxes in notification handler: $e');
    }
  }

  String? _extractTaskId(NotificationResponse response) {
    final raw = response.payload;
    if (raw == null || raw.isEmpty) return null;
    try {
      if (raw.startsWith('{')) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        return map['taskId'] as String?;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _enqueueTaskSaveIfSyncEnabled(
    Task updated,
    Task previous,
  ) async {
    if (_prefs == null) return;
    final settings = SettingsRepository(_prefs!);
    if (settings.getSyncMode() == SyncMode.localOnly) return;
    final payload = updated.toMap();
    try {
      payload['_previous'] = previous.toMap();
    } catch (_) {}
    final op = QueueOp(
      type: QueueOpType.saveTask,
      id: updated.id,
      payload: payload,
    );
    final liveQueue = _liveWriteQueue;
    if (liveQueue != null) {
      liveQueue.enqueueOp(op);
      return;
    }
    final wq = WriteQueue(_prefs!);
    final uid = _prefs!.getString(NotificationService._kActiveUserIdKey);
    if (uid != null && uid.isNotEmpty) {
      wq.setUserId(uid);
    }
    wq.enqueueOp(op);
  }
}
