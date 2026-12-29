import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:housekeepr/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/settings_repository.dart';
import '../cubits/shopping_cubit.dart';
import '../cubits/task_cubit.dart';
import '../firestore/firestore_history_repository.dart';
import '../firestore/firestore_household_grocery_repository.dart';
import '../firestore/firestore_household_task_repository.dart';
import '../firestore/firestore_task_repository.dart';
import '../models/completion_record.dart';
import '../models/grocery_item.dart';
import '../models/task.dart';
import '../repositories/grocery_repository.dart';
import '../repositories/history_repository.dart';
import '../repositories/local_medication_repository.dart';
import '../repositories/task_repository.dart';
import '../services/app_action_handler.dart';
import '../services/firebase_messaging_service.dart';
import '../services/firestore_sync_service.dart';
import '../services/notification_service.dart';
import '../services/shopping_products_service.dart';
import '../services/widget_service.dart';
import '../services/write_queue.dart';
import '../ui/features/food_tracker/food_barcode_scanner_page.dart';
import 'app_keys.dart';
import 'household_app_content.dart';
import 'stage_loading_scaffold.dart';

class _HouseholdInitData {
  final TaskCubit taskCubit;
  final ShoppingCubit shoppingCubit;
  final FirestoreSyncService syncService;
  final WriteQueue writeQueue;
  final GroceryRepository groceryRepository;

  _HouseholdInitData({
    required this.taskCubit,
    required this.shoppingCubit,
    required this.syncService,
    required this.writeQueue,
    required this.groceryRepository,
  });
}

class HouseholdApp extends StatefulWidget {
  final User user;
  final String householdId;
  const HouseholdApp({
    super.key,
    required this.user,
    required this.householdId,
  });

  @override
  State<HouseholdApp> createState() => _HouseholdAppState();
}

class _HouseholdAppState extends State<HouseholdApp> {
  late Future<_HouseholdInitData> initFuture;
  final _stageController = StageProgressController();
  TaskCubit? _activeTaskCubit;
  ShoppingCubit? _activeShoppingCubit;
  FirestoreSyncService? _activeSyncService;
  WriteQueue? _activeWriteQueue;

  @override
  void initState() {
    super.initState();
    _startInitialize();
  }

  void _startInitialize() {
    _stageController.start();
    initFuture = initialize().whenComplete(() {
      if (mounted) _stageController.stop();
    });
  }

  static const String _kFailedGroceryOpsPrefix = 'failed_grocery_ops_v1';

  String get _failedGroceryOpsKey =>
      '${_kFailedGroceryOpsPrefix}_${widget.user.uid}_${widget.householdId}';

  bool _isGroceryOp(QueueOpType type) =>
      type == QueueOpType.saveGrocery ||
      type == QueueOpType.deleteGrocery ||
      type == QueueOpType.saveGroceryItemsBatch ||
      type == QueueOpType.deleteGroceryItemsBatch;

  Future<void> _persistFailedGroceryOp(
    SharedPreferences prefs,
    QueueOp op,
  ) async {
    try {
      final raw = prefs.getString(_failedGroceryOpsKey);
      final list = raw != null
          ? (jsonDecode(raw) as List).cast<Map<String, dynamic>>()
          : <Map<String, dynamic>>[];
      list.add(op.toJson());
      await prefs.setString(_failedGroceryOpsKey, jsonEncode(list));
    } catch (e) {
      debugPrint('Failed to persist failed grocery op ${op.id}: $e');
    }
  }

  Future<void> _retryFailedGroceryOps(
    SharedPreferences prefs,
    WriteQueue writeQueue,
  ) async {
    try {
      final raw = prefs.getString(_failedGroceryOpsKey);
      if (raw == null || raw.isEmpty) return;
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      await prefs.remove(_failedGroceryOpsKey);
      for (final j in list) {
        final op = QueueOp.fromJson(j);
        op.attempts = 0;
        writeQueue.enqueueOp(op);
      }
    } catch (e) {
      debugPrint('Failed to retry persisted grocery ops: $e');
    }
  }

