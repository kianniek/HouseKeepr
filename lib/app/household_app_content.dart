import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:housekeepr/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../cubits/shopping_cubit.dart';
import '../models/grocery_item.dart';
import '../repositories/grocery_repository.dart';
import '../repositories/local_medication_repository.dart';
import '../services/app_action_handler.dart';
import '../services/firestore_sync_service.dart';
import '../services/wear_sync_service.dart';
import '../services/widget_service.dart';
import 'app_keys.dart';

class HouseholdAppContent extends StatefulWidget {
  final User user;
  final String householdId;
  final FirestoreSyncService syncService;
  final GroceryRepository groceryRepository;

  const HouseholdAppContent({
    super.key,
    required this.user,
    required this.householdId,
    required this.syncService,
    required this.groceryRepository,
  });

  @override
  State<HouseholdAppContent> createState() => _HouseholdAppContentState();
}

class _HouseholdAppContentState extends State<HouseholdAppContent>
    with WidgetsBindingObserver {
  StreamSubscription? shoppingWidgetSub;
  Timer? _shoppingWidgetDebounce;
  late MethodChannel widgetActionChannel;
  Timer? _healthConnectSyncTimer;
  bool _processingPendingToggles = false;
  List<GroceryItem>? _lastWidgetItems;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Listen to ShoppingCubit and push item changes to the widget with debounce.
    // Skip emissions where items are unchanged (e.g. Quick Add draftText churn).
    final shoppingCubit = context.read<ShoppingCubit>();
    _lastWidgetItems = shoppingCubit.state.items;
    shoppingWidgetSub = shoppingCubit.stream.listen((state) {
      if (listEquals(_lastWidgetItems, state.items)) return;
      _lastWidgetItems = state.items;
      _shoppingWidgetDebounce?.cancel();
      _shoppingWidgetDebounce = Timer(const Duration(milliseconds: 300), () {
        if (mounted) {
          WidgetService.instance.updateWidgetImmediate(state.items);
        }
      });
      WearSyncService.instance.scheduleShoppingSnapshot(state.items);
    });

    // Headless Wear OS Data Layer sync (Android-only, Web-safe, fail-silent).
    unawaited(
      WearSyncService.instance.init(
        shoppingCubit: shoppingCubit,
        householdId: widget.householdId,
      ),
    );

    // Set up widget action channel
    widgetActionChannel = const MethodChannel('housekeepr/widget_actions');
    checkWidgetAction();

    // Process any pending toggles from the widget on startup
    processPendingToggles();

    // Sync Health Connect on every app startup and periodically every hour.
    unawaited(_syncHealthConnect(force: true));
    _healthConnectSyncTimer = Timer.periodic(
      const Duration(hours: 1),
      (_) => unawaited(_syncHealthConnect()),
    );
  }

  Future<void> _syncHealthConnect({bool force = false}) async {
    final store = LocalHealthDataStore();
    try {
      await OpenGymLauncher.syncHealthConnectIfEnabled(store, force: force);
    } finally {
      await store.close();
    }
  }

  Future<void> checkWidgetAction() async {
    try {
      final result = await widgetActionChannel.invokeMethod<String>(
        'getWidgetAction',
      );
      if (result == 'open_shopping' && mounted) {
        final homeScreenState = homeScreenKey.currentState;
        homeScreenState?.selectTab(HomeTab.shopping);
      }
    } catch (e) {
      debugPrint('Error checking widget action: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_handleResume());
    } else if (state == AppLifecycleState.paused && mounted) {
      final items = context.read<ShoppingCubit>().state.items;
      WidgetService.instance.updateWidgetImmediate(items);
    }
  }

  Future<void> _handleResume() async {
    await processPendingToggles();
    if (mounted) {
      final items = context.read<ShoppingCubit>().state.items;
      await WidgetService.instance.updateWidgetImmediate(items);
    }
    unawaited(_syncPillWidgetOnResume());
    unawaited(checkWidgetAction());
    if (mounted) {
      unawaited(AppActionHandler().checkWidgetConfigContext(context));
    }
    unawaited(_syncHealthConnect());
    unawaited(_syncWearOnResume());
  }

  Future<void> _syncWearOnResume() async {
    await WearSyncService.instance.processPendingMutations();
    await WearSyncService.instance.pushAllSnapshots();
  }

  Future<void> _syncPillWidgetOnResume() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final repo = LocalMedicationRepository(prefs: prefs);
      await WidgetService.instance.processPendingPillToggles(repo);
      final summary = await repo.getWidgetSummary(DateTime.now());
      await WidgetService.instance.updateMedicationWidget(summary);
    } catch (_) {}
  }

  Future<void> processPendingToggles() async {
    if (_processingPendingToggles) return;
    _processingPendingToggles = true;
    try {
      final pendingIds = await WidgetService.instance.processPendingToggles();
      if (pendingIds.isEmpty || !mounted) return;
      final shoppingCubit = context.read<ShoppingCubit>();
      await shoppingCubit.toggleItemsBatch(pendingIds);
    } catch (e) {
      debugPrint('Error processing pending widget toggles: $e');
    } finally {
      _processingPendingToggles = false;
    }
  }

  @override
  void dispose() {
    _shoppingWidgetDebounce?.cancel();
    _healthConnectSyncTimer?.cancel();
    unawaited(WearSyncService.instance.dispose());
    WidgetsBinding.instance.removeObserver(this);
    shoppingWidgetSub?.cancel();
    widget.syncService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HomeScreen(key: homeScreenKey, householdId: widget.householdId);
  }
}
