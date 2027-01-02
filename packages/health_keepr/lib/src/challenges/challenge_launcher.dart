import 'package:flutter/material.dart';

import '../contracts/health_data_store.dart';
import '../registry/health_mini_app.dart';
import 'contracts/challenge_calendar_sync.dart';
import 'contracts/challenge_reminder_scheduler.dart';
import 'storage/challenge_repository.dart';
import 'ui/challenge_today_screen.dart';

/// Registration & launch entrypoint for the local-first 75-day Challenges
/// mini-app inside HealthKeepr.
class ChallengeLauncher {
  ChallengeLauncher._();

  static const String moduleId = ChallengeRepository.moduleId;
  static const String moduleName = '75-Day Challenges';

  static ChallengeReminderScheduler? _defaultReminderScheduler;
  static ChallengeCalendarSyncAdapter? _defaultCalendarSync;

  /// Registers the host app's [ChallengeReminderScheduler] adapter.
  static void registerDefaultReminderScheduler(
    ChallengeReminderScheduler scheduler,
  ) {
    _defaultReminderScheduler = scheduler;
  }

  /// Registers the host app's optional read-only [ChallengeCalendarSyncAdapter].
  static void registerDefaultCalendarSync(
    ChallengeCalendarSyncAdapter adapter,
  ) {
    _defaultCalendarSync = adapter;
  }

  static ChallengeReminderScheduler? get defaultReminderScheduler =>
      _defaultReminderScheduler;

  static ChallengeCalendarSyncAdapter? get defaultCalendarSync =>
      _defaultCalendarSync;

  /// Builds the [HealthMiniApp] descriptor shown in `HealthKeeprHubScreen`.
  static HealthMiniApp descriptor({
    ChallengeReminderScheduler? reminderScheduler,
    ChallengeCalendarSyncAdapter? calendarSync,
  }) {
    return HealthMiniApp(
      id: moduleId,
      title: moduleName,
      subtitle: 'Offline ledger-only daily challenge tracker',
      icon: Icons.check_circle_outline_rounded,
      isInstalled: true,
      onLaunch: (context, store) => launch(
        context,
        store,
        reminderScheduler: reminderScheduler ?? _defaultReminderScheduler,
        calendarSync: calendarSync ?? _defaultCalendarSync,
      ),
    );
  }

  /// Opens [ChallengeTodayScreen] using the provided [store].
  static Future<void> launch(
    BuildContext context,
    HealthDataStore store, {
    ChallengeReminderScheduler? reminderScheduler,
    ChallengeCalendarSyncAdapter? calendarSync,
  }) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChallengeTodayScreen(
          store: store,
          reminderScheduler: reminderScheduler ?? _defaultReminderScheduler,
          calendarSync: calendarSync ?? _defaultCalendarSync,
        ),
      ),
    );
  }
}