  Future<void> _cleanupActiveResources({bool clearGroceryCache = false}) async {
    final syncService = _activeSyncService;
    final writeQueue = _activeWriteQueue;
    final taskCubit = _activeTaskCubit;
    final shoppingCubit = _activeShoppingCubit;
    _activeSyncService = null;
    _activeWriteQueue = null;
    _activeTaskCubit = null;
    _activeShoppingCubit = null;

    NotificationService.instance.attachWriteQueue(null);
    writeQueue?.attachOpBuilder(null);
    writeQueue?.setUserId(null);
    await FirebaseMessagingService.instance.dispose();
    await syncService?.stop();
    if (clearGroceryCache && shoppingCubit != null) {
      try {
        await shoppingCubit.repository.clearAll();
      } catch (e) {
        debugPrint('Failed to clear local grocery cache: $e');
      }
    }
    await taskCubit?.close();
    await shoppingCubit?.close();
  }

  @override
  void didUpdateWidget(covariant HouseholdApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid ||
        oldWidget.householdId != widget.householdId) {
      unawaited(_cleanupActiveResources(clearGroceryCache: true));
      setState(_startInitialize);
    }
  }

  @override
  void dispose() {
    var shouldClearCache = false;
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      shouldClearCache =
          currentUser == null || currentUser.uid != widget.user.uid;
    } catch (_) {}
    unawaited(_cleanupActiveResources(clearGroceryCache: shouldClearCache));
    _stageController.dispose();
    super.dispose();
  }

  void _setInitStageLabel(String label) {
    if (!mounted) return;
    _stageController.setStage(label);
  }

  void _openTab(HomeTab tab) {
    final homeState = homeScreenKey.currentState;
    if (homeState != null) {
      homeState.selectTab(tab);
      return;
    }
    final navState = navigatorKey.currentState;
    if (navState != null) {
      navState.popUntil((route) => route.isFirst);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      homeScreenKey.currentState?.selectTab(tab);
    });
  }

  Future<void> maybeRequestNotificationPermissions(
    SettingsRepository settingsRepo,
  ) async {
    if (settingsRepo.notificationPermissionPrompted()) return;
    await NotificationService.instance.requestPermissions();
    await settingsRepo.setNotificationPermissionPrompted(true);
  }

  Future<_HouseholdInitData> initialize() async {
    _stageController.log.clear();
    _setInitStageLabel('Loading local preferences...');
    final prefs = await SharedPreferences.getInstance();
    await _cleanupActiveResources();
    _setInitStageLabel('Opening local storage...');
    await Hive.initFlutter();
    await Future.wait([
      Hive.openBox('tasks'),
      Hive.openBox('tasks_meta'),
      Hive.openBox('groceries'),
      Hive.openBox('groceries_meta'),
      Hive.openBox('history'),
    ]);

    final settingsRepo = SettingsRepository(prefs);

    _setInitStageLabel('Initializing notifications...');
    OpenGymLauncher.registerDefaultNotificationScheduler(
      NotificationService.instance,
    );
    FoodTrackerLauncher.registerDefaultReminderScheduler(
      NotificationService.instance,
    );
    FoodTrackerLauncher.registerDefaultBarcodeScanner(
      (ctx) => Navigator.of(ctx).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => const FoodBarcodeScannerPage(),
        ),
      ),
    );
    await NotificationService.instance.init(
      prefs,
      scaffoldKey: scaffoldMessengerKey,
      onOpenTasks: () => _openTab(HomeTab.tasks),
      onOpenTasksRebalance: () {
        _openTab(HomeTab.tasks);
        HomeScreen.openRebalanceSheetNotifier.value = true;
      },
      onOpenMedications: () => _openTab(HomeTab.tools),
      onOpenOpenGym: () {
        final ctx = navigatorKey.currentContext;
        if (ctx != null) {
          unawaited(
            AppActionHandler().launchOpenGym(ctx, openActiveWorkout: true),
          );
        }
      },
      onOpenFoodTracker: () {
        final ctx = navigatorKey.currentContext;
        if (ctx != null) {
          unawaited(
            Navigator.of(ctx).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const FoodTrackerScreen(),
              ),
            ),
          );
        }
      },
      userId: widget.user.uid,
    );
    await maybeRequestNotificationPermissions(settingsRepo);
    await NotificationService.instance.checkAndFireDueReminders();
    _setInitStageLabel('Initializing shopping products...');
    await ShoppingProductsService.instance.init(prefs);
    final taskCubit = TaskCubit(TaskRepository(prefs), settings: settingsRepo);
    final shoppingCubit = ShoppingCubit(GroceryRepository());

    _setInitStageLabel('Initializing home widget...');
    await WidgetService.instance.init();
    await shoppingCubit.initializationFuture;
    // Note: do not push shoppingCubit.state.items to the home widget here
    // before HouseholdAppContent processes pending widget toggles on cold start.
    final medicationRepo = LocalMedicationRepository(prefs: prefs);
    await WidgetService.instance.processPendingPillToggles(medicationRepo);
    final pillSummary = await medicationRepo.getWidgetSummary(DateTime.now());
    await WidgetService.instance.updateMedicationWidget(pillSummary);

    unawaited(
      FirebaseMessagingService.instance.init(
        shoppingCubit: shoppingCubit,
        householdId: widget.householdId,
      ),
    );

    final remoteTask = FirestoreTaskRepository(
      FirebaseFirestore.instance,
      userId: widget.user.uid,
    );
    final remoteHouseholdTask = FirestoreHouseholdTaskRepository(
      FirebaseFirestore.instance,
      householdId: widget.householdId,
    );
    final remoteHouseholdShopping = FirestoreHouseholdGroceryRepository(
      FirebaseFirestore.instance,
      householdId: widget.householdId,
    );

    taskCubit.setRemoteRepository(remoteTask);

    final historyRepo = HistoryRepository();
    final remoteHistory = FirestoreHistoryRepository(
      FirebaseFirestore.instance,
      userId: widget.user.uid,
    );
    final writeQueue = WriteQueue(prefs);
    writeQueue.setScope(widget.user.uid, householdId: widget.householdId);
    writeQueue.attachFailureHandler((op, lastError) {
      debugPrint(
        'WriteQueue op permanently failed: type=${op.type}, id=${op.id}, '
        'attempts=${op.attempts}, error=$lastError',
      );
      if (_isGroceryOp(op.type)) {
        unawaited(_persistFailedGroceryOp(prefs, op));
        scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: const Text(
              'Some shopping list changes failed to sync and were saved locally.',
            ),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () {
                unawaited(_retryFailedGroceryOps(prefs, writeQueue));
              },
            ),
          ),
        );
      }
    });
    NotificationService.instance.attachWriteQueue(writeQueue);

    writeQueue.attachOpBuilder(
      (op) => () async {
        switch (op.type) {
          case QueueOpType.saveTask:
            final task = Task.fromMap(op.payload!);
            task.householdId != null
                ? await remoteHouseholdTask.saveTask(task)
                : await remoteTask.saveTask(task);
            break;
          case QueueOpType.saveTasksBatch:
            final rawList = (op.payload?['tasks'] as List?) ?? const [];
            final batchTasks = rawList
                .whereType<Map>()
                .map((m) => Task.fromMap(Map<String, dynamic>.from(m)))
                .toList();
            final hhTasks = batchTasks
                .where((t) => t.householdId != null)
                .toList();
            final personalTasks = batchTasks
                .where((t) => t.householdId == null)
                .toList();
            if (hhTasks.isNotEmpty) {
              await remoteHouseholdTask.saveTasksBatch(hhTasks);
            }
            if (personalTasks.isNotEmpty) {
              await remoteTask.saveTasksBatch(personalTasks);
            }
            break;
          case QueueOpType.deleteTask:
            final prev = op.payload?['_previous'];
            (prev is Map && prev['householdId'] != null)
                ? await remoteHouseholdTask.deleteTask(op.id)
                : await remoteTask.deleteTask(op.id);
            break;
          case QueueOpType.deleteTasksBatch:
            final hhIds = ((op.payload?['householdIds'] as List?) ?? const [])
                .whereType<String>()
                .toList();
            final personalIds =
                ((op.payload?['personalIds'] as List?) ?? const [])
                    .whereType<String>()
                    .toList();
            if (hhIds.isNotEmpty) {
              await remoteHouseholdTask.deleteTasksBatch(hhIds);
            }
            if (personalIds.isNotEmpty) {
              await remoteTask.deleteTasksBatch(personalIds);
            }
            break;
          case QueueOpType.saveShopping:
          case QueueOpType.deleteShopping:
            debugPrint('Dropping legacy shopping op: ${op.type}');
            break;
          case QueueOpType.saveGrocery:
            await remoteHouseholdShopping.saveItem(
              GroceryItem.fromMap(op.payload!.cast<String, dynamic>()),
            );
            break;
          case QueueOpType.deleteGrocery:
            await remoteHouseholdShopping.deleteItem(op.id);
            break;
          case QueueOpType.saveGroceryItemsBatch:
            final rawItems = (op.payload?['items'] as List?) ?? const [];
            final batchItems = rawItems
                .whereType<Map>()
                .map((m) => GroceryItem.fromMap(Map<String, dynamic>.from(m)))
                .toList();
            await remoteHouseholdShopping.saveItemsBatch(batchItems);
            break;
          case QueueOpType.deleteGroceryItemsBatch:
            final batchIds = ((op.payload?['ids'] as List?) ?? const [])
                .whereType<String>()
                .toList();
            await remoteHouseholdShopping.deleteItemsBatch(batchIds);
            break;
          case QueueOpType.saveHistory:
            await remoteHistory.saveRecord(
              CompletionRecord.fromMap(op.payload!.cast<String, dynamic>()),
            );
            break;
          case QueueOpType.deleteHistory:
            await remoteHistory.deleteRecord(op.id);
            break;
        }
      },
    );

    taskCubit.attachWriteQueueAndHistory(writeQueue, historyRepo);
    shoppingCubit.attachWriteQueue(writeQueue);

    final syncService = FirestoreSyncService(FirebaseFirestore.instance);
    _setInitStageLabel('Starting sync service...');
    await syncService.start(
      widget.user.uid,
      taskCubit,
      shoppingCubit,
      householdId: widget.householdId,
    );

    _activeTaskCubit = taskCubit;
    _activeShoppingCubit = shoppingCubit;
    _activeSyncService = syncService;
    _activeWriteQueue = writeQueue;

    return _HouseholdInitData(
      taskCubit: taskCubit,
      shoppingCubit: shoppingCubit,
      syncService: syncService,
      writeQueue: writeQueue,
      groceryRepository: shoppingCubit.repository,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_HouseholdInitData>(
      future: initFuture,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return StageLoadingScaffold(
            controller: _stageController,
            detailsTitle: 'Initialization details',
          );
        }
        if (snap.hasError) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Initialization error'),
                  const SizedBox(height: 8),
                  Text(snap.error.toString()),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      setState(_startInitialize);
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        final data = snap.data!;
        return MultiBlocProvider(
          providers: [
            BlocProvider<TaskCubit>.value(value: data.taskCubit),
            BlocProvider<ShoppingCubit>.value(value: data.shoppingCubit),
          ],
          child: RepositoryProvider<FirestoreSyncService>.value(
            value: data.syncService,
            child: HouseholdAppContent(
              user: widget.user,
              householdId: widget.householdId,
              syncService: data.syncService,
              groceryRepository: data.groceryRepository,
            ),
          ),
        );
      },
    );
  }
}
