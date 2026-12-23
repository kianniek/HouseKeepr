import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Brightness, Color, ThemeMode;
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/widget_settings.dart';
import '../models/coffee_recipe.dart';
import '../models/grocery_item.dart';
import '../models/medication.dart';
import '../repositories/local_medication_repository.dart';
import '../ui/common/app_theme.dart';
import 'theme_controller.dart';
import 'weather_service.dart';

/// Service that bridges Flutter's ShoppingCubit state to the Android home-screen
/// widget via [home_widget].
///
/// Call [updateWidget] whenever the grocery list changes.
/// Call [processPendingToggles] on app resume to reconcile any toggles
/// the user made from the widget while the app was backgrounded.
class WidgetService {
  WidgetService._();
  static final WidgetService instance = WidgetService._();

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Debounce timer (300 ms) to avoid rapid sequential writes.
  Timer? _debounceTimer;
  static const _debounceDuration = Duration(milliseconds: 300);

  /// The Android widget provider class name (fully qualified).
  static const _androidWidgetName = 'ShoppingListWidget';
  static const _coffeeWidgetName = 'CoffeeWidget';
  static const _pillWidgetName = 'PillWidget';
  static const _weatherWidgetName = 'WeatherWidget';

  /// Key used in SharedPreferences / HomeWidget data store.
  static const _dataKey = 'shopping_list_data';
  static const _pendingTogglesKey = 'pending_toggles';
  static const _coffeeRecipeKey = 'coffee_recipe_data';
  static const _pillDataKey = 'pill_widget_data';
  static const _pillPendingTogglesKey = 'pill_pending_toggles';
  static const _weatherDataKey = 'weather_widget_data';
  static const _weatherLocationKey = 'weather_widget_location';

  /// Initialize home_widget configuration.
  Future<void> init() async {
    // `home_widget` is not implemented on web/desktop; avoid calling it there.
    // App Group ID is only relevant on iOS.
    if (!_isIOS) return;
    try {
      await HomeWidget.setAppGroupId('group.com.kianhamidi.housekeepr');
    } catch (e) {
      debugPrint('WidgetService: failed to init home_widget: $e');
    }
  }

