import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../contracts/food_reminder_scheduler.dart';
import '../../contracts/health_data_store.dart';
import '../../storage/local_health_data_store.dart';
import '../ai/food_ocr_parser.dart';
import '../ai/nutrition_estimator.dart';
import '../ai/on_device_llm_model_manager.dart';
import '../food_tracker_launcher.dart';
import '../food_tracker_strings.dart';
import '../ml/food_classifier.dart';
import '../ml/food_text_recognizer.dart';
import '../ml/image_preprocessor.dart';
import '../ml/nutrition_catalog.dart';
import '../ml/nutrition_mapper.dart';
import '../models/daily_nutrition_summary.dart';
import '../models/food_prediction.dart';
import '../models/food_recognition_result.dart';
import '../models/food_reminder_settings.dart';
import '../models/hydration_entry.dart';
import '../models/meal_log.dart';
import '../models/meal_type.dart';
import '../models/nutrition_food.dart';
import '../models/nutrition_targets.dart';
import '../models/saved_meal_template.dart';
import '../pipeline/depth_map_provider.dart';
import '../pipeline/food_input_router.dart';
import '../pipeline/label_ocr_provider.dart';
import '../pipeline/nutrition_database_client.dart';
import '../pipeline/portion_estimator.dart';
import '../pipeline/vision_provider.dart';
import '../storage/food_tracker_repository.dart';
import '../sync/nutrition_health_connect_gateway.dart';
import 'food_confirmation_sheet.dart';
import 'food_settings_screen.dart';
import 'food_snap_theme.dart';
import 'food_trends_screen.dart';
import 'manual_food_add_sheet.dart';
import 'saved_meal_templates_sheet.dart';

part 'food_tracker_dialogs.dart';
part 'food_tracker_progress_bars.dart';

/// Daily Food Snap & Calorie Tracker screen.
///
/// Stores all meals locally via [FoodTrackerRepository] (creating and closing
/// its own [LocalHealthDataStore] when [store] is omitted), supports offline
/// photo recognition with host-supplied cropping, and optionally syncs logged
/// nutrition to Android Health Connect when available and permitted.
class FoodTrackerScreen extends StatefulWidget {
  const FoodTrackerScreen({
    super.key,
    this.store,
    this.cropper,
    this.classifier,
    this.imagePicker,
    this.barcodeScanner,
    this.databaseClient,
    this.depthMapProvider,
    this.healthConnectGateway,
    this.catalog,
    this.estimator,
    this.llmModelManager,
    this.textRecognizer,
    this.imageBytesLoader,
    this.reminderScheduler,
  });

  final HealthDataStore? store;
  final FoodPlateCropper? cropper;
  final FoodClassifier? classifier;
  final FoodImageSourcePicker? imagePicker;
  final FoodBarcodeScanner? barcodeScanner;
  final NutritionDatabaseClient? databaseClient;
  final DepthMapProvider? depthMapProvider;
  final NutritionHealthConnectGateway? healthConnectGateway;
  final NutritionCatalog? catalog;
  final NutritionEstimator? estimator;
  final OnDeviceLlmModelManager? llmModelManager;
  final FoodTextRecognizer? textRecognizer;
  final Future<Uint8List> Function(String imagePath)? imageBytesLoader;
  final FoodReminderScheduler? reminderScheduler;

  @override
  State<FoodTrackerScreen> createState() => _FoodTrackerScreenState();
}

