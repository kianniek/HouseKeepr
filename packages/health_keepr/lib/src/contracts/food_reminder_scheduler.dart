import '../food_tracker/models/food_reminder_settings.dart';
import '../food_tracker/models/meal_type.dart';

/// Contract for scheduling and cancelling OS-level food log reminders.
abstract class FoodReminderScheduler {
  /// Returns whether food log reminders are currently enabled.
  Future<bool> isFoodRemindersEnabled();

  /// Persists whether food log reminders are enabled.
  Future<void> setFoodRemindersEnabled(bool enabled);

  /// Returns whether the one-time contextual opt-in prompt has been shown.
  Future<bool> wasFoodRemindersPrompted();

  /// Marks the one-time contextual opt-in prompt as shown.
  Future<void> markFoodRemindersPrompted();

  /// Synchronizes scheduled meal-time reminders, skipping today for any
  /// [MealType] already present in [loggedMealTypesToday].
  Future<void> syncFoodReminders({
    required FoodReminderSettings settings,
    required Set<MealType> loggedMealTypesToday,
  });

  /// Cancels all pending food log reminder notifications.
  Future<void> cancelAllFoodReminders();
}
