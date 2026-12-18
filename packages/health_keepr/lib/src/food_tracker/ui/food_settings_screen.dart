import 'dart:async';

import 'package:flutter/material.dart';

import '../../contracts/food_reminder_scheduler.dart';
import '../ai/on_device_llm_model_manager.dart';
import '../models/food_reminder_settings.dart';
import '../models/meal_type.dart';
import '../models/nutrition_targets.dart';
import '../storage/food_tracker_repository.dart';
import '../sync/nutrition_health_connect_gateway.dart';
import 'food_snap_theme.dart';

/// Combined Settings & On-Device AI screen for Food Snap & Tracker.
class FoodSettingsScreen extends StatefulWidget {
  const FoodSettingsScreen({
    super.key,
    required this.repository,
    required this.initialTargets,
    required this.llmModelManager,
    required this.healthConnectGateway,
    required this.isAndroid,
    required this.hcStatus,
    required this.hcSyncEnabled,
    required this.hcHasPermission,
    required this.hcPermissionDeclined,
    required this.onToggleHealthConnect,
    this.initialAdjustGoalWithActiveCalories = false,
    this.reminderScheduler,
    this.initialReminderSettings = const FoodReminderSettings(),
    this.initialRemindersEnabled = false,
    this.loggedMealTypesToday = const <MealType>{},
  });

  final FoodTrackerRepository repository;
  final NutritionTargets initialTargets;
  final OnDeviceLlmModelManager llmModelManager;
  final NutritionHealthConnectGateway healthConnectGateway;
  final bool isAndroid;
  final NutritionHealthConnectStatus hcStatus;
  final bool hcSyncEnabled;
  final bool hcHasPermission;
  final bool hcPermissionDeclined;
  final Future<bool> Function(bool value) onToggleHealthConnect;
  final bool initialAdjustGoalWithActiveCalories;
  final FoodReminderScheduler? reminderScheduler;
  final FoodReminderSettings initialReminderSettings;
  final bool initialRemindersEnabled;
  final Set<MealType> loggedMealTypesToday;

  @override
  State<FoodSettingsScreen> createState() => _FoodSettingsScreenState();
}