  /// Push the current grocery items to the widget data store with a 300 ms
  /// debounce. Subsequent calls within the window replace the pending write.
  void updateWidget(List<GroceryItem> items) {
    if (!_isAndroid) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounceDuration, () async {
      await _writeAndRefresh(items);
    });
  }

  /// Immediately push items and refresh the widget (skips debounce).
  Future<void> updateWidgetImmediate(List<GroceryItem> items) async {
    if (!_isAndroid) return;
    _debounceTimer?.cancel();
    await _writeAndRefresh(items);
  }

  Future<WidgetSettings> _loadWidgetSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return WidgetSettingsRepository(prefs).load();
    } catch (_) {
      return const WidgetSettings();
    }
  }

  /// Sync [settings] to Android's HomeWidgetPreferences and refresh all widgets.
  Future<void> applyWidgetSettings(WidgetSettings settings) async {
    if (!_isAndroid) return;
    try {
      await Future.wait([
        HomeWidget.saveWidgetData<bool>(
          WidgetSettingsRepository.pillHideUnusedTogglesKey,
          settings.pillHideUnusedToggles,
        ),
        HomeWidget.saveWidgetData<String>(
          WidgetSettingsRepository.pillWidgetTitleKey,
          settings.pillWidgetTitle,
        ),
        HomeWidget.saveWidgetData<bool>(
          WidgetSettingsRepository.pillShowDoseCountKey,
          settings.pillShowDoseCount,
        ),
        HomeWidget.saveWidgetData<bool>(
          WidgetSettingsRepository.shoppingHideCheckedKey,
          settings.shoppingHideChecked,
        ),
        HomeWidget.saveWidgetData<bool>(
          WidgetSettingsRepository.shoppingShowItemCountKey,
          settings.shoppingShowItemCount,
        ),
        HomeWidget.saveWidgetData<bool>(
          WidgetSettingsRepository.coffeeIncludeCustomRecipesKey,
          settings.coffeeIncludeCustomRecipes,
        ),
        HomeWidget.saveWidgetData<bool>(
          WidgetSettingsRepository.coffeeShowSubtitleKey,
          settings.coffeeShowSubtitle,
        ),
      ]);

      await syncThemeToWidgets(settingsOverride: settings);

      await Future.wait([
        HomeWidget.updateWidget(androidName: _pillWidgetName),
        HomeWidget.updateWidget(androidName: _androidWidgetName),
        HomeWidget.updateWidget(androidName: _coffeeWidgetName),
        HomeWidget.updateWidget(androidName: _weatherWidgetName),
      ]);
    } catch (e) {
      debugPrint('WidgetService: failed to apply widget settings: $e');
    }
  }

  /// Syncs the resolved widget theme palette and mode to Android widgets.
  Future<void> syncThemeToWidgets({
    AppThemeType? appTheme,
    ThemeMode? appMode,
    WidgetSettings? settingsOverride,
  }) async {
    if (!_isAndroid) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final settings =
          settingsOverride ?? WidgetSettingsRepository(prefs).load();

      final resolvedThemeName = settings.widgetFollowAppTheme
          ? (appTheme?.name ?? ThemeController.instance.currentTheme.name)
          : settings.widgetThemeType;

      final resolvedModeName = settings.widgetFollowAppTheme
          ? (appMode?.name ?? ThemeController.instance.themeMode.name)
          : settings.widgetThemeMode;

      final controller = ThemeController.instance;
      final useDynamic =
          resolvedThemeName == AppThemeType.dynamic.name &&
          controller.isDynamicSupported;
      final useCustom = resolvedThemeName == AppThemeType.custom.name;
      final Map<String, int> lightColors;
      final Map<String, int> darkColors;
      if (useDynamic) {
        lightColors = AppThemePalette.widgetColorsMapFromScheme(
          controller.dynamicLightScheme!,
        );
        darkColors = AppThemePalette.widgetColorsMapFromScheme(
          controller.dynamicDarkScheme!,
        );
      } else if (useCustom) {
        final seed = settings.widgetFollowAppTheme
            ? controller.customColor
            : Color(settings.widgetCustomColor);
        lightColors = AppThemePalette.widgetColorsMapFromScheme(
          AppThemePalette.schemeFromSeed(seed, Brightness.light),
        );
        darkColors = AppThemePalette.widgetColorsMapFromScheme(
          AppThemePalette.schemeFromSeed(seed, Brightness.dark),
        );
      } else {
        final palette = AppThemePalette.forName(resolvedThemeName);
        lightColors = palette.toWidgetColorsMap(Brightness.light);
        darkColors = palette.toWidgetColorsMap(Brightness.dark);
      }

      await Future.wait([
        HomeWidget.saveWidgetData<String>(
          'widget_theme_type',
          resolvedThemeName,
        ),
        HomeWidget.saveWidgetData<String>(
          'widget_theme_mode',
          resolvedModeName,
        ),
        HomeWidget.saveWidgetData<String>(
          'widget_theme_colors_light',
          jsonEncode(lightColors),
        ),
        HomeWidget.saveWidgetData<String>(
          'widget_theme_colors_dark',
          jsonEncode(darkColors),
        ),
      ]);

      await Future.wait([
        HomeWidget.updateWidget(androidName: _pillWidgetName),
        HomeWidget.updateWidget(androidName: _androidWidgetName),
        HomeWidget.updateWidget(androidName: _coffeeWidgetName),
        HomeWidget.updateWidget(androidName: _weatherWidgetName),
      ]);
    } catch (e) {
      debugPrint('WidgetService: failed to sync widget theme: $e');
    }
  }

  Future<void> updateCoffeeWidget(
    CoffeeRecipe recipe, {
    Iterable<CoffeeRecipe> availableRecipes = const [],
  }) async {
    if (!_isAndroid) return;
    try {
      final settings = await _loadWidgetSettings();
      final builtInIds = CoffeeRegistry.recipes.map((r) => r.id).toSet();
      final filtered = settings.coffeeIncludeCustomRecipes
          ? availableRecipes.toList()
          : availableRecipes.where((r) => builtInIds.contains(r.id)).toList();
      final recipesForWidget = filtered.isEmpty ? [recipe] : filtered;

      await HomeWidget.saveWidgetData<bool>(
        WidgetSettingsRepository.coffeeIncludeCustomRecipesKey,
        settings.coffeeIncludeCustomRecipes,
      );
      await HomeWidget.saveWidgetData<bool>(
        WidgetSettingsRepository.coffeeShowSubtitleKey,
        settings.coffeeShowSubtitle,
      );
      await HomeWidget.saveWidgetData<String>(
        _coffeeRecipeKey,
        CoffeeRegistry.encodeForWidget(recipe, recipesForWidget),
      );
      await HomeWidget.updateWidget(androidName: _coffeeWidgetName);
    } catch (e) {
      debugPrint('WidgetService: failed to update coffee widget: $e');
    }
  }

  /// Push medication schedule summary to the PillWidget RemoteViews.
  Future<void> updateMedicationWidget(
    WidgetDoseSummary summary, {
    String? title,
  }) async {
    if (!_isAndroid) return;
    try {
      final settings = await _loadWidgetSettings();
      final resolvedTitle = title ?? settings.pillWidgetTitle;
      final widgetData = {
        'title': resolvedTitle,
        'dateKey': Medication.dateToKey(summary.date),
        'hasMorning': summary.hasMorningDoses,
        'morningTaken': summary.isMorningTaken,
        'hasEvening': summary.hasEveningDoses,
        'eveningTaken': summary.isEveningTaken,
        'morningCount': summary.morningDoses.length,
        'eveningCount': summary.eveningDoses.length,
      };

      await Future.wait([
        HomeWidget.saveWidgetData<bool>(
          WidgetSettingsRepository.pillHideUnusedTogglesKey,
          settings.pillHideUnusedToggles,
        ),
        HomeWidget.saveWidgetData<String>(
          WidgetSettingsRepository.pillWidgetTitleKey,
          resolvedTitle,
        ),
        HomeWidget.saveWidgetData<bool>(
          WidgetSettingsRepository.pillShowDoseCountKey,
          settings.pillShowDoseCount,
        ),
        HomeWidget.saveWidgetData<String>(
          _pillDataKey,
          json.encode(widgetData),
        ),
      ]);
      await HomeWidget.updateWidget(androidName: _pillWidgetName);
    } catch (e) {
      debugPrint('WidgetService: failed to update pill widget: $e');
    }
  }

  /// Process any pending pill slot toggles performed from the widget while the app was backgrounded.
  Future<void> processPendingPillToggles(
    LocalMedicationRepository repository,
  ) async {
    if (!_isAndroid) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final data = await HomeWidget.getWidgetData<String>(
        _pillPendingTogglesKey,
      );
      if (data == null || data.isEmpty) return;

      // Clear pending queue
      await HomeWidget.saveWidgetData<String>(_pillPendingTogglesKey, '');

      await reconcilePendingPillTogglesData(data, repository);

      final freshSummary = await repository.getWidgetSummary(DateTime.now());
      await updateMedicationWidget(freshSummary);
    } catch (e) {
      debugPrint('WidgetService: failed to process pending pill toggles: $e');
    }
  }

  /// Reconciles raw pending pill toggle entries (`slot:taken[:YYYY-MM-DD]`)
  /// into [repository].
  @visibleForTesting
  Future<void> reconcilePendingPillTogglesData(
    String data,
    LocalMedicationRepository repository, {
    DateTime? now,
  }) async {
    final actions = data.split(',').where((s) => s.isNotEmpty);
    final fallbackDate = now ?? DateTime.now();

    for (final action in actions) {
      final parts = action.split(':');
      if (parts.isEmpty) continue;
      final slotName = parts[0];
      final isTaken = parts.length > 1
          ? parts[1].toLowerCase() == 'true'
          : true;
      final targetDate = parts.length > 2
          ? (DateTime.tryParse(parts[2]) ?? fallbackDate)
          : fallbackDate;
      final status = isTaken ? DoseStatus.taken : DoseStatus.pending;

      if (slotName == 'morning') {
        await repository.setSlotDosesStatus(
          date: targetDate,
          slot: TimeOfDaySlot.morning,
          status: status,
        );
      } else if (slotName == 'evening') {
        await repository.setSlotDosesStatus(
          date: targetDate,
          slot: TimeOfDaySlot.evening,
          status: status,
        );
      }
    }
  }

  Future<void> _writeAndRefresh(List<GroceryItem> items) async {
    if (!_isAndroid) return;
    try {
      // Preserve any widget toggles that Flutter has not yet reconciled so
      // writing shopping_list_data never overwrites a pending tap.
      final pendingRaw = await HomeWidget.getWidgetData<String>(
        _pendingTogglesKey,
      );
      final pendingToggleCounts = <String, int>{};
      if (pendingRaw != null && pendingRaw.isNotEmpty) {
        for (final id in pendingRaw.split(',')) {
          if (id.isNotEmpty) {
            pendingToggleCounts[id] = (pendingToggleCounts[id] ?? 0) + 1;
          }
        }
      }

      // Serialize the items to a JSON array of lightweight maps.
      // Soft-deleted items (tombstones kept for "Recently Deleted") are hidden.
      final widgetData = items
          .where((item) => !item.isDeleted && !item.isRecipe)
          .map((item) {
            final shouldFlip = (pendingToggleCounts[item.id] ?? 0).isOdd;
            final isChecked = shouldFlip ? !item.checked : item.checked;
            final checkedAt = isChecked
                ? (item.checkedAt?.toIso8601String() ??
                      DateTime.now().toIso8601String())
                : null;
            final trimmedUnit = item.unit?.trim();
            return {
              'id': item.id,
              'name': item.name,
              'quantity': item.quantity,
              if (trimmedUnit != null && trimmedUnit.isNotEmpty)
                'unit': trimmedUnit,
              'checked': isChecked,
              'createdAt': item.createdAt.toIso8601String(),
              'checkedAt': checkedAt,
            };
          })
          .toList();

      final jsonString = json.encode(widgetData);
      await HomeWidget.saveWidgetData<String>(_dataKey, jsonString);

      // Tell Android to refresh the widget.
      await HomeWidget.updateWidget(androidName: _androidWidgetName);
    } catch (e) {
      debugPrint('WidgetService: failed to update widget: $e');
    }
  }

  /// Read any pending toggle actions that the widget performed while the app
  /// was in the background, and return their item IDs.
  ///
  /// After reading, the pending list is cleared.
  Future<List<String>> processPendingToggles() async {
    if (!_isAndroid) return [];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final data = await HomeWidget.getWidgetData<String>(_pendingTogglesKey);
      if (data == null || data.isEmpty) return [];

      // Clear the pending toggles.
      await HomeWidget.saveWidgetData<String>(_pendingTogglesKey, '');

      // Split comma-separated IDs.
      return data.split(',').where((id) => id.isNotEmpty).toList();
    } catch (e) {
      debugPrint('WidgetService: failed to process pending toggles: $e');
      return [];
    }
  }

  /// Push current weather location and forecast data to the Android WeatherWidget.
  Future<void> updateWeatherWidget({
    required WeatherLocation location,
    WeatherForecast? forecast,
    bool useFahrenheit = false,
  }) async {
    if (!_isAndroid) return;
    try {
      final saves = <Future<bool?>>[
        HomeWidget.saveWidgetData<String>(
          _weatherLocationKey,
          jsonEncode(location.toJson()),
        ),
      ];

      if (forecast != null) {
        final now = DateTime.now();
        final currentHour = DateTime(now.year, now.month, now.day, now.hour);
        final upcomingHourly = forecast.hourly
            .where((entry) => !entry.time.isBefore(currentHour))
            .take(5)
            .map((entry) => entry.toJson())
            .toList();

        final payload = {
          'location': location.toJson(),
          'currentTemperature': forecast.currentTemperature,
          'currentWeatherCode': forecast.currentWeatherCode,
          'apparentTemperature': forecast.apparentTemperature,
          'relativeHumidity': forecast.relativeHumidity,
          'windSpeed': forecast.windSpeed,
          'hourly': upcomingHourly,
          'daily': forecast.daily
              .take(5)
              .map((entry) => entry.toJson())
              .toList(),
          'useFahrenheit': useFahrenheit,
          'updatedAtMs': now.millisecondsSinceEpoch,
        };
        saves.add(
          HomeWidget.saveWidgetData<String>(
            _weatherDataKey,
            jsonEncode(payload),
          ),
        );
      }

      await Future.wait(saves);
      await HomeWidget.updateWidget(androidName: _weatherWidgetName);
    } catch (e) {
      debugPrint('WidgetService: failed to update weather widget: $e');
    }
  }

  /// Cancel any pending debounce timer (e.g. on dispose).
  void dispose() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
  }
}
