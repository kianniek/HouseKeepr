import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../cubits/shopping_cubit.dart';
import '../cubits/task_cubit.dart';
import '../models/grocery_item.dart';
import '../models/task.dart';

class FirestoreSyncService {
  final FirebaseFirestore firestore;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _tasksSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _shoppingSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _householdTasksSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _rootTasksSub;

  String? _userId;
  String? _householdId;
  int _startToken = 0;
  int _shoppingRetryAttempt = 0;
  Timer? _shoppingRetryTimer;
  static const int _maxShoppingRetries = 5;

  FirestoreSyncService(this.firestore);

  Future<void> start(
    String userId,
    TaskCubit taskCubit,
    ShoppingCubit shoppingCubit, {
    String? householdId,
  }) async {
    final token = ++_startToken;
    // Await stop to ensure previous listeners are fully detached
    await stop();
    if (token != _startToken) return;
    _userId = userId;
    _householdId = householdId;
    _shoppingRetryAttempt = 0;
    debugPrint(
      'FirestoreSyncService START: userId=$userId householdId=$householdId',
    );

    // 1. User Tasks Listener
    final tasksCol = firestore
        .collection('users')
        .doc(userId)
        .collection('tasks');

    _tasksSub = tasksCol.snapshots().listen(
      (snap) {
        debugPrint(
          'FirestoreSyncService: User tasks snapshot received. Docs: ${snap.docs.length}',
        );
        final serverTasks = snap.docs.map((d) {
          final m = Map<String, dynamic>.from(d.data());
          m['id'] = d.id;
          final ts = d.data()['serverUpdateTimestamp'];
          if (ts is Timestamp) {
            m['lastSyncedAt'] = ts;
            m['serverVersion'] = ts.millisecondsSinceEpoch;
          }
          final t = Task.fromMap(m);
          return t.copyWith(syncStatus: SyncStatus.synced);
        }).toList();

        _mergeAndEmit(taskCubit, serverTasks: serverTasks, source: 'user');
      },
      onError: (e) {
        debugPrint('FirestoreSyncService ERROR (User Tasks): $e');
      },
    );

    // 2. Shopping Listener (use household groceries if available, otherwise user groceries)
    _listenToShopping(
      userId: userId,
      householdId: householdId,
      shoppingCubit: shoppingCubit,
      token: token,
    );

    // 3. Household Tasks Listener
    if (householdId != null && householdId.isNotEmpty) {
      final hhCol = firestore
          .collection('households')
          .doc(householdId)
          .collection('tasks');

      debugPrint('FirestoreSyncService: Listening to $hhCol');

      _householdTasksSub = hhCol.snapshots().listen(
        (snap) {
          debugPrint(
            'FirestoreSyncService: Household tasks snapshot received. Docs: ${snap.docs.length}',
          );
          final serverHouseholdTasks = snap.docs.map((d) {
            final m = Map<String, dynamic>.from(d.data());
            m['id'] = d.id;
            m['householdId'] = householdId;
            final ts = d.data()['serverUpdateTimestamp'];
            if (ts is Timestamp) {
              m['lastSyncedAt'] = ts;
              m['serverVersion'] = ts.millisecondsSinceEpoch;
            }
            final t = Task.fromMap(m);
            return t.copyWith(syncStatus: SyncStatus.synced);
          }).toList();

          _mergeAndEmit(
            taskCubit,
            serverTasks: serverHouseholdTasks,
            source: 'household',
            householdId: householdId,
          );
        },
        onError: (e) {
          debugPrint('FirestoreSyncService ERROR (Household Tasks): $e');
          // If this errors (e.g. Permission Denied), the stream dies.
          // You might consider a fallback query here if needed.
        },
      );
    }
  }

  // Helper to centralize merging logic and reduce code duplication
  void _mergeAndEmit(
    TaskCubit taskCubit, {
    required List<Task> serverTasks,
    required String source,
    String? householdId,
  }) {
    // We grab the current state from the Cubit to preserve tasks from the *other* source
    final currentState = taskCubit.state.tasks;

    // Identify which tasks we need to KEEP from the local state
    List<Task> preserved = [];
    if (source == 'user') {
      // If update is from User stream, keep Household tasks
      preserved = currentState.where((t) => t.householdId != null).toList();
    } else {
      // If update is from Household stream, keep User tasks
      preserved = currentState.where((t) => t.householdId == null).toList();
    }

    // Also keep any local-only pending tasks (that haven't synced yet)
    // to prevent them from being wiped out by an incoming server update.
    final pending = currentState
        .where(
          (t) =>
              t.syncStatus != SyncStatus.synced &&
              // Avoid duplicating if we just added it to 'preserved' above
              !preserved.any((p) => p.id == t.id),
        )
        .toList();

    final combinedMap = <String, Task>{};

    // 1. Add preserved tasks (from the other stream)
    for (final t in preserved) {
      combinedMap[t.id] = t;
    }

    // 2. Add/Overwrite with new server data unless the local task has pending
    // un-uploaded edits.
    final pendingIds = pending.map((t) => t.id).toSet();
    for (final t in serverTasks) {
      if (!pendingIds.contains(t.id)) {
        combinedMap[t.id] = t;
      }
    }

    // 3. Ensure pending local tasks take precedence over incoming server data.
    for (final t in pending) {
      combinedMap[t.id] = t;
    }

    debugPrint(
      'FirestoreSyncService: Merging ($source). Preserved: ${preserved.length}, Server: ${serverTasks.length}, Total: ${combinedMap.length}',
    );

    taskCubit.replaceAll(combinedMap.values.toList());
  }