class _FoodSettingsScreenState extends State<FoodSettingsScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _kcalController;
  late final TextEditingController _zoneMinController;
  late final TextEditingController _zoneMaxController;
  late final TextEditingController _carbsController;
  late final TextEditingController _fatController;
  late final TextEditingController _proteinController;

  late NutritionHealthConnectStatus _hcStatus;
  late bool _hcSyncEnabled;
  late bool _hcHasPermission;
  late bool _hcPermissionDeclined;
  late bool _adjustGoalWithActiveCalories;
  late bool _remindersEnabled;
  late FoodReminderSettings _reminderSettings;
  String? _targetsError;
  bool _isSavingTargets = false;

  @override
  void initState() {
    super.initState();
    final t = widget.initialTargets;
    _kcalController = TextEditingController(
      text: t.dailyKcalGoal.round().toString(),
    );
    _zoneMinController = TextEditingController(
      text: t.kcalZoneMin.round().toString(),
    );
    _zoneMaxController = TextEditingController(
      text: t.kcalZoneMax.round().toString(),
    );
    _carbsController = TextEditingController(
      text: t.carbsGoalGrams.round().toString(),
    );
    _fatController = TextEditingController(
      text: t.fatGoalGrams.round().toString(),
    );
    _proteinController = TextEditingController(
      text: t.proteinGoalGrams.round().toString(),
    );

    _hcStatus = widget.hcStatus;
    _hcSyncEnabled = widget.hcSyncEnabled;
    _hcHasPermission = widget.hcHasPermission;
    _hcPermissionDeclined = widget.hcPermissionDeclined;
    _adjustGoalWithActiveCalories = widget.initialAdjustGoalWithActiveCalories;
    _remindersEnabled = widget.initialRemindersEnabled;
    _reminderSettings = widget.initialReminderSettings;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshHealthConnectState());
    }
  }

  Future<void> _refreshHealthConnectState() async {
    if (!widget.isAndroid) return;
    final status = await widget.healthConnectGateway.getSdkStatus();
    final hasPermission = status == NutritionHealthConnectStatus.available
        ? await widget.healthConnectGateway.hasWriteNutritionPermission()
        : false;
    if (!mounted) return;
    setState(() {
      _hcStatus = status;
      _hcHasPermission = hasPermission;
      if (hasPermission) {
        _hcPermissionDeclined = false;
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _kcalController.dispose();
    _zoneMinController.dispose();
    _zoneMaxController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    _proteinController.dispose();
    super.dispose();
  }

  double? _parsePositive(String raw) {
    final parsed = double.tryParse(raw.trim().replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
    return parsed;
  }

  Future<void> _saveTargets() async {
    final kcal = _parsePositive(_kcalController.text);
    final zoneMin = _parsePositive(_zoneMinController.text);
    final zoneMax = _parsePositive(_zoneMaxController.text);
    final carbs = _parsePositive(_carbsController.text);
    final fat = _parsePositive(_fatController.text);
    final protein = _parsePositive(_proteinController.text);

    if (kcal == null ||
        zoneMin == null ||
        zoneMax == null ||
        carbs == null ||
        fat == null ||
        protein == null) {
      setState(() {
        _targetsError = 'All target values must be positive numbers.';
      });
      return;
    }
    if (zoneMin > zoneMax) {
      setState(() {
        _targetsError =
            'On-target min kcal must be less than or equal to max kcal.';
      });
      return;
    }

    setState(() {
      _isSavingTargets = true;
      _targetsError = null;
    });
    try {
      await widget.repository.saveNutritionTargets(
        NutritionTargets(
          dailyKcalGoal: kcal,
          kcalZoneMin: zoneMin,
          kcalZoneMax: zoneMax,
          carbsGoalGrams: carbs,
          fatGoalGrams: fat,
          proteinGoalGrams: protein,
        ),
      );
      if (!mounted) return;
      setState(() {
        _isSavingTargets = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Daily targets saved.')));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSavingTargets = false;
        _targetsError = 'Could not save targets: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brightness = theme.brightness;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & On-Device AI')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: <Widget>[
          _buildDailyTargetsCard(theme, colorScheme),
          const SizedBox(height: 16),
          _buildOnDeviceAiCard(theme, colorScheme, brightness),
          const SizedBox(height: 16),
          _buildFoodRemindersCard(theme, colorScheme),
          const SizedBox(height: 16),
          _buildHealthConnectCard(theme, colorScheme, brightness),
        ],
      ),
    );
  }

  Future<void> _toggleRemindersEnabled(bool value) async {
    setState(() {
      _remindersEnabled = value;
    });
    final scheduler = widget.reminderScheduler;
    if (scheduler == null) return;
    await scheduler.setFoodRemindersEnabled(value);
    if (value) {
      await scheduler.syncFoodReminders(
        settings: _reminderSettings,
        loggedMealTypesToday: widget.loggedMealTypesToday,
      );
    } else {
      await scheduler.cancelAllFoodReminders();
    }
  }

  Future<void> _updateMealReminder(
    MealType mealType,
    MealReminderConfig updatedConfig,
  ) async {
    final nextSettings = _reminderSettings.withMealConfig(
      mealType,
      updatedConfig,
    );
    setState(() {
      _reminderSettings = nextSettings;
    });
    await widget.repository.saveFoodReminderSettings(nextSettings);
    if (_remindersEnabled) {
      await widget.reminderScheduler?.syncFoodReminders(
        settings: nextSettings,
        loggedMealTypesToday: widget.loggedMealTypesToday,
      );
    }
  }

  Future<void> _pickMealReminderTime(
    MealType mealType,
    MealReminderConfig current,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (picked == null || !mounted) return;
    await _updateMealReminder(
      mealType,
      current.copyWith(hour: picked.hour, minute: picked.minute),
    );
  }

  Widget _buildFoodRemindersCard(ThemeData theme, ColorScheme colorScheme) {
    final slots = <(MealType, String, MealReminderConfig)>[
      (MealType.breakfast, 'Breakfast', _reminderSettings.breakfast),
      (MealType.lunch, 'Lunch', _reminderSettings.lunch),
      (MealType.dinner, 'Dinner', _reminderSettings.dinner),
    ];

    return Container(
      decoration: FoodSnapTheme.cardDecoration(colorScheme, elevated: true),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.notifications_active_outlined,
                color: colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Food Log Reminders',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Skip today automatically once a meal is logged',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _remindersEnabled,
                onChanged: _toggleRemindersEnabled,
              ),
            ],
          ),
          if (_remindersEnabled) ...<Widget>[
            const SizedBox(height: 12),
            ...slots.map((entry) {
              final (mealType, label, cfg) = entry;
              final timeText = MaterialLocalizations.of(
                context,
              ).formatTimeOfDay(TimeOfDay(hour: cfg.hour, minute: cfg.minute));
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: <Widget>[
                    Checkbox(
                      value: cfg.enabled,
                      onChanged: (checked) {
                        if (checked == null) return;
                        unawaited(
                          _updateMealReminder(
                            mealType,
                            cfg.copyWith(enabled: checked),
                          ),
                        );
                      },
                    ),
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cfg.enabled
                              ? colorScheme.onSurface
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.access_time, size: 16),
                      label: Text(timeText),
                      onPressed: cfg.enabled
                          ? () =>
                                unawaited(_pickMealReminderTime(mealType, cfg))
                          : null,
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildDailyTargetsCard(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      decoration: FoodSnapTheme.cardDecoration(colorScheme, elevated: true),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.flag_rounded, color: colorScheme.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                'Daily Targets',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _kcalController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Calorie target',
              suffixText: 'kcal',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _zoneMinController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Zone min',
                    suffixText: 'kcal',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _zoneMaxController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Zone max',
                    suffixText: 'kcal',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _carbsController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Carbs',
                    suffixText: 'g',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _fatController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Fat',
                    suffixText: 'g',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _proteinController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Protein',
                    suffixText: 'g',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          if (_targetsError != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              _targetsError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSavingTargets ? null : _saveTargets,
              child: Text(_isSavingTargets ? 'Saving...' : 'Save Targets'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOnDeviceAiCard(
    ThemeData theme,
    ColorScheme colorScheme,
    Brightness brightness,
  ) {
    return ListenableBuilder(
      listenable: widget.llmModelManager,
      builder: (context, _) {
        final manager = widget.llmModelManager;
        final state = manager.state;
        final progress = manager.progress;
        final readyColor = FoodSnapTheme.statusColorForDark(
          FoodSnapTheme.success,
          brightness,
        );
        final statusLabel = switch (state) {
          LlmModelState.ready => 'Ready',
          LlmModelState.downloading => '${(progress * 100).round()}%',
          LlmModelState.notDownloaded => 'Deleted',
          LlmModelState.error => 'Error',
        };
        final statusColor = switch (state) {
          LlmModelState.ready => readyColor,
          LlmModelState.downloading => colorScheme.primary,
          LlmModelState.notDownloaded => colorScheme.onSurfaceVariant,
          LlmModelState.error => colorScheme.error,
        };

        return Container(
          decoration: FoodSnapTheme.cardDecoration(colorScheme, elevated: true),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.auto_awesome_rounded,
                    color: colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'On-Device Nutrition AI',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Offline compound meal & label parser',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      statusLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildInfoRow(
                theme,
                colorScheme,
                'Classifier',
                'AIY Food V1 (2,024 classes)',
              ),
              const SizedBox(height: 6),
              _buildInfoRow(
                theme,
                colorScheme,
                'Estimator',
                state == LlmModelState.ready
                    ? 'Built-in + Local LLM'
                    : 'Local Catalog only',
              ),
              if (state == LlmModelState.downloading) ...<Widget>[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: progress > 0 ? progress : null),
              ],
              if (state == LlmModelState.error &&
                  manager.errorMessage != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  manager.errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  if (state != LlmModelState.downloading)
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => unawaited(manager.downloadModel()),
                        child: Text(
                          state == LlmModelState.ready
                              ? 'Restore Model'
                              : 'Download Model',
                        ),
                      ),
                    ),
                  if (state == LlmModelState.ready) ...<Widget>[
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => unawaited(manager.deleteModel()),
                        child: const Text('Delete Model'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHealthConnectCard(
    ThemeData theme,
    ColorScheme colorScheme,
    Brightness brightness,
  ) {
    final canEnable =
        widget.isAndroid && _hcStatus == NutritionHealthConnectStatus.available;
    final switchValue = canEnable && _hcSyncEnabled && _hcHasPermission;
    final grantedColor = FoodSnapTheme.statusColorForDark(
      FoodSnapTheme.success,
      brightness,
    );

    final String permissionText;
    final Color permissionColor;
    if (!widget.isAndroid ||
        _hcStatus == NutritionHealthConnectStatus.unavailable) {
      permissionText = 'Unavailable';
      permissionColor = colorScheme.onSurfaceVariant;
    } else if (_hcStatus ==
        NutritionHealthConnectStatus.providerUpdateRequired) {
      permissionText = 'Update required';
      permissionColor = FoodSnapTheme.statusColorForDark(
        FoodSnapTheme.warning,
        brightness,
      );
    } else if (_hcHasPermission) {
      permissionText = 'Granted';
      permissionColor = grantedColor;
    } else if (_hcPermissionDeclined) {
      permissionText = 'Declined';
      permissionColor = colorScheme.error;
    } else {
      permissionText = 'Not granted';
      permissionColor = colorScheme.onSurfaceVariant;
    }

    return Container(
      decoration: FoodSnapTheme.cardDecoration(colorScheme, elevated: true),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.favorite_rounded,
                color: colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Health Connect Sync',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Sync meals & active calories bidirectionally',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: switchValue,
                onChanged: canEnable
                    ? (value) async {
                        final granted = await widget.onToggleHealthConnect(
                          value,
                        );
                        if (!mounted) return;
                        setState(() {
                          _hcSyncEnabled = value ? granted : false;
                          _hcHasPermission = granted || _hcHasPermission;
                          _hcPermissionDeclined = value && !granted;
                        });
                      }
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                'Permissions: Nutrition & active calories',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: permissionColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  permissionText,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: permissionColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (switchValue) ...<Widget>[
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Add active calories to daily goal',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        'Increase daily calorie budget by Health Connect active energy',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _adjustGoalWithActiveCalories,
                  onChanged: (value) async {
                    setState(() => _adjustGoalWithActiveCalories = value);
                    await widget.repository.saveAdjustGoalWithActiveCalories(
                      value,
                    );
                  },
                ),
              ],
            ),
          ],
          if (widget.isAndroid &&
              _hcStatus !=
                  NutritionHealthConnectStatus.unavailable) ...<Widget>[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  unawaited(
                    widget.healthConnectGateway.openHealthConnectSettings(),
                  );
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Open Health Connect Settings'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    ThemeData theme,
    ColorScheme colorScheme,
    String label,
    String value,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