class _FoodTrackerScreenState extends State<FoodTrackerScreen>
    with WidgetsBindingObserver {
  late final HealthDataStore _store;
  late final bool _ownsStore;
  late final FoodTrackerRepository _repository;
  late final NutritionHealthConnectGateway _healthConnectGateway;
  late final OnDeviceLlmModelManager _llmModelManager;
  late final bool _ownsLlmModelManager;

  FoodClassifier? _ownedClassifier;
  FoodReminderScheduler? _reminderScheduler;
  FoodReminderSettings _reminderSettings = const FoodReminderSettings();
  bool _remindersEnabled = false;
  bool _promptCheckScheduled = false;
  NutritionCatalog? _catalog;
  List<String> _favoriteFoodIds = const <String>[];
  List<String> _recentFoodIds = const <String>[];

  DateTime _selectedDate = _dateOnly(DateTime.now());
  int _dateTransitionDirection = 1;
  DailyNutritionSummary? _summary;
  DailyHydrationSummary? _hydrationSummary;
  HydrationEntry? _lastHydrationEntry;
  final TextEditingController _quickLogController = TextEditingController();
  bool _isQuickLogging = false;
  bool _isLoading = true;
  bool _isSnapping = false;
  String? _loadError;

  NutritionHealthConnectStatus _hcStatus =
      NutritionHealthConnectStatus.unavailable;
  bool _hcHasPermission = false;
  bool _hcHasReadPermission = false;
  bool _hcSyncEnabled = false;
  bool _hcPermissionDeclined = false;
  bool _isSyncingHealthConnect = false;
  bool _isPullSyncing = false;
  double _syncProgress = 0.0;
  bool _adjustGoalWithActiveCalories = false;

  bool get _canSyncToHealthConnect =>
      _isAndroid &&
      _hcStatus == NutritionHealthConnectStatus.available &&
      _hcSyncEnabled &&
      _hcHasPermission;

  bool get _canReadFromHealthConnect =>
      _isAndroid &&
      _hcStatus == NutritionHealthConnectStatus.available &&
      _hcSyncEnabled &&
      _hcHasReadPermission;

  static DateTime _dateOnly(DateTime dt) {
    final local = dt.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _ownsStore = widget.store == null;
    _store = widget.store ?? LocalHealthDataStore();
    _repository = FoodTrackerRepository(_store);
    _catalog = widget.catalog;
    _ownsLlmModelManager = widget.llmModelManager == null;
    _llmModelManager = widget.llmModelManager ?? OnDeviceLlmModelManager();
    _healthConnectGateway =
        widget.healthConnectGateway ??
        MethodChannelNutritionHealthConnectGateway();
    _reminderScheduler =
        widget.reminderScheduler ??
        FoodTrackerLauncher.defaultReminderScheduler;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadInitialData());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshHealthConnectAndSync());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _quickLogController.dispose();
    final ownedClassifier = _ownedClassifier;
    _ownedClassifier = null;
    if (ownedClassifier != null) {
      unawaited(ownedClassifier.dispose());
    }
    if (_ownsLlmModelManager) {
      _llmModelManager.dispose();
    }
    if (_ownsStore) {
      unawaited(_store.close());
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final catalogFuture = _ensureCatalog();
      final summaryFuture = _repository.loadDailySummary(_selectedDate);
      final syncEnabledFuture = _repository.loadHealthConnectSyncEnabled();
      final adjustGoalFuture = _repository.loadAdjustGoalWithActiveCalories();
      final hcStatusFuture = _healthConnectGateway.getSdkStatus();
      final favoritesFuture = _repository.loadFavoriteFoodIds();
      final recentsFuture = _repository.loadRecentFoodIds();
      final reminderSettingsFuture = _repository.loadFoodReminderSettings();
      final remindersEnabledFuture =
          _reminderScheduler?.isFoodRemindersEnabled() ??
          Future<bool>.value(false);
      unawaited(_llmModelManager.refreshStatus());

      final catalog = await catalogFuture;
      final summary = await summaryFuture;
      final hydration = await _repository.loadDailyHydrationSummary(
        _selectedDate,
      );
      final syncEnabled = await syncEnabledFuture;
      final adjustGoal = await adjustGoalFuture;
      final hcStatus = await hcStatusFuture;
      final favoriteIds = await favoritesFuture;
      final recentIds = await recentsFuture;
      final reminderSettings = await reminderSettingsFuture;
      final remindersEnabled = await remindersEnabledFuture;

      var hasPermission = false;
      var hasReadPermission = false;
      if (_isAndroid && hcStatus == NutritionHealthConnectStatus.available) {
        hasPermission = await _healthConnectGateway
            .hasWriteNutritionPermission();
        hasReadPermission = await _healthConnectGateway
            .hasReadNutritionAndActivityPermissions();
      }

      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _summary = summary;
        _hydrationSummary = hydration;
        _hcSyncEnabled = syncEnabled;
        _adjustGoalWithActiveCalories = adjustGoal;
        _hcStatus = hcStatus;
        _hcHasPermission = hasPermission;
        _hcHasReadPermission = hasReadPermission;
        _favoriteFoodIds = favoriteIds;
        _recentFoodIds = recentIds;
        _reminderSettings = reminderSettings;
        _remindersEnabled = remindersEnabled;
        _isLoading = false;
      });
      unawaited(_syncFoodReminders());
      _scheduleOneTimeReminderPrompt();
      if (_canSyncToHealthConnect || _canReadFromHealthConnect) {
        unawaited(_syncBidirectionalHealthConnect(date: _selectedDate));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Could not load nutrition data: $error';
        _isLoading = false;
      });
    }
  }

  Future<NutritionCatalog> _ensureCatalog() async {
    final existing = _catalog;
    if (existing != null) return existing;
    final loaded = await NutritionCatalog.loadFromAsset();
    final customFoods = await _repository.loadCustomFoods();
    final cachedFoods = await _repository.loadCachedDatabaseFoods();
    final merged = loaded.mergeFoods(<NutritionFood>[
      ...customFoods,
      ...cachedFoods,
    ]);
    _catalog = merged;
    return merged;
  }

  Future<void> _reloadSummary() async {
    final summary = await _repository.loadDailySummary(_selectedDate);
    final hydration = await _repository.loadDailyHydrationSummary(
      _selectedDate,
    );
    final recents = await _repository.loadRecentFoodIds();
    final reminderSettings = await _repository.loadFoodReminderSettings();
    final remindersEnabled =
        await (_reminderScheduler?.isFoodRemindersEnabled() ??
            Future<bool>.value(false));
    if (!mounted) return;
    setState(() {
      _summary = summary;
      _hydrationSummary = hydration;
      _recentFoodIds = recents;
      _reminderSettings = reminderSettings;
      _remindersEnabled = remindersEnabled;
    });
    unawaited(_syncFoodReminders());
  }

  Future<Set<MealType>> _loggedMealTypesToday() async {
    final today = _dateOnly(DateTime.now());
    if (_selectedDate == today && _summary != null) {
      return MealType.values
          .where((t) => _summary!.logsForMealType(t).isNotEmpty)
          .toSet();
    }
    final logs = await _repository.loadMealLogsForDate(today);
    return logs.map((l) => l.mealType).toSet();
  }

  Future<void> _syncFoodReminders() async {
    final scheduler = _reminderScheduler;
    if (scheduler == null) return;
    final enabled = await scheduler.isFoodRemindersEnabled();
    if (!enabled) return;
    final loggedTypes = await _loggedMealTypesToday();
    await scheduler.syncFoodReminders(
      settings: _reminderSettings,
      loggedMealTypesToday: loggedTypes,
    );
  }

  void _scheduleOneTimeReminderPrompt() {
    if (_promptCheckScheduled || _reminderScheduler == null) return;
    _promptCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybePromptFoodReminders());
    });
  }

  Future<void> _maybePromptFoodReminders() async {
    final scheduler = _reminderScheduler;
    if (scheduler == null || !mounted) return;
    if (await scheduler.isFoodRemindersEnabled()) return;
    if (await scheduler.wasFoodRemindersPrompted()) return;
    await scheduler.markFoodRemindersPrompted();
    if (!mounted) return;

    final enable = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Meal Log Reminders'),
        content: const Text(
          'Want daily reminders for Breakfast, Lunch, and Dinner? '
          'Reminders for meals you already logged today are skipped automatically.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Enable'),
          ),
        ],
      ),
    );
    if (enable == true && mounted) {
      await scheduler.setFoodRemindersEnabled(true);
      setState(() {
        _remindersEnabled = true;
      });
      await _syncFoodReminders();
    }
  }

  int _dateLoadSeq = 0;

  Future<void> _changeDate(int deltaDays) async {
    final next = _dateOnly(_selectedDate.add(Duration(days: deltaDays)));
    final direction = deltaDays >= 0 ? 1 : -1;
    final seq = ++_dateLoadSeq;
    setState(() {
      _dateTransitionDirection = direction;
      _selectedDate = next;
    });
    final summary = await _repository.loadDailySummary(next);
    final hydration = await _repository.loadDailyHydrationSummary(next);
    if (!mounted || seq != _dateLoadSeq) return;
    setState(() {
      _summary = summary;
      _hydrationSummary = hydration;
    });
    if (_canReadFromHealthConnect) {
      unawaited(_syncInboundForDate(next));
    }
  }

  Future<void> _jumpToToday() async {
    final today = _dateOnly(DateTime.now());
    if (_selectedDate == today) return;
    final direction = today.isAfter(_selectedDate) ? 1 : -1;
    final seq = ++_dateLoadSeq;
    setState(() {
      _dateTransitionDirection = direction;
      _selectedDate = today;
    });
    final summary = await _repository.loadDailySummary(today);
    final hydration = await _repository.loadDailyHydrationSummary(today);
    if (!mounted || seq != _dateLoadSeq) return;
    setState(() {
      _summary = summary;
      _hydrationSummary = hydration;
    });
    if (_canReadFromHealthConnect) {
      unawaited(_syncInboundForDate(today));
    }
  }

  Future<void> _editDailyGoal() async {
    final currentGoal =
        _summary?.dailyKcalGoal ?? FoodTrackerRepository.defaultDailyKcalGoal;
    final updatedGoal = await showDialog<double>(
      context: context,
      builder: (_) => _EditDailyGoalDialog(initialGoal: currentGoal),
    );
    if (updatedGoal == null || !mounted) return;
    await _repository.saveDailyKcalGoal(updatedGoal);
    await _reloadSummary();
  }

  Future<bool> _onToggleHealthConnect(bool value) async {
    if (!_isAndroid || _hcStatus != NutritionHealthConnectStatus.available) {
      return false;
    }

    if (!value) {
      await _repository.saveHealthConnectSyncEnabled(false);
      if (!mounted) return false;
      setState(() {
        _hcSyncEnabled = false;
      });
      return false;
    }

    var granted =
        await _healthConnectGateway.hasWriteNutritionPermission() &&
        await _healthConnectGateway.hasReadNutritionAndActivityPermissions();
    if (!granted) {
      granted = await _healthConnectGateway.requestAllNutritionPermissions();
    }
    final hasWrite =
        granted || await _healthConnectGateway.hasWriteNutritionPermission();
    final hasRead =
        granted ||
        await _healthConnectGateway.hasReadNutritionAndActivityPermissions();

    await _repository.saveHealthConnectSyncEnabled(hasWrite);
    if (!mounted) return hasWrite;
    setState(() {
      _hcHasPermission = hasWrite;
      _hcHasReadPermission = hasRead;
      _hcSyncEnabled = hasWrite;
      _hcPermissionDeclined = !hasWrite;
    });

    if (!hasWrite) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Health Connect nutrition permission was declined. '
            'Meals will still be saved locally.',
          ),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () {
              unawaited(_healthConnectGateway.openHealthConnectSettings());
            },
          ),
        ),
      );
    } else {
      unawaited(_syncBidirectionalHealthConnect(date: _selectedDate));
    }
    return hasWrite;
  }

  Future<bool> _trySyncMealLog(MealLog log) async {
    if (!_canSyncToHealthConnect || log.isExternal) return false;
    try {
      final hcId = await _healthConnectGateway.writeNutritionRecord(log);
      if (hcId != null && hcId.isNotEmpty) {
        await _repository.saveMealLog(log.copyWith(healthConnectId: hcId));
        return true;
      }
    } catch (_) {
      // Local save already succeeded; Health Connect errors are non-fatal.
    }
    return false;
  }

  Future<int> _syncPendingHealthConnectMeals() async {
    if (_isSyncingHealthConnect || !_canSyncToHealthConnect) {
      return 0;
    }
    _isSyncingHealthConnect = true;
    var syncedCount = 0;
    try {
      final logs = await _repository.loadMealLogs();
      for (final log in logs) {
        if (log.isExternal) continue;
        final hcId = log.healthConnectId;
        if (hcId != null && hcId.trim().isNotEmpty) {
          continue;
        }
        if (await _trySyncMealLog(log)) {
          syncedCount++;
        }
      }
      if (syncedCount > 0 && mounted) {
        await _reloadSummary();
      }
      await _pruneOrphanedHealthConnectRecords();
    } finally {
      _isSyncingHealthConnect = false;
    }
    return syncedCount;
  }

  Future<void> _pruneOrphanedHealthConnectRecords() async {
    if (!_canSyncToHealthConnect) return;
    try {
      final currentLogs = await _repository.loadMealLogs();
      final ownLogs = currentLogs.where((l) => !l.isExternal).toList();
      await _healthConnectGateway.pruneOrphanedNutritionRecords(
        validLocalIds: ownLogs.map((l) => l.id).toList(),
        validHcIds: ownLogs
            .map((l) => l.healthConnectId)
            .whereType<String>()
            .where((id) => id.isNotEmpty)
            .toList(),
      );
    } catch (_) {
      // Non-fatal; local storage remains source of truth.
    }
  }

  Future<({int importedMeals, double activeBurnedKcal})?>? _inFlightInboundSync;

  Future<({int importedMeals, double activeBurnedKcal})?> _syncInboundForDate(
    DateTime date,
  ) {
    final existing = _inFlightInboundSync;
    if (existing != null) return existing;
    final future = _runSyncInboundForDate(date).whenComplete(() {
      _inFlightInboundSync = null;
    });
    _inFlightInboundSync = future;
    return future;
  }

  Future<({int importedMeals, double activeBurnedKcal})?>
  _runSyncInboundForDate(DateTime date) async {
    if (!_canReadFromHealthConnect) return null;
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final data = await _healthConnectGateway.readNutritionAndActiveCalories(
      dayStart,
      dayEnd,
    );
    if (data == null) return null;

    final imported = await _repository.importExternalMealLogs(
      data.externalMeals,
    );
    await _repository.saveActiveBurnedKcalForDate(date, data.activeBurnedKcal);
    if (mounted && _selectedDate == _dateOnly(date)) {
      await _reloadSummary();
    }
    return (importedMeals: imported, activeBurnedKcal: data.activeBurnedKcal);
  }

  Future<({int importedMeals, double activeBurnedKcal})?>
  _syncBidirectionalHealthConnect({required DateTime date}) async {
    if (_isPullSyncing) return _inFlightInboundSync;
    if (mounted) {
      setState(() => _isPullSyncing = true);
    }
    try {
      await _syncPendingHealthConnectMeals();
      return await _syncInboundForDate(date);
    } finally {
      if (mounted) {
        setState(() => _isPullSyncing = false);
      }
    }
  }

  Future<void> _onPullToRefresh() async {
    const minVisibleDuration = Duration(milliseconds: 900);
    final startedAt = DateTime.now();
    if (mounted) {
      setState(() {
        _isPullSyncing = true;
        _syncProgress = 0.15;
      });
    }
    try {
      if (_isAndroid) {
        final status = await _healthConnectGateway.getSdkStatus();
        final syncEnabled = await _repository.loadHealthConnectSyncEnabled();
        final adjustGoal = await _repository.loadAdjustGoalWithActiveCalories();
        final hasPermission = status == NutritionHealthConnectStatus.available
            ? await _healthConnectGateway.hasWriteNutritionPermission()
            : false;
        final hasReadPermission =
            status == NutritionHealthConnectStatus.available
            ? await _healthConnectGateway
                  .hasReadNutritionAndActivityPermissions()
            : false;
        if (mounted) {
          setState(() {
            _hcStatus = status;
            _hcSyncEnabled = syncEnabled;
            _adjustGoalWithActiveCalories = adjustGoal;
            _hcHasPermission = hasPermission;
            _hcHasReadPermission = hasReadPermission;
            _syncProgress = 0.35;
            if (hasPermission) {
              _hcPermissionDeclined = false;
            }
          });
        }
      }

      await _syncPendingHealthConnectMeals();
      if (mounted) {
        setState(() => _syncProgress = 0.65);
      }
      final result = await _syncInboundForDate(_selectedDate);
      if (mounted) {
        setState(() => _syncProgress = 0.90);
      }
      await _reloadSummary();
      if (mounted) {
        setState(() => _syncProgress = 1.0);
      }

      final elapsed = DateTime.now().difference(startedAt);
      if (elapsed < minVisibleDuration) {
        await Future<void>.delayed(minVisibleDuration - elapsed);
      }

      if (mounted && result != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Synced ${result.importedMeals} external meal(s), '
              '${result.activeBurnedKcal.round()} kcal burned.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPullSyncing = false;
          _syncProgress = 0.0;
        });
      }
    }
  }

  Future<void> _refreshHealthConnectAndSync() async {
    if (!_isAndroid) return;
    final status = await _healthConnectGateway.getSdkStatus();
    final syncEnabled = await _repository.loadHealthConnectSyncEnabled();
    final adjustGoal = await _repository.loadAdjustGoalWithActiveCalories();
    final hasPermission = status == NutritionHealthConnectStatus.available
        ? await _healthConnectGateway.hasWriteNutritionPermission()
        : false;
    final hasReadPermission = status == NutritionHealthConnectStatus.available
        ? await _healthConnectGateway.hasReadNutritionAndActivityPermissions()
        : false;
    if (!mounted) return;
    setState(() {
      _hcStatus = status;
      _hcSyncEnabled = syncEnabled;
      _adjustGoalWithActiveCalories = adjustGoal;
      _hcHasPermission = hasPermission;
      _hcHasReadPermission = hasReadPermission;
      if (hasPermission) {
        _hcPermissionDeclined = false;
      }
    });
    await _syncBidirectionalHealthConnect(date: _selectedDate);
  }

  Future<void> _persistAndMaybeSyncPlate(List<MealLog> logs) async {
    if (logs.isEmpty) return;
    if (logs.length == 1) {
      await _persistAndMaybeSyncMeal(logs.first);
      return;
    }

    var syncedCount = 0;
    for (final log in logs) {
      await _repository.saveMealLog(log);
      if (await _trySyncMealLog(log)) {
        syncedCount++;
      }
    }

    await _reloadSummary();
    if (!mounted) return;
    final totalKcal = logs.fold<double>(0, (sum, l) => sum + l.kcal).round();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          syncedCount > 0
              ? 'Logged ${logs.length} items ($totalKcal kcal) & synced to Health Connect.'
              : 'Logged ${logs.length} items ($totalKcal kcal).',
        ),
      ),
    );
  }

  Future<void> _deleteMealLog(MealLog log) async {
    if (log.healthConnectId != null && log.healthConnectId!.isNotEmpty) {
      await _repository.addDismissedHealthConnectId(log.healthConnectId!);
    }
    await _repository.deleteMealLog(log.id);
    await _reloadSummary();
    if (!mounted) return;
    final controller = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted ${log.foodName}.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            unawaited(() async {
              if (!mounted) return;
              if (log.healthConnectId != null &&
                  log.healthConnectId!.isNotEmpty) {
                await _repository.removeDismissedHealthConnectId(
                  log.healthConnectId!,
                );
              }
              await _repository.saveMealLog(log);
              if (!log.isExternal) {
                await _trySyncMealLog(log);
              }
              if (mounted) {
                await _reloadSummary();
              }
            }());
          },
        ),
      ),
    );
    if (!log.isExternal && _canSyncToHealthConnect) {
      unawaited(
        controller.closed.then((reason) {
          if (reason != SnackBarClosedReason.action && mounted) {
            unawaited(_pruneOrphanedHealthConnectRecords());
          }
        }),
      );
    }
  }

  Future<void> _editMealLog(MealLog log) async {
    final updated = await showDialog<MealLog>(
      context: context,
      builder: (_) => _EditMealLogDialog(log: log),
    );

    if (updated == null || !mounted) return;
    await _repository.saveMealLog(updated);
    await _trySyncMealLog(updated);
    await _reloadSummary();
  }

  Future<void> _persistAndMaybeSyncMeal(MealLog log) async {
    await _repository.saveMealLog(log);

    final syncedToHealthConnect = await _trySyncMealLog(log);

    await _reloadSummary();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          syncedToHealthConnect
              ? 'Logged ${log.foodName} (${log.kcal.round()} kcal) & synced to Health Connect.'
              : 'Logged ${log.foodName} (${log.kcal.round()} kcal).',
        ),
      ),
    );
  }

  Future<void> _startSnapFlow() async {
    if (_isSnapping) return;

    final choice = await _pickImageOrigin();
    if (choice == null || !mounted) return;

    if (choice == _SnapFlowChoice.barcode) {
      await _startBarcodeScanFlow();
      return;
    }
    final origin = choice == _SnapFlowChoice.camera
        ? FoodImageOrigin.camera
        : FoodImageOrigin.gallery;

    setState(() {
      _isSnapping = true;
    });

    var loadingDialogOpen = false;
    try {
      final picker = widget.imagePicker;
      final imagePath = picker != null
          ? await picker(context, origin)
          : await FoodTrackerLauncher.pickImageWithDefault(context, origin);

      if (imagePath == null || imagePath.isEmpty || !mounted) {
        return;
      }

      final cropper = widget.cropper ?? FoodTrackerLauncher.defaultCropper;
      final Uint8List imageBytes;
      if (cropper != null) {
        final croppedBytes = await cropper(context, imagePath);
        if (croppedBytes == null || croppedBytes.isEmpty || !mounted) {
          return;
        }
        imageBytes = croppedBytes;
      } else {
        imageBytes = widget.imageBytesLoader != null
            ? await widget.imageBytesLoader!(imagePath)
            : await XFile(imagePath).readAsBytes();
      }

      if (!mounted) return;
      loadingDialogOpen = true;
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const PopScope(
            canPop: false,
            child: AlertDialog(
              content: Row(
                children: <Widget>[
                  CircularProgressIndicator(),
                  SizedBox(width: 20),
                  Expanded(child: Text('Analyzing image')),
                ],
              ),
            ),
          ),
        ).whenComplete(() {
          loadingDialogOpen = false;
        }),
      );

      final catalog = await _ensureCatalog();
      final recognitionSettings = await _repository
          .loadFoodRecognitionSettings();
      final estimator =
          widget.estimator ??
          HybridNutritionEstimator(
            catalog: catalog,
            isBuiltInAiEnabled: _llmModelManager.isReady,
          );
      final rawRecognizer =
          widget.textRecognizer ?? MethodChannelFoodTextRecognizer();
      final ocrProvider = DefaultLabelOCRProvider(
        textRecognizer: rawRecognizer,
      );
      final ocrText = await ocrProvider.extractRawText(imageBytes);
      var ocrResult = (ocrText != null && ocrText.trim().isNotEmpty)
          ? await ocrProvider.parseText(ocrText, estimator: estimator)
          : null;

      // Label auto-crop & live guidance fallback before vision classification.
      if (ocrResult == null) {
        final bounds = await rawRecognizer.detectLabelBounds(imageBytes);
        if (bounds != null && bounds.found) {
          final cropped = ImagePreprocessor.cropNormalizedRegion(
            imageBytes,
            left: bounds.left,
            top: bounds.top,
            width: bounds.width,
            height: bounds.height,
          );
          if (cropped != null) {
            ocrResult = await ocrProvider.parseImageBytes(
              cropped,
              estimator: estimator,
            );
          }
        }
      }

      final List<MappedFoodPrediction> mapped;
      FoodRecognitionResult? recognitionResult;
      if (ocrResult != null) {
        mapped = const <MappedFoodPrediction>[];
        final reasons = <String>[
          if (!ocrResult.isComplete) 'incomplete_ocr',
          if (ocrResult.overallConfidence <
              recognitionSettings.confirmationConfidenceThreshold)
            'low_confidence',
        ];
        recognitionResult = FoodRecognitionResult(
          inputType: ocrResult.type == FoodOcrResultType.recipe
              ? FoodScanInputType.recipe
              : FoodScanInputType.nutritionLabel,
          rawOcrText: ocrResult.rawText,
          servingsCount: ocrResult.servingsCount,
          items: <RecognizedFoodItem>[
            RecognizedFoodItem(
              name: ocrResult.title,
              canonicalDbId: 'ocr:${ocrResult.type.name}',
              estimatedMassG: ocrResult.servingGrams,
              portionUnit: ocrResult.isPer100g
                  ? '100g'
                  : '${ocrResult.servingGrams.round()}g',
              confidenceScore: ocrResult.overallConfidence,
              macros: NutritionMacrosProfile(
                calories: ocrResult.kcal,
                proteinG: ocrResult.proteinGrams,
                carbsG: ocrResult.carbsGrams,
                fatG: ocrResult.fatGrams,
                fiberG: ocrResult.fiberGrams ?? 0.0,
                sugarG: ocrResult.sugarGrams ?? 0.0,
                sodiumMg: ocrResult.sodiumMg ?? 0.0,
              ),
            ),
          ],
          needsUserConfirmation: reasons.isNotEmpty,
          confirmationReasons: reasons,
        );
      } else {
        final classifier =
            widget.classifier ??
            (_ownedClassifier ??=
                FoodTrackerLauncher.createDefaultClassifier());
        final predictions = await classifier.classifyImageBytes(
          imageBytes,
          topK: 5,
        );
        mapped = NutritionMapper(catalog).mapPredictions(predictions);
        final dbClient =
            widget.databaseClient ??
            HybridNutritionDatabaseClient(catalog: catalog, cacheStore: _store);
        final router = FoodInputRouter(
          visionProvider: _PrecomputedVisionProvider(predictions),
          portionEstimator: HeuristicPortionEstimator(
            plateDiameterCm: recognitionSettings.plateDiameterCm,
          ),
          labelOcrProvider: _NoOpLabelOcrProvider(),
          databaseClient: dbClient,
          nutritionEstimator: estimator,
          depthMapProvider: widget.depthMapProvider,
          settings: recognitionSettings,
        );
        recognitionResult = await router.routeImage(imageBytes);
      }

      if (mounted && loadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        loadingDialogOpen = false;
      }
      if (!mounted) return;

      List<MealLog>? confirmedPlate;
      final confirmedLog = await showModalBottomSheet<MealLog>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => FoodConfirmationSheet(
          mappedPredictions: mapped,
          catalog: catalog,
          initialMealType: MealType.defaultForLocalTime(DateTime.now()),
          previewBytes: imageBytes,
          targetDate: _selectedDate,
          ocrResult: ocrResult,
          recognitionResult: recognitionResult,
          estimator: estimator,
          isAiModelReady: _llmModelManager.isReady,
          onOpenAiModelManager: () {
            Navigator.of(context).pop();
            unawaited(_openSettingsScreen());
          },
          onConfirmPlate: (items) {
            confirmedPlate = items;
          },
          onSaveCustomFood: (customFood) {
            unawaited(() async {
              await _repository.saveCustomFood(customFood);
              final current = _catalog;
              if (current != null && mounted) {
                setState(() {
                  _catalog = current.mergeFoods(<NutritionFood>[customFood]);
                });
              }
            }());
          },
        ),
      );
      if (confirmedPlate != null && mounted) {
        await _persistAndMaybeSyncPlate(confirmedPlate!);
      } else if (confirmedLog != null && mounted) {
        await _persistAndMaybeSyncMeal(confirmedLog);
      }
    } catch (error) {
      if (mounted && loadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        loadingDialogOpen = false;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not analyze photo: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSnapping = false;
        });
      }
    }
  }

  Future<void> _startBarcodeScanFlow() async {
    final scanner =
        widget.barcodeScanner ?? FoodTrackerLauncher.defaultBarcodeScanner;
    if (scanner == null) return;

    setState(() {
      _isSnapping = true;
    });

    var loadingDialogOpen = false;
    try {
      final rawBarcode = await scanner(context);
      if (rawBarcode == null || rawBarcode.trim().isEmpty || !mounted) {
        return;
      }

      loadingDialogOpen = true;
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const PopScope(
            canPop: false,
            child: AlertDialog(
              content: Row(
                children: <Widget>[
                  CircularProgressIndicator(),
                  SizedBox(width: 20),
                  Expanded(child: Text('Looking up barcode...')),
                ],
              ),
            ),
          ),
        ).whenComplete(() {
          loadingDialogOpen = false;
        }),
      );

      final catalog = await _ensureCatalog();
      final recognitionSettings = await _repository
          .loadFoodRecognitionSettings();
      final estimator =
          widget.estimator ??
          HybridNutritionEstimator(
            catalog: catalog,
            isBuiltInAiEnabled: _llmModelManager.isReady,
          );
      final dbClient =
          widget.databaseClient ??
          HybridNutritionDatabaseClient(catalog: catalog, cacheStore: _store);
      final router = FoodInputRouter(
        visionProvider: _NoOpVisionProvider(),
        portionEstimator: const HeuristicPortionEstimator(),
        labelOcrProvider: _NoOpLabelOcrProvider(),
        databaseClient: dbClient,
        nutritionEstimator: estimator,
        settings: recognitionSettings,
      );

      final result = await router.routeBarcode(rawBarcode);

      if (mounted && loadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        loadingDialogOpen = false;
      }
      if (!mounted) return;

      if (result.items.isEmpty || result.items.first.matchedFood == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Product not found for barcode ${rawBarcode.trim()}. '
              'Try snapping the nutrition label instead.',
            ),
          ),
        );
        return;
      }

      final item = result.items.first;
      final product = item.matchedFood!;
      final mapped = <MappedFoodPrediction>[
        MappedFoodPrediction(
          prediction: FoodPrediction(
            label: product.name,
            confidence: item.confidenceScore,
            matchedFood: product,
            matchSource: 'barcode',
          ),
          match: NutritionMatch(
            food: product,
            kind: NutritionMatchKind.exact,
            matchedTerm: result.barcode,
          ),
        ),
      ];

      List<MealLog>? confirmedPlate;
      final confirmedLog = await showModalBottomSheet<MealLog>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => FoodConfirmationSheet(
          mappedPredictions: mapped,
          catalog: catalog,
          initialMealType: MealType.defaultForLocalTime(DateTime.now()),
          targetDate: _selectedDate,
          recognitionResult: result,
          estimator: estimator,
          isAiModelReady: _llmModelManager.isReady,
          onOpenAiModelManager: () {
            Navigator.of(context).pop();
            unawaited(_openSettingsScreen());
          },
          onConfirmPlate: (items) {
            confirmedPlate = items;
          },
          onSaveCustomFood: (customFood) {
            unawaited(() async {
              await _repository.saveCustomFood(customFood);
              final current = _catalog;
              if (current != null && mounted) {
                setState(() {
                  _catalog = current.mergeFoods(<NutritionFood>[customFood]);
                });
              }
            }());
          },
        ),
      );
      if (confirmedPlate != null && mounted) {
        await _persistAndMaybeSyncPlate(confirmedPlate!);
      } else if (confirmedLog != null && mounted) {
        await _persistAndMaybeSyncMeal(confirmedLog);
      }
    } catch (error) {
      if (mounted && loadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        loadingDialogOpen = false;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not scan barcode: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSnapping = false;
        });
      }
    }
  }

  Future<_SnapFlowChoice?> _pickImageOrigin() {
    final hasBarcodeScanner =
        (widget.barcodeScanner ?? FoodTrackerLauncher.defaultBarcodeScanner) !=
        null;
    return showModalBottomSheet<_SnapFlowChoice>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (hasBarcodeScanner)
              ListTile(
                leading: const Icon(Icons.qr_code_scanner_rounded),
                title: const Text('Scan Barcode'),
                subtitle: const Text(
                  'Look up packaged food via Open Food Facts',
                ),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_SnapFlowChoice.barcode),
              ),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('Take Photo'),
              subtitle: const Text('Snap a meal, nutrition label, or recipe'),
              onTap: () =>
                  Navigator.of(sheetContext).pop(_SnapFlowChoice.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from Gallery'),
              subtitle: const Text(
                'Pick a meal photo, label, or recipe screenshot',
              ),
              onTap: () =>
                  Navigator.of(sheetContext).pop(_SnapFlowChoice.gallery),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openManualAdd() async {
    try {
      final catalog = await _ensureCatalog();
      if (!mounted) return;
      final log = await showModalBottomSheet<MealLog>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ManualFoodAddSheet(
          catalog: catalog,
          initialMealType: MealType.defaultForLocalTime(DateTime.now()),
          targetDate: _selectedDate,
          favoriteFoodIds: _favoriteFoodIds,
          recentFoodIds: _recentFoodIds,
          loggedToday:
              _summary?.mealsByType.values.expand((e) => e).toList() ??
              const <MealLog>[],
          estimator:
              widget.estimator ??
              HybridNutritionEstimator(
                catalog: catalog,
                isBuiltInAiEnabled: _llmModelManager.isReady,
              ),
          isAiModelReady: _llmModelManager.isReady,
          onOpenAiModelManager: () {
            Navigator.of(context).pop();
            unawaited(_openSettingsScreen());
          },
          onSnapFood: () {
            Navigator.of(context).pop();
            unawaited(_startSnapFlow());
          },
          onToggleFavorite: (foodId) {
            unawaited(() async {
              final updated = await _repository.toggleFavoriteFoodId(foodId);
              if (mounted) {
                setState(() => _favoriteFoodIds = updated);
              }
            }());
          },
          onSaveCustomFood: (customFood) {
            unawaited(() async {
              await _repository.saveCustomFood(customFood);
              final current = _catalog;
              if (current != null && mounted) {
                setState(() {
                  _catalog = current.mergeFoods(<NutritionFood>[customFood]);
                });
              }
            }());
          },
        ),
      );
      if (log != null && mounted) {
        await _persistAndMaybeSyncMeal(log);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open Manual Add: $error')),
      );
    }
  }

  String _formatDateLabel(DateTime date) {
    final today = _dateOnly(DateTime.now());
    final yesterday = _dateOnly(today.subtract(const Duration(days: 1)));
    final tomorrow = _dateOnly(today.add(const Duration(days: 1)));
    if (date == today) return 'Today';
    if (date == yesterday) return 'Yesterday';
    if (date == tomorrow) return 'Tomorrow';
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  Future<void> _openSettingsScreen() async {
    final targets = _summary?.targets ?? const NutritionTargets();
    final loggedToday = await _loggedMealTypesToday();
    final recognitionSettings = await _repository.loadFoodRecognitionSettings();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => FoodSettingsScreen(
          repository: _repository,
          initialTargets: targets,
          llmModelManager: _llmModelManager,
          healthConnectGateway: _healthConnectGateway,
          isAndroid: _isAndroid,
          hcStatus: _hcStatus,
          hcSyncEnabled: _hcSyncEnabled,
          hcHasPermission: _hcHasPermission,
          hcPermissionDeclined: _hcPermissionDeclined,
          onToggleHealthConnect: _onToggleHealthConnect,
          initialAdjustGoalWithActiveCalories: _adjustGoalWithActiveCalories,
          reminderScheduler: _reminderScheduler,
          initialReminderSettings: _reminderSettings,
          initialRemindersEnabled: _remindersEnabled,
          loggedMealTypesToday: loggedToday,
          initialRecognitionSettings: recognitionSettings,
        ),
      ),
    );
    if (!mounted) return;
    await _reloadSummary();
    await _refreshHealthConnectAndSync();
  }

  Future<void> _openTrendsScreen() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            FoodTrendsScreen(repository: _repository, endDate: _selectedDate),
      ),
    );
  }

  Future<void> _openTemplatesSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SavedMealTemplatesSheet(
        repository: _repository,
        initialMealType: MealType.defaultForLocalTime(DateTime.now()),
        onLogTemplate: (template) async {
          final now = DateTime.now();
          final target = _selectedDate.toLocal();
          final loggedAt = DateTime(
            target.year,
            target.month,
            target.day,
            now.hour,
            now.minute,
            now.second,
          );
          final logs = template.toMealLogs(loggedAt: loggedAt);
          await _persistAndMaybeSyncPlate(logs);
        },
      ),
    );
  }

  Future<void> _saveMealBucketAsTemplate(
    MealType mealType,
    List<MealLog> logs,
  ) async {
    if (logs.isEmpty) return;
    final name = await showDialog<String>(
      context: context,
      builder: (_) =>
          _SaveTemplateNameDialog(defaultName: 'My ${mealType.label}'),
    );
    if (name == null || name.isEmpty || !mounted) return;
    final template = SavedMealTemplate.fromMealLogs(
      name: name,
      mealType: mealType,
      logs: logs,
    );
    await _repository.saveMealTemplate(template);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Saved template "$name".')));
  }

  Future<void> _copyYesterdayForMealType(MealType mealType) async {
    final yesterday = _selectedDate.subtract(const Duration(days: 1));
    final previous = await _repository.loadMealLogsForMealTypeOnDate(
      yesterday,
      mealType,
    );
    if (!mounted) return;
    if (previous.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No ${mealType.label.toLowerCase()} logged yesterday.'),
        ),
      );
      return;
    }
    final now = DateTime.now();
    final target = _selectedDate.toLocal();
    final loggedAt = DateTime(
      target.year,
      target.month,
      target.day,
      now.hour,
      now.minute,
      now.second,
    );
    final copies = previous
        .map(
          (l) => MealLog.create(
            foodName: l.foodName,
            foodId: l.foodId,
            mealType: mealType,
            servingGrams: l.servingGrams,
            kcal: l.kcal,
            proteinGrams: l.proteinGrams,
            carbsGrams: l.carbsGrams,
            fatGrams: l.fatGrams,
            fiberGrams: l.fiberGrams,
            sugarGrams: l.sugarGrams,
            sodiumMg: l.sodiumMg,
            canonicalDbId: l.canonicalDbId,
            loggedAt: loggedAt,
            estimationSource: 'copy_yesterday',
          ),
        )
        .toList(growable: false);
    await _persistAndMaybeSyncPlate(copies);
  }

  Future<void> _openQuickAddMacros() async {
    final log = await showDialog<MealLog>(
      context: context,
      builder: (_) => _QuickAddMacrosDialog(
        initialMealType: MealType.defaultForLocalTime(DateTime.now()),
        targetDate: _selectedDate,
      ),
    );
    if (log == null || !mounted) return;
    await _persistAndMaybeSyncMeal(log);
  }

  Future<void> _submitQuickLogText() async {
    final text = _quickLogController.text.trim();
    if (text.isEmpty || _isQuickLogging) return;
    setState(() => _isQuickLogging = true);
    try {
      final catalog = await _ensureCatalog();
      final recognitionSettings = await _repository
          .loadFoodRecognitionSettings();
      final estimator =
          widget.estimator ??
          HybridNutritionEstimator(
            catalog: catalog,
            isBuiltInAiEnabled: _llmModelManager.isReady,
          );
      final dbClient =
          widget.databaseClient ??
          HybridNutritionDatabaseClient(catalog: catalog, cacheStore: _store);
      final router = FoodInputRouter(
        visionProvider: _NoOpVisionProvider(),
        portionEstimator: HeuristicPortionEstimator(
          plateDiameterCm: recognitionSettings.plateDiameterCm,
        ),
        labelOcrProvider: _NoOpLabelOcrProvider(),
        databaseClient: dbClient,
        nutritionEstimator: estimator,
        settings: recognitionSettings,
      );
      final result = await router.routeText(text);
      if (!mounted) return;
      _quickLogController.clear();
      if (result.items.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not parse "$text". Try Manual Add.')),
        );
        return;
      }
      final item = result.items.first;
      final matchedFood = item.matchedFood;
      final mapped = matchedFood == null
          ? const <MappedFoodPrediction>[]
          : <MappedFoodPrediction>[
              MappedFoodPrediction(
                prediction: FoodPrediction(
                  label: item.name,
                  confidence: item.confidenceScore,
                  matchedFood: matchedFood,
                  matchSource: 'text',
                ),
                match: NutritionMatch(
                  food: matchedFood,
                  kind: NutritionMatchKind.exact,
                  matchedTerm: item.name,
                ),
              ),
            ];
      final ocrFallback = FoodOcrResult(
        type: FoodOcrResultType.nutritionLabel,
        title: item.name,
        servingGrams: item.estimatedMassG,
        kcal: item.macros.calories,
        proteinGrams: item.macros.proteinG,
        carbsGrams: item.macros.carbsG,
        fatGrams: item.macros.fatG,
        fiberGrams: item.macros.fiberG > 0 ? item.macros.fiberG : null,
        sugarGrams: item.macros.sugarG > 0 ? item.macros.sugarG : null,
        sodiumMg: item.macros.sodiumMg > 0 ? item.macros.sodiumMg : null,
        rawText: text,
      );
      List<MealLog>? confirmedPlate;
      final confirmedLog = await showModalBottomSheet<MealLog>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => FoodConfirmationSheet(
          mappedPredictions: mapped,
          catalog: catalog,
          initialMealType: MealType.defaultForLocalTime(DateTime.now()),
          targetDate: _selectedDate,
          ocrResult: matchedFood == null ? ocrFallback : null,
          recognitionResult: result,
          estimator: estimator,
          isAiModelReady: _llmModelManager.isReady,
          onConfirmPlate: (items) => confirmedPlate = items,
        ),
      );
      if (confirmedPlate != null && mounted) {
        await _persistAndMaybeSyncPlate(confirmedPlate!);
      } else if (confirmedLog != null && mounted) {
        await _persistAndMaybeSyncMeal(confirmedLog);
      }
    } finally {
      if (mounted) {
        setState(() => _isQuickLogging = false);
      }
    }
  }

  Future<void> _logHydration({
    int waterMl = 0,
    int caffeineMg = 0,
    String? label,
  }) async {
    final now = DateTime.now();
    final target = _selectedDate.toLocal();
    final loggedAt = DateTime(
      target.year,
      target.month,
      target.day,
      now.hour,
      now.minute,
      now.second,
    );
    final entry = HydrationEntry.create(
      waterMl: waterMl,
      caffeineMg: caffeineMg,
      label: label,
      loggedAt: loggedAt,
    );
    await _repository.saveHydrationEntry(entry);
    final summary = await _repository.loadDailyHydrationSummary(_selectedDate);
    if (!mounted) return;
    setState(() {
      _lastHydrationEntry = entry;
      _hydrationSummary = summary;
    });
  }

  Future<void> _undoLastHydration() async {
    final last = _lastHydrationEntry;
    if (last == null) return;
    await _repository.deleteHydrationEntry(last.id);
    final summary = await _repository.loadDailyHydrationSummary(_selectedDate);
    if (!mounted) return;
    setState(() {
      _lastHydrationEntry = null;
      _hydrationSummary = summary;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = FoodTrackerL10n.of(context);
    final today = _dateOnly(DateTime.now());
    final summary = _summary;

    return Scaffold(
      appBar: AppBar(
        title: const Text(FoodTrackerStrings.moduleName),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.trends,
            onPressed: _openTrendsScreen,
            icon: const Icon(Icons.insights_rounded),
          ),
          IconButton(
            tooltip: l10n.templates,
            onPressed: _openTemplatesSheet,
            icon: const Icon(Icons.bookmarks_outlined),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: _openSettingsScreen,
            icon: const Icon(Icons.settings_outlined),
          ),
          if (_selectedDate != today)
            TextButton(onPressed: _jumpToToday, child: const Text('Today')),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _loadInitialData,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: <Widget>[
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  clipBehavior: Clip.hardEdge,
                  child: (_isPullSyncing || _isSyncingHealthConnect)
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Syncing Health Connect...',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TweenAnimationBuilder<double>(
                                tween: Tween<double>(
                                  begin: 0.0,
                                  end: _isPullSyncing ? _syncProgress : 0.5,
                                ),
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOutCubic,
                                builder: (context, value, _) {
                                  return ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: value.clamp(0.0, 1.0),
                                      minHeight: 4,
                                      backgroundColor:
                                          colorScheme.surfaceContainerHighest,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        )
                      : const SizedBox(width: double.infinity, height: 0),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragEnd: (details) {
                      final velocity = details.primaryVelocity;
                      if (velocity == null) return;
                      if (velocity > 250) {
                        unawaited(_changeDate(-1));
                      } else if (velocity < -250) {
                        unawaited(_changeDate(1));
                      }
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 420),
                      reverseDuration: const Duration(milliseconds: 420),
                      switchInCurve: Curves.easeInOutCubic,
                      switchOutCurve: Curves.easeInOutCubic,
                      transitionBuilder: (child, animation) {
                        final isIncoming =
                            child.key == ValueKey<DateTime>(_selectedDate);
                        final dir = _dateTransitionDirection.toDouble();
                        final slide = Tween<Offset>(
                          begin: isIncoming
                              ? Offset(dir, 0.0)
                              : Offset(-dir, 0.0),
                          end: Offset.zero,
                        ).animate(animation);
                        return ClipRect(
                          child: SlideTransition(position: slide, child: child),
                        );
                      },
                      child: RefreshIndicator(
                        key: ValueKey<DateTime>(_selectedDate),
                        onRefresh: _onPullToRefresh,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(
                            16,
                            12,
                            16,
                            24 + MediaQuery.paddingOf(context).bottom,
                          ),
                          children: <Widget>[
                            _buildDateHeader(theme, colorScheme),
                            const SizedBox(height: 12),
                            if (summary != null)
                              _buildSummaryCard(theme, colorScheme, summary),
                            const SizedBox(height: 12),
                            _buildQuickActionsRow(),
                            const SizedBox(height: 10),
                            _buildQuickLogBar(theme, colorScheme, l10n),
                            const SizedBox(height: 16),
                            if (summary != null)
                              ...MealType.values.map(
                                (mealType) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _buildMealGroupCard(
                                    theme,
                                    colorScheme,
                                    mealType,
                                    summary,
                                  ),
                                ),
                              ),
                            if (_hydrationSummary != null) ...<Widget>[
                              const SizedBox(height: 4),
                              _buildHydrationCard(
                                theme,
                                colorScheme,
                                l10n,
                                _hydrationSummary!,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildDateHeader(ThemeData theme, ColorScheme colorScheme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        IconButton(
          tooltip: 'Previous day',
          onPressed: () => _changeDate(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Text(
          _formatDateLabel(_selectedDate),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        IconButton(
          tooltip: 'Next day',
          onPressed: () => _changeDate(1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(
    ThemeData theme,
    ColorScheme colorScheme,
    DailyNutritionSummary summary,
  ) {
    final consumed = summary.totalKcal.round();
    final goal = summary.effectiveDailyKcalGoal.round();
    final remaining = summary.remainingKcal.round();
    final overage = summary.overageKcal.round();
    final burned = summary.activeBurnedKcal.round();
    final net = summary.netKcal.round();

    return Container(
      decoration: FoodSnapTheme.cardDecoration(colorScheme, elevated: true),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '$consumed / $goal kcal',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summary.isOverGoal
                          ? '$overage kcal over daily goal'
                          : '$remaining kcal remaining',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: summary.isOverGoal
                            ? colorScheme.error
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (burned > 0) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        summary.adjustGoalWithActiveCalories
                            ? 'Burned: $burned kcal · Net: $net kcal (Goal ${summary.dailyKcalGoal.round()} + $burned)'
                            : 'Burned: $burned kcal · Net: $net kcal',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.flag_outlined, size: 18),
                label: const Text('Edit goal'),
                onPressed: _editDailyGoal,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _CalorieZoneBar(summary: summary),
          const SizedBox(height: 16),
          _MacroProgressRow(
            label: 'Carbs',
            grams: summary.totalCarbsGrams,
            goalGrams: summary.carbsGoalGrams,
            amdrProgress: summary.dailyKcalGoal > 0
                ? ((summary.totalCarbsGrams * 4.0) / summary.dailyKcalGoal)
                      .clamp(0.0, 1.0)
                : 0.0,
            zoneStart: 0.45,
            zoneEnd: 0.65,
            color: FoodSnapTheme.macroCarb,
          ),
          const SizedBox(height: 12),
          _MacroProgressRow(
            label: 'Fat',
            grams: summary.totalFatGrams,
            goalGrams: summary.fatGoalGrams,
            amdrProgress: summary.dailyKcalGoal > 0
                ? ((summary.totalFatGrams * 9.0) / summary.dailyKcalGoal).clamp(
                    0.0,
                    1.0,
                  )
                : 0.0,
            zoneStart: 0.20,
            zoneEnd: 0.35,
            color: FoodSnapTheme.macroFat,
          ),
          const SizedBox(height: 12),
          _MacroProgressRow(
            label: 'Protein',
            grams: summary.totalProteinGrams,
            goalGrams: summary.proteinGoalGrams,
            amdrProgress: summary.dailyKcalGoal > 0
                ? ((summary.totalProteinGrams * 4.0) / summary.dailyKcalGoal)
                      .clamp(0.0, 1.0)
                : 0.0,
            zoneStart: 0.10,
            zoneEnd: 0.35,
            color: FoodSnapTheme.macroProtein,
          ),
          if (summary.totalFiberGrams > 0 ||
              summary.totalSugarGrams > 0 ||
              summary.totalSodiumMg > 0) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              'Fiber ${summary.totalFiberGrams.toStringAsFixed(0)}/${summary.targets.fiberGoalGrams.round()}g · '
              'Sugar ${summary.totalSugarGrams.toStringAsFixed(0)}/${summary.targets.sugarLimitGrams.round()}g · '
              'Sodium ${summary.totalSodiumMg.round()}/${summary.targets.sodiumLimitMg.round()}mg',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickLogBar(
    ThemeData theme,
    ColorScheme colorScheme,
    FoodTrackerL10n l10n,
  ) {
    return TextField(
      controller: _quickLogController,
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => unawaited(_submitQuickLogText()),
      decoration: InputDecoration(
        hintText: l10n.quickLogHint,
        prefixIcon: const Icon(Icons.auto_awesome_rounded, size: 18),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(999)),
        suffixIcon: _isQuickLogging
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : IconButton(
                tooltip: 'Quick log text',
                icon: const Icon(Icons.send_rounded, size: 18),
                onPressed: () => unawaited(_submitQuickLogText()),
              ),
      ),
    );
  }

  Widget _buildHydrationCard(
    ThemeData theme,
    ColorScheme colorScheme,
    FoodTrackerL10n l10n,
    DailyHydrationSummary hydration,
  ) {
    return Container(
      decoration: FoodSnapTheme.cardDecoration(colorScheme, elevated: false),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                l10n.hydrationTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${hydration.totalWaterMl} / ${hydration.waterGoalMl} ml · '
                '${hydration.totalCaffeineMg} mg',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: hydration.isOverCaffeineLimit
                      ? colorScheme.error
                      : colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 6,
            width: double.infinity,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: hydration.waterProgress,
                child: Container(
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.water_drop_outlined, size: 15),
                label: const Text('+250 ml'),
                onPressed: () =>
                    unawaited(_logHydration(waterMl: 250, label: 'Water')),
              ),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.local_drink_outlined, size: 15),
                label: const Text('+500 ml'),
                onPressed: () =>
                    unawaited(_logHydration(waterMl: 500, label: 'Water')),
              ),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.coffee_outlined, size: 15),
                label: const Text('Espresso +63mg'),
                onPressed: () =>
                    unawaited(_logHydration(caffeineMg: 63, label: 'Espresso')),
              ),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.coffee_rounded, size: 15),
                label: const Text('Coffee +95mg'),
                onPressed: () =>
                    unawaited(_logHydration(caffeineMg: 95, label: 'Coffee')),
              ),
              if (_lastHydrationEntry != null)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.undo_rounded, size: 15),
                  label: const Text('Undo'),
                  onPressed: () => unawaited(_undoLastHydration()),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsRow() {
    final pillShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(999),
    );
    final hasBarcodeScanner =
        (widget.barcodeScanner ?? FoodTrackerLauncher.defaultBarcodeScanner) !=
        null;
    return Row(
      children: <Widget>[
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              shape: pillShape,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _isSnapping ? null : _startSnapFlow,
            icon: const Icon(Icons.camera_alt_rounded),
            label: const Text('Snap Food'),
          ),
        ),
        if (hasBarcodeScanner) ...<Widget>[
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: 'Scan Barcode',
            onPressed: _isSnapping ? null : _startBarcodeScanFlow,
            icon: const Icon(Icons.qr_code_scanner_rounded),
          ),
        ],
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              shape: pillShape,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _isSnapping ? null : _openManualAdd,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Manual Add'),
          ),
        ),
        const SizedBox(width: 6),
        IconButton.outlined(
          tooltip: 'Quick kcal',
          onPressed: _isSnapping ? null : _openQuickAddMacros,
          icon: const Icon(Icons.bolt_rounded),
        ),
      ],
    );
  }

  Widget _buildMealGroupCard(
    ThemeData theme,
    ColorScheme colorScheme,
    MealType mealType,
    DailyNutritionSummary summary,
  ) {
    final logs = summary.logsForMealType(mealType);
    final subtotal = summary.kcalForMealType(mealType).round();

    return Container(
      decoration: FoodSnapTheme.cardDecoration(colorScheme, elevated: false),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                mealType.label,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    tooltip: 'Copy yesterday',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.history_rounded,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () =>
                        unawaited(_copyYesterdayForMealType(mealType)),
                  ),
                  if (logs.isNotEmpty)
                    IconButton(
                      tooltip: 'Save template',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.bookmark_add_outlined,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      onPressed: () =>
                          unawaited(_saveMealBucketAsTemplate(mealType, logs)),
                    ),
                  Text(
                    '$subtotal kcal',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (logs.isEmpty)
            Text(
              'No items logged',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...List<Widget>.generate(logs.length, (index) {
              final log = logs[index];
              return Column(
                children: <Widget>[
                  if (index > 0) const Divider(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _editMealLog(log),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  log.foodName,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  log.isExternal
                                      ? '${log.servingGrams.round()} g · '
                                            'P ${log.proteinGrams.toStringAsFixed(0)}g · '
                                            'C ${log.carbsGrams.toStringAsFixed(0)}g · '
                                            'F ${log.fatGrams.toStringAsFixed(0)}g · '
                                            'Health Connect'
                                      : '${log.servingGrams.round()} g · '
                                            'P ${log.proteinGrams.toStringAsFixed(0)}g · '
                                            'C ${log.carbsGrams.toStringAsFixed(0)}g · '
                                            'F ${log.fatGrams.toStringAsFixed(0)}g',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                if (log.canonicalDbId != null ||
                                    log.confidenceScore != null ||
                                    log
                                        .hiddenIngredientFlags
                                        .isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 4,
                                    runSpacing: 2,
                                    children: <Widget>[
                                      if (log.canonicalDbId != null)
                                        _MetadataBadge(
                                          label:
                                              log.canonicalDbId!.startsWith(
                                                'off:',
                                              )
                                              ? 'OFF'
                                              : log.canonicalDbId!.startsWith(
                                                  'usda_fdc:',
                                                )
                                              ? 'USDA'
                                              : log.canonicalDbId!.startsWith(
                                                  'ocr:',
                                                )
                                              ? 'OCR'
                                              : 'Catalog',
                                        ),
                                      if (log.confidenceScore != null)
                                        _MetadataBadge(
                                          label:
                                              '${(log.confidenceScore! * 100).round()}%',
                                        ),
                                      if (log.hiddenIngredientFlags.isNotEmpty)
                                        _MetadataBadge(
                                          label:
                                              '${log.hiddenIngredientFlags.length} adj',
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (log.healthConnectId != null) ...<Widget>[
                            Icon(
                              Icons.cloud_done_outlined,
                              size: 15,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            '${log.kcal.round()} kcal',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete meal',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            onPressed: () => _deleteMealLog(log),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }),
        ],
      ),
    );
  }
}

class _MetadataBadge extends StatelessWidget {
  const _MetadataBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 10,
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _PrecomputedVisionProvider implements VisionProvider {
  _PrecomputedVisionProvider(this._predictions);

  final List<FoodPrediction> _predictions;

  @override
  Future<List<DetectedFoodRegion>> detectFoods(
    Uint8List imageBytes, {
    int maxItems = 5,
  }) async {
    if (_predictions.isEmpty) return const <DetectedFoodRegion>[];
    final top = _predictions.first;
    return <DetectedFoodRegion>[
      DetectedFoodRegion(
        label: top.label,
        confidence: top.confidence,
        source: 'litert',
        rawIndex: top.rawIndex,
        alternatives: _predictions,
      ),
    ];
  }
}

enum _SnapFlowChoice { camera, gallery, barcode }

class _NoOpVisionProvider implements VisionProvider {
  @override
  Future<List<DetectedFoodRegion>> detectFoods(
    Uint8List imageBytes, {
    int maxItems = 5,
  }) async => const <DetectedFoodRegion>[];
}

class _NoOpLabelOcrProvider implements LabelOCRProvider {
  @override
  Future<String?> extractRawText(Uint8List imageBytes) async => null;

  @override
  Future<FoodOcrResult?> parseImageBytes(
    Uint8List imageBytes, {
    required NutritionEstimator estimator,
  }) async => null;

  @override
  Future<FoodOcrResult?> parseText(
    String rawText, {
    required NutritionEstimator estimator,
  }) async => null;
}
