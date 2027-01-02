import '../models/challenge_goal_reminder_slot.dart';
import '../models/challenge_reminder_settings.dart';

/// Contract for scheduling and cancelling OS-level daily check-in and smart
/// per-goal reminders for active challenges.
abstract class ChallengeReminderScheduler {
  /// Synchronizes the single global daily challenge check-in reminder with [settings].
  ///
  /// When [settings.enabled] is `false`, any pending reminder is cancelled.
  /// Implementations may skip today's alert if [allActiveCompletedToday] is `true`.
  Future<void> syncChallengeReminder({
    required ChallengeReminderSettings settings,
    required bool allActiveCompletedToday,
    required int activeRunCount,
  });

  /// Synchronizes coalesced per-goal reminder slots across active challenges.
  Future<void> syncChallengeGoalReminders(
    List<ChallengeGoalReminderSlot> slots,
  );

  /// Cancels any pending challenge check-in reminder notification.
  Future<void> cancelChallengeReminder();
}
