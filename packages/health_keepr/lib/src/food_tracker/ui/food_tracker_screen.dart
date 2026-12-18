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
import '../ml/food_classifier.dart';
import '../ml/food_text_recognizer.dart';
import '../ml/nutrition_catalog.dart';
import '../ml/nutrition_mapper.dart';
import '../models/daily_nutrition_summary.dart';
import '../models/food_reminder_settings.dart';
import '../models/meal_log.dart';
import '../models/meal_type.dart';
import '../models/nutrition_food.dart';
import '../models/nutrition_targets.dart';
import '../storage/food_tracker_repository.dart';
import '../sync/nutrition_health_connect_gateway.dart';
import 'food_confirmation_sheet.dart';
import 'food_settings_screen.dart';
import 'food_snap_theme.dart';
import 'manual_food_add_sheet.dart';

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
    final merged = loaded.mergeFoods(customFoods);
    _catalog = merged;
    return merged;
  }

  Future<void> _reloadSummary() async {
    final summary = await _repository.loadDailySummary(_selectedDate);
    final recents = await _repository.loadRecentFoodIds();
    final reminderSettings = await _repository.loadFoodReminderSettings();
    final remindersEnabled =
        await (_reminderScheduler?.isFoodRemindersEnabled() ??
            Future<bool>.value(false));
    if (!mounted) return;
    setState(() {
      _summary = summary;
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
    if (!mounted || seq != _dateLoadSeq) return;
    setState(() {
      _summary = summary;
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
    if (!mounted || seq != _dateLoadSeq) return;
    setState(() {
      _summary = summary;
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

    final origin = await _pickImageOrigin();
    if (origin == null || !mounted) return;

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
      final estimator =
          widget.estimator ??
          HybridNutritionEstimator(
            catalog: catalog,
            isBuiltInAiEnabled: _llmModelManager.isReady,
          );
      final ocrText =
          await (widget.textRecognizer ?? MethodChannelFoodTextRecognizer())
              .extractText(imageBytes);
      final ocrResult = (ocrText != null && ocrText.trim().isNotEmpty)
          ? await FoodOcrParser.parse(ocrText, estimator: estimator)
          : null;

      final List<MappedFoodPrediction> mapped;
      if (ocrResult != null) {
        mapped = const <MappedFoodPrediction>[];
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

  Future<FoodImageOrigin?> _pickImageOrigin() {
    return showModalBottomSheet<FoodImageOrigin>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('Take Photo'),
              subtitle: const Text('Snap a meal, nutrition label, or recipe'),
              onTap: () =>
                  Navigator.of(sheetContext).pop(FoodImageOrigin.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from Gallery'),
              subtitle: const Text(
                'Pick a meal photo, label, or recipe screenshot',
              ),
              onTap: () =>
                  Navigator.of(sheetContext).pop(FoodImageOrigin.gallery),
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
        ),
      ),
    );
    if (!mounted) return;
    await _reloadSummary();
    await _refreshHealthConnectAndSync();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final today = _dateOnly(DateTime.now());
    final summary = _summary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Food Tracker'),
        actions: <Widget>[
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
        ],
      ),
    );
  }

  Widget _buildQuickActionsRow() {
    final pillShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(999),
    );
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
        const SizedBox(width: 12),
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
              Text(
                '$subtotal kcal',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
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

class _CalorieZoneBar extends StatelessWidget {
  const _CalorieZoneBar({required this.summary});

  final DailyNutritionSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brightness = theme.brightness;
    final zoneMin = summary.kcalZoneMin;
    final zoneMax = summary.kcalZoneMax;
    final total = summary.totalKcal;

    final isUnder = summary.isUnderTarget;
    final isOnTarget = summary.isOnTarget;
    final isOver = summary.isOverTarget;

    final onTargetColor = FoodSnapTheme.statusColorForDark(
      FoodSnapTheme.success,
      brightness,
    );
    final activeBarColor = isOver
        ? colorScheme.error
        : isOnTarget
        ? onTargetColor
        : colorScheme.primary;

    final double underFill = zoneMin > 0
        ? (total / zoneMin).clamp(0.0, 1.0)
        : 0.0;
    final double onTargetFill = total <= zoneMin
        ? 0.0
        : (zoneMax > zoneMin
              ? ((total - zoneMin) / (zoneMax - zoneMin)).clamp(0.0, 1.0)
              : 1.0);
    final double overRange = (zoneMax * 0.25).clamp(100.0, 500.0);
    final double overFill = total <= zoneMax
        ? 0.0
        : ((total - zoneMax) / overRange).clamp(0.0, 1.0);

    final trackBg = colorScheme.surfaceContainerHighest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return SizedBox(
              height: 18,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Positioned(
                    left: (width / 3) - 24,
                    width: 48,
                    child: Text(
                      '${zoneMin.round()}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: (width * 2 / 3) - 24,
                    width: 48,
                    child: Text(
                      '${zoneMax.round()}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 18,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _SegmentBar(
                  fill: underFill,
                  fillColor: activeBarColor,
                  trackColor: trackBg,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(999),
                    right: Radius.circular(3),
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: _SegmentBar(
                  fill: onTargetFill,
                  fillColor: activeBarColor,
                  trackColor: trackBg,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: _SegmentBar(
                  fill: overFill,
                  fillColor: activeBarColor,
                  trackColor: trackBg,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(3),
                    right: Radius.circular(999),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _ZoneLabel(
              text: 'Under',
              isActive: isUnder,
              activeColor: colorScheme.primary,
            ),
            _ZoneLabel(
              text: 'On target',
              isActive: isOnTarget,
              activeColor: onTargetColor,
            ),
            _ZoneLabel(
              text: 'Over',
              isActive: isOver,
              activeColor: colorScheme.error,
            ),
          ],
        ),
      ],
    );
  }
}

class _SegmentBar extends StatelessWidget {
  const _SegmentBar({
    required this.fill,
    required this.fillColor,
    required this.trackColor,
    required this.borderRadius,
  });

  final double fill;
  final Color fillColor;
  final Color trackColor;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ColoredBox(color: trackColor),
          if (fill > 0)
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: fill,
              child: ColoredBox(color: fillColor),
            ),
        ],
      ),
    );
  }
}

class _ZoneLabel extends StatelessWidget {
  const _ZoneLabel({
    required this.text,
    required this.isActive,
    required this.activeColor,
  });

  final String text;
  final bool isActive;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        color: isActive ? activeColor : colorScheme.onSurfaceVariant,
        fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

class _MacroProgressRow extends StatelessWidget {
  const _MacroProgressRow({
    required this.label,
    required this.grams,
    required this.goalGrams,
    required this.amdrProgress,
    required this.zoneStart,
    required this.zoneEnd,
    required this.color,
  });

  final String label;
  final double grams;
  final double goalGrams;
  final double amdrProgress;
  final double zoneStart;
  final double zoneEnd;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pct = goalGrams > 0 ? ((grams / goalGrams) * 100).round() : 0;
    final effectiveColor = FoodSnapTheme.statusColorForDark(
      color,
      theme.brightness,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '$label · $pct% · ${grams.round()} of ${goalGrams.round()} g',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 20,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: CustomPaint(
              painter: _MacroZoneBarPainter(
                progress: amdrProgress,
                zoneStart: zoneStart,
                zoneEnd: zoneEnd,
                fillColor: effectiveColor,
                trackColor: colorScheme.surfaceContainerHighest,
                outlineColor: colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.7,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MacroZoneBarPainter extends CustomPainter {
  _MacroZoneBarPainter({
    required this.progress,
    required this.zoneStart,
    required this.zoneEnd,
    required this.fillColor,
    required this.trackColor,
    required this.outlineColor,
  });

  final double progress;
  final double zoneStart;
  final double zoneEnd;
  final Color fillColor;
  final Color trackColor;
  final Color outlineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final trackRRect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(trackRRect, Paint()..color = trackColor);

    if (progress > 0) {
      final fillWidth = (size.width * progress.clamp(0.0, 1.0));
      final fillRRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, fillWidth, size.height),
        Radius.circular(size.height / 2),
      );
      canvas.drawRRect(fillRRect, Paint()..color = fillColor);
    }

    final left = size.width * zoneStart.clamp(0.0, 1.0);
    final right = size.width * zoneEnd.clamp(0.0, 1.0);
    if (right > left) {
      final zoneRect = Rect.fromLTRB(left, 1, right, size.height - 1);
      final zoneRRect = RRect.fromRectAndRadius(
        zoneRect,
        Radius.circular(zoneRect.height / 2),
      );
      canvas.drawRRect(
        zoneRRect,
        Paint()..color = fillColor.withValues(alpha: 0.16),
      );

      final path = Path()..addRRect(zoneRRect);
      final dashPaint = Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      const dashLen = 4.0;
      const gapLen = 3.0;
      for (final metric in path.computeMetrics()) {
        var distance = 0.0;
        while (distance < metric.length) {
          final next = (distance + dashLen).clamp(0.0, metric.length);
          canvas.drawPath(metric.extractPath(distance, next), dashPaint);
          distance += dashLen + gapLen;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MacroZoneBarPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.zoneStart != zoneStart ||
        oldDelegate.zoneEnd != zoneEnd ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.outlineColor != outlineColor;
  }
}

class _EditDailyGoalDialog extends StatefulWidget {
  const _EditDailyGoalDialog({required this.initialGoal});
  final double initialGoal;

  @override
  State<_EditDailyGoalDialog> createState() => _EditDailyGoalDialogState();
}

class _EditDailyGoalDialogState extends State<_EditDailyGoalDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialGoal.round().toString(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Daily Calorie Goal'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Goal (kcal)',
          suffixText: 'kcal',
          border: const OutlineInputBorder(),
          errorText: _errorText,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = double.tryParse(
              _controller.text.trim().replaceAll(',', '.'),
            );
            if (parsed == null || !parsed.isFinite || parsed <= 0) {
              setState(() {
                _errorText = 'Enter a calorie goal greater than 0.';
              });
              return;
            }
            Navigator.of(context).pop(parsed);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EditMealLogDialog extends StatefulWidget {
  const _EditMealLogDialog({required this.log});
  final MealLog log;

  @override
  State<_EditMealLogDialog> createState() => _EditMealLogDialogState();
}

class _EditMealLogDialogState extends State<_EditMealLogDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _gramsController;
  late final TextEditingController _kcalController;
  late MealType _selectedMealType;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.log.foodName);
    _gramsController = TextEditingController(
      text: widget.log.servingGrams.round().toString(),
    );
    _kcalController = TextEditingController(
      text: widget.log.kcal.round().toString(),
    );
    _selectedMealType = widget.log.mealType;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gramsController.dispose();
    _kcalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Meal'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Food name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _gramsController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Serving (g)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _kcalController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Calories (kcal)',
                border: const OutlineInputBorder(),
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: MealType.values.map((mealType) {
                return ChoiceChip(
                  label: Text(mealType.label),
                  selected: _selectedMealType == mealType,
                  onSelected: (_) =>
                      setState(() => _selectedMealType = mealType),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            final grams = double.tryParse(
              _gramsController.text.trim().replaceAll(',', '.'),
            );
            final kcal = double.tryParse(
              _kcalController.text.trim().replaceAll(',', '.'),
            );
            if (name.isEmpty ||
                grams == null ||
                !grams.isFinite ||
                grams <= 0 ||
                kcal == null ||
                !kcal.isFinite ||
                kcal < 0) {
              setState(() {
                _errorText = 'Enter valid name, grams (>0), and kcal.';
              });
              return;
            }
            final scale = widget.log.servingGrams > 0
                ? grams / widget.log.servingGrams
                : 1.0;
            Navigator.of(context).pop(
              widget.log.copyWith(
                foodName: name,
                mealType: _selectedMealType,
                servingGrams: grams,
                kcal: kcal,
                proteinGrams: widget.log.proteinGrams * scale,
                carbsGrams: widget.log.carbsGrams * scale,
                fatGrams: widget.log.fatGrams * scale,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
