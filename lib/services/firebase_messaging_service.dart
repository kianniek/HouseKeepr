import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../cubits/shopping_cubit.dart';
import '../firebase_options.dart';
import '../firestore/firestore_household_grocery_repository.dart';
import '../services/household_service.dart';
import '../services/widget_service.dart';

const String _kCachedHouseholdIdKey = 'fcm_cached_household_id_v1';

// In-isolate coalescing state so rapid silent-push bursts don't trigger N
// redundant Firestore full-collection reads.
bool _bgSyncInFlight = false;
bool _bgSyncPending = false;
String? _bgPendingHouseholdId;

Future<void> _runCoalescedBackgroundSync(String householdId) async {
  _bgPendingHouseholdId = householdId;
  if (_bgSyncInFlight) {
    _bgSyncPending = true;
    return;
  }
  _bgSyncInFlight = true;
  try {
    do {
      _bgSyncPending = false;
      final targetHouseholdId = _bgPendingHouseholdId ?? householdId;
      // Short coalesce window for back-to-back mutations in the same isolate.
      await Future.delayed(const Duration(milliseconds: 500));
      final groceryRepo = FirestoreHouseholdGroceryRepository(
        FirebaseFirestore.instance,
        householdId: targetHouseholdId,
      );
      final items = await groceryRepo.loadItems();
      await WidgetService.instance.init();
      await WidgetService.instance.updateWidgetImmediate(items);
    } while (_bgSyncPending);
  } catch (e) {
    debugPrint('Firebase Messaging: background sync failed: $e');
  } finally {
    _bgSyncInFlight = false;
  }
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // If you're going to use other Firebase services in the background, such as Firestore,
  // make sure you call `initializeApp` before using other Firebase services.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  debugPrint('Handling a background message: ${message.messageId}');

  if (message.data['action'] == 'update_shopping_list' ||
      message.data['type'] == 'shopping_update') {
    final groceryId = message.data['groceryId'];
    final operation = message.data['operation'];
    debugPrint(
      'Firebase Messaging: Received silent shopping list update in background '
      '(groceryId=$groceryId, op=$operation)',
    );

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    // Prefer payload householdId, then cached SharedPreferences value, and
    // only query HouseholdService as a fallback.
    String? householdId = message.data['householdId'] as String?;
    final prefs = await SharedPreferences.getInstance();
    if (householdId == null || householdId.isEmpty) {
      householdId = prefs.getString(_kCachedHouseholdIdKey);
    }
    if (householdId == null || householdId.isEmpty) {
      final householdSvc = HouseholdService(FirebaseFirestore.instance);
      householdId = await householdSvc.findHouseholdForUser(uid);
      if (householdId != null && householdId.isNotEmpty) {
        await prefs.setString(_kCachedHouseholdIdKey, householdId);
      }
    }
    if (householdId == null || householdId.isEmpty) return;

    await _runCoalescedBackgroundSync(householdId);
  }
}

class FirebaseMessagingService {
  FirebaseMessagingService._();
  static final FirebaseMessagingService instance = FirebaseMessagingService._();

  ShoppingCubit? _shoppingCubit;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSub;
  String? _currentHouseholdTopic;
  bool _backgroundHandlerRegistered = false;

  Future<void> init({ShoppingCubit? shoppingCubit, String? householdId}) async {
    _shoppingCubit = shoppingCubit;

    if (kIsWeb) {
      return;
    }

    try {
      // Register the top-level background handler as early as possible.
      if (!_backgroundHandlerRegistered) {
        FirebaseMessaging.onBackgroundMessage(
          _firebaseMessagingBackgroundHandler,
        );
        _backgroundHandlerRegistered = true;
      }

      // Cache householdId for background handler lookups.
      final prefs = await SharedPreferences.getInstance();
      if (householdId != null && householdId.isNotEmpty) {
        await prefs.setString(_kCachedHouseholdIdKey, householdId);
      } else {
        await prefs.remove(_kCachedHouseholdIdKey);
      }

      FirebaseMessaging messaging = FirebaseMessaging.instance;
      NotificationSettings settings = await messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      final nextTopic = (householdId != null && householdId.isNotEmpty)
          ? 'household_$householdId'
          : null;
      if (_currentHouseholdTopic != null &&
          _currentHouseholdTopic != nextTopic) {
        await messaging.unsubscribeFromTopic(_currentHouseholdTopic!);
        _currentHouseholdTopic = null;
      }
      if (nextTopic != null && _currentHouseholdTopic != nextTopic) {
        await messaging.subscribeToTopic(nextTopic);
        _currentHouseholdTopic = nextTopic;
      }

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('User granted permission');
      } else if (settings.authorizationStatus ==
          AuthorizationStatus.provisional) {
        debugPrint('User granted provisional permission');
      } else {
        debugPrint('User declined or has not accepted permission');
      }

      await _onMessageSub?.cancel();
      _onMessageSub = FirebaseMessaging.onMessage.listen((
        RemoteMessage message,
      ) {
        debugPrint('Got a message whilst in the foreground!');
        debugPrint('Message data: ${message.data}');

        if (message.notification != null) {
          debugPrint(
            'Message also contained a notification: ${message.notification?.title}',
          );
        }

        unawaited(_handleMessageAction(message, isForeground: true));
      });

      await _onMessageOpenedAppSub?.cancel();
      _onMessageOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((
        RemoteMessage message,
      ) {
        unawaited(_handleMessageAction(message, isForeground: false));
      });

      // Handle initial message if app was terminated
      RemoteMessage? initialMessage = await FirebaseMessaging.instance
          .getInitialMessage();
      if (initialMessage != null) {
        unawaited(_handleMessageAction(initialMessage, isForeground: false));
      }
    } catch (e) {
      debugPrint('Failed to initialize Firebase Messaging: $e');
    }
  }

  Future<void> dispose() async {
    _shoppingCubit = null;
    await _onMessageSub?.cancel();
    _onMessageSub = null;
    await _onMessageOpenedAppSub?.cancel();
    _onMessageOpenedAppSub = null;
    if (!kIsWeb && _currentHouseholdTopic != null) {
      try {
        await FirebaseMessaging.instance.unsubscribeFromTopic(
          _currentHouseholdTopic!,
        );
      } catch (_) {}
      _currentHouseholdTopic = null;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kCachedHouseholdIdKey);
    } catch (_) {}
  }

  Future<void> _handleMessageAction(
    RemoteMessage message, {
    required bool isForeground,
  }) async {
    try {
      if (message.data['action'] == 'update_shopping_list' ||
          message.data['type'] == 'shopping_update') {
        final groceryId = message.data['groceryId'];
        final operation = message.data['operation'];
        if (isForeground) {
          // FirestoreSyncService streams real-time updates in the foreground,
          // so skip a redundant full Hive reload here.
          debugPrint(
            'Firebase Messaging: Foreground shopping update ignored for '
            'reload (groceryId=$groceryId, op=$operation)',
          );
          return;
        }
        final cubit = _shoppingCubit;
        if (cubit != null) {
          debugPrint(
            'Firebase Messaging: Processing shopping list update '
            '(groceryId=$groceryId, op=$operation)',
          );
          await cubit.reloadItems();
        }
      }
    } catch (e) {
      debugPrint('Firebase Messaging: failed to handle message action: $e');
    }
  }
}