  /// Pulls down items straight from the cloud nodes bypassing client disk cache wrappers.
  Future<List<GroceryItem>> forceFetchRemoteState() async {
    try {
      if (_userId == null) {
        throw StateError('Cannot force-fetch remote state: userId is not set.');
      }

      final collectionRef = _householdId != null && _householdId!.isNotEmpty
          ? firestore
                .collection('households')
                .doc(_householdId)
                .collection('groceries')
          : firestore.collection('users').doc(_userId).collection('groceries');

      // Critical fix: force metadata to come explicitly from remote servers
      final querySnapshot = await collectionRef.get(
        const GetOptions(source: Source.server),
      );

      final remoteItems = querySnapshot.docs.map((doc) {
        final m = Map<String, dynamic>.from(doc.data());
        m['id'] = doc.id;
        final ts = doc.data()['serverUpdateTimestamp'];
        if (ts is Timestamp) {
          m['serverVersion'] = ts.millisecondsSinceEpoch;
        }
        return GroceryItem.fromMap(m);
      }).toList();

      return remoteItems;
    } catch (e) {
      // Handle network errors gracefully
      rethrow;
    }
  }

  void _listenToShopping({
    required String userId,
    required String? householdId,
    required ShoppingCubit shoppingCubit,
    required int token,
  }) {
    if (token != _startToken) return;
    _shoppingRetryTimer?.cancel();
    _shoppingRetryTimer = null;
    final oldSub = _shoppingSub;
    _shoppingSub = null;
    if (oldSub != null) {
      unawaited(oldSub.cancel());
    }

    final isHousehold = householdId != null && householdId.isNotEmpty;
    final shoppingCol = isHousehold
        ? firestore
              .collection('households')
              .doc(householdId)
              .collection('groceries')
        : firestore.collection('users').doc(userId).collection('groceries');
    final shoppingSource = isHousehold
        ? 'Household Groceries'
        : 'User Groceries';

    _shoppingSub = shoppingCol.snapshots().listen(
      (snap) {
        _shoppingRetryAttempt = 0;
        debugPrint(
          'FirestoreSyncService: $shoppingSource snapshot received. Docs: ${snap.docs.length}',
        );
        final items = snap.docs.map((d) {
          final m = Map<String, dynamic>.from(d.data());
          m['id'] = d.id;
          final ts = d.data()['serverUpdateTimestamp'];
          if (ts is Timestamp) {
            m['serverVersion'] = ts.millisecondsSinceEpoch;
          }
          return GroceryItem.fromMap(m);
        }).toList();
        shoppingCubit.syncRemoteItems(items);
      },
      onError: (e) {
        debugPrint('FirestoreSyncService ERROR ($shoppingSource): $e');
        if (token != _startToken) return;
        final failedSub = _shoppingSub;
        _shoppingSub = null;
        if (failedSub != null) {
          unawaited(failedSub.cancel());
        }
        if (_shoppingRetryAttempt >= _maxShoppingRetries) {
          debugPrint(
            'FirestoreSyncService: giving up on $shoppingSource after '
            '$_maxShoppingRetries retry attempts.',
          );
          return;
        }
        final delaySeconds = (1 << _shoppingRetryAttempt).clamp(1, 30);
        _shoppingRetryAttempt++;
        debugPrint(
          'FirestoreSyncService: scheduling $shoppingSource resubscribe '
          'attempt $_shoppingRetryAttempt/$_maxShoppingRetries in ${delaySeconds}s',
        );
        _shoppingRetryTimer?.cancel();
        _shoppingRetryTimer = Timer(Duration(seconds: delaySeconds), () {
          if (token != _startToken) return;
          _listenToShopping(
            userId: userId,
            householdId: householdId,
            shoppingCubit: shoppingCubit,
            token: token,
          );
        });
      },
    );
  }

  Future<void> stop() async {
    debugPrint('FirestoreSyncService STOP');
    _shoppingRetryTimer?.cancel();
    _shoppingRetryTimer = null;
    _shoppingRetryAttempt = 0;
    await _tasksSub?.cancel();
    _tasksSub = null;
    await _shoppingSub?.cancel();
    _shoppingSub = null;
    await _householdTasksSub?.cancel();
    _householdTasksSub = null;
    await _rootTasksSub?.cancel();
    _rootTasksSub = null;
  }
}
