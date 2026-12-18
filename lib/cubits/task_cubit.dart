import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/settings_repository.dart';
import '../core/sync_mode.dart';
import '../firestore/remote_task_repository.dart';
import '../models/completion_record.dart';
import '../models/task.dart';
import '../repositories/history_repository.dart';
import '../repositories/task_repository.dart';
import '../services/notification_service.dart';
import '../services/write_queue.dart';
import '../ui/features/tasks/utils/task_date_utils.dart';

part 'task_state.dart';

class TaskCubit extends Cubit<TaskState> {
  final TaskRepository repo;
  RemoteTaskRepository? remoteRepo;
  final SettingsRepository? settings;
  WriteQueue? writeQueue;
  HistoryRepository? historyRepo;
  StreamSubscription<QuerySnapshot>? _tasksSubscription;
  Timer? _syncNotifDebounceTimer;

  // Track IDs of tasks that have been deleted locally but might still
  // exist on the server temporarily.
  final Set<String> _pendingDeletes = {};

  Future<void>? initializationFuture;

  TaskCubit(this.repo, {this.settings, this.writeQueue, this.historyRepo})
    : super(TaskState.initial()) {
    NotificationService.instance.taskUpdatesNotifier.addListener(
      _onNotificationTaskUpdate,
    );
    initializationFuture = load();
  }

  void _onNotificationTaskUpdate() {
    if (isClosed) return;
    final tasks = repo.loadTasks();
    emit(state.copyWith(tasks: tasks));
  }

  Future<void> load() async {
    final tasks = repo.loadTasksPage(offset: 0, limit: 20);
    final all = repo.loadTasks();
    final hasMore = all.length > tasks.length;

    emit(state.copyWith(tasks: tasks, hasMore: hasMore));
    await _syncNotifications(all);

    try {
      final now = DateTime.now();
      final to = now.add(const Duration(days: 90));
      await repo.materializeOccurrences(from: now, to: to);
    } catch (_) {}
  }

  Future<void> loadMore({int pageSize = 20}) async {
    final current = state.tasks;
    final next = repo.loadTasksPage(offset: current.length, limit: pageSize);
    if (next.isEmpty) return;

    final merged = List<Task>.from(current)..addAll(next);
    final all = repo.loadTasks();
    final hasMore = all.length > merged.length;

    emit(state.copyWith(tasks: merged, hasMore: hasMore));
  }

  Future<void> _syncNotifications(
    List<Task> tasks, {
    bool debounce = false,
  }) async {
    if (settings == null) return;
    if (debounce) {
      _syncNotifDebounceTimer?.cancel();
      _syncNotifDebounceTimer = Timer(const Duration(milliseconds: 400), () {
        if (isClosed) return;
        unawaited(_runSyncNotifications(tasks));
      });
      return;
    }
    _syncNotifDebounceTimer?.cancel();
    await _runSyncNotifications(tasks);
  }

  Future<void> _runSyncNotifications(List<Task> tasks) async {
    if (settings == null) return;
    try {
      await NotificationService.instance.syncTaskNotifications(
        tasks: tasks,
        settings: settings!,
      );
    } catch (_) {}
  }

  void _dispatchRemote(
    QueueOp Function() buildOp,
    Future<void> Function() directCall,
  ) {
    final mode = settings?.getSyncMode() ?? SyncMode.sync;
    if (mode == SyncMode.localOnly || remoteRepo == null) return;
    if (writeQueue != null) {
      writeQueue!.enqueueOp(buildOp());
    } else {
      unawaited(directCall());
    }
  }

  List<Task> _allLocalOr(List<Task> fallback) {
    final all = repo.loadTasks();
    return all.isEmpty ? fallback : all;
  }

  Future<void> addTask(Task task) async {
    // If we are re-adding a task (e.g. undoing a delete), clear the pending delete flag
    _pendingDeletes.remove(task.id);

    final pending = task.copyWith(syncStatus: SyncStatus.pending);
    final list = List<Task>.from(state.tasks)..add(pending);
    await repo.upsertTask(pending);

    try {
      NotificationService.instance.show('Task created', task.title);
    } catch (_) {}
    await _syncNotifications(_allLocalOr(list));

    _dispatchRemote(() {
      final payload = pending.toMap();
      try {
        payload['_isNew'] = true;
      } catch (_) {}
      return QueueOp(
        type: QueueOpType.saveTask,
        id: pending.id,
        payload: payload,
      );
    }, () => remoteRepo!.saveTask(task));

    if (!isClosed) emit(state.copyWith(tasks: list));
  }

  Future<void> addTasksBatch(List<Task> tasks) async {
    if (tasks.isEmpty) return;
    final pendingTasks = <Task>[];
    for (final task in tasks) {
      _pendingDeletes.remove(task.id);
      pendingTasks.add(task.copyWith(syncStatus: SyncStatus.pending));
    }

    final list = List<Task>.from(state.tasks)..addAll(pendingTasks);
    await repo.upsertTasks(pendingTasks);
    await _syncNotifications(_allLocalOr(list));

    _dispatchBatchSave(pendingTasks, const {});
    if (!isClosed) emit(state.copyWith(tasks: list));
  }

  Future<void> removeLocalTask(String id) async {
    try {
      final list = List<Task>.from(state.tasks)..removeWhere((t) => t.id == id);
      await repo.deleteTask(id);
      await _syncNotifications(_allLocalOr(list));
      if (!isClosed) emit(state.copyWith(tasks: list));
    } catch (_) {}
  }

  Future<void> updateTask(Task task) async {
    final pending = task.copyWith(syncStatus: SyncStatus.pending);
    final prev = state.tasks.firstWhere(
      (t) => t.id == task.id,
      orElse: () => task,
    );
    final list = state.tasks.map((t) => t.id == task.id ? pending : t).toList();

    // Optimistic UI update: emit immediately so the item moves in the UI
    // as soon as the user toggles the checkbox.
    if (!isClosed) emit(state.copyWith(tasks: list));

    // Persist in background; if persistence fails we'll still have shown the
    // optimistic update. Persisting errors are swallowed to avoid crashing
    // the UI flow here.
    try {
      await repo.upsertTask(pending);
    } catch (_) {}

    try {
      NotificationService.instance.show('Task updated', task.title);
    } catch (_) {}
    await _syncNotifications(_allLocalOr(list));

    _dispatchRemote(() {
      final payload = pending.toMap();
      try {
        payload['_previous'] = prev.toMap();
      } catch (_) {}
      return QueueOp(
        type: QueueOpType.saveTask,
        id: pending.id,
        payload: payload,
      );
    }, () => remoteRepo!.saveTask(task));
  }

  Future<void> replaceAll(List<Task> tasks) async {
    try {
      debugPrint('TaskCubit.replaceAll called with ${tasks.length} tasks');

      // Filter out tasks that are pending deletion.
      // This prevents the server stream from resurrecting tasks that we just deleted locally
      // but haven't been deleted on the server yet.
      final filteredTasks = tasks
          .where((t) => !_pendingDeletes.contains(t.id))
          .toList();

      // Clean up _pendingDeletes: if an ID is in _pendingDeletes but NOT in the incoming 'tasks'
      // list (meaning it's gone from the server too), we can stop tracking it.
      _pendingDeletes.removeWhere((id) => !tasks.any((t) => t.id == id));

      await repo.saveTasks(filteredTasks);
      debugPrint(
        'TaskCubit.replaceAll: Emitting state with ${filteredTasks.length} items',
      );
      emit(state.copyWith(tasks: filteredTasks));
      await _syncNotifications(filteredTasks, debounce: true);
    } catch (e, st) {
      debugPrint('TaskCubit.replaceAll ERROR: $e$st');
      // If save/filter fails, try to just emit what we have
      try {
        emit(state.copyWith(tasks: tasks));
      } catch (_) {}
    }
  }

  Future<void> deleteTask(String id) async {
    // Mark as pending delete so sync service ignores it if it comes back
    _pendingDeletes.add(id);

    final idx = state.tasks.indexWhere((t) => t.id == id);
    if (idx == -1) return;
    final prev = state.tasks[idx];
    final list = List<Task>.from(state.tasks)..removeAt(idx);
    await repo.deleteTask(id);
    try {
      NotificationService.instance.show('Task deleted', id);
    } catch (_) {}
    await _syncNotifications(_allLocalOr(list));
    final mode = settings?.getSyncMode() ?? SyncMode.sync;
    if (mode != SyncMode.localOnly) {
      if (remoteRepo != null) {
        if (writeQueue != null) {
          final payload = <String, dynamic>{};
          try {
            payload['_previous'] = prev.toMap();
          } catch (_) {}
          writeQueue!.enqueueOp(
            QueueOp(type: QueueOpType.deleteTask, id: id, payload: payload),
          );
        } else {
          unawaited(remoteRepo!.deleteTask(id).catchError((_) {}));
        }
      }
    }
    if (!isClosed) emit(state.copyWith(tasks: list));
  }

  Future<void> restoreTaskFromMap(Map<String, dynamic> m) async {
    try {
      final t = Task.fromMap(Map<String, dynamic>.from(m));
      // If we are restoring, unmark it from pending deletes
      _pendingDeletes.remove(t.id);

      final list = List<Task>.from(state.tasks);
      final idx = list.indexWhere((x) => x.id == t.id);
      if (idx != -1) {
        list[idx] = t;
      } else {
        list.add(t);
      }
      await repo.upsertTask(t);
      await _syncNotifications(_allLocalOr(list));
      if (!isClosed) emit(state.copyWith(tasks: list));
    } catch (_) {}
  }

  Future<void> archiveTask(String id) async {
    final idx = state.tasks.indexWhere((t) => t.id == id);
    if (idx == -1) return;
    final t = state.tasks[idx];
    final updated = t.copyWith(archived: true, syncStatus: SyncStatus.pending);
    final list = state.tasks.map((x) => x.id == id ? updated : x).toList();
    await repo.upsertTask(updated);
    await _syncNotifications(_allLocalOr(list));
    _dispatchRemote(() {
      final payload = updated.toMap();
      try {
        payload['_previous'] = t.toMap();
      } catch (_) {}
      return QueueOp(type: QueueOpType.saveTask, id: id, payload: payload);
    }, () => remoteRepo!.saveTask(updated));
    if (!isClosed) emit(state.copyWith(tasks: list));
  }

  Future<void> bulkDelete(List<String> ids) async {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    // Add all to pending deletes
    _pendingDeletes.addAll(idSet);

    final prevs = state.tasks.where((t) => idSet.contains(t.id)).toList();
    final list = List<Task>.from(state.tasks)
      ..removeWhere((t) => idSet.contains(t.id));
    await repo.deleteTasks(idSet);
    await _syncNotifications(_allLocalOr(list));

    final mode = settings?.getSyncMode() ?? SyncMode.sync;
    if (mode != SyncMode.localOnly && remoteRepo != null) {
      if (writeQueue != null) {
        final householdIds = <String>[];
        final personalIds = <String>[];
        for (final id in idSet) {
          final prev = prevs.where((p) => p.id == id).firstOrNull;
          if (prev?.householdId != null) {
            householdIds.add(id);
          } else {
            personalIds.add(id);
          }
        }
        writeQueue!.enqueueOp(
          QueueOp(
            type: QueueOpType.deleteTasksBatch,
            id: 'batch_del_${DateTime.now().millisecondsSinceEpoch}',
            payload: <String, dynamic>{
              'householdIds': householdIds,
              'personalIds': personalIds,
            },
          ),
        );
      } else {
        unawaited(
          remoteRepo!.deleteTasksBatch(idSet.toList()).catchError((_) {}),
        );
      }
    }
    if (!isClosed) emit(state.copyWith(tasks: list));
  }

  Future<void> bulkArchive(List<String> ids) async {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final prevById = <String, Task>{};
    final updatedTasks = <Task>[];
    final list = state.tasks.map((t) {
      if (!idSet.contains(t.id)) return t;
      prevById[t.id] = t;
      final updated = t.copyWith(
        archived: true,
        syncStatus: SyncStatus.pending,
      );
      updatedTasks.add(updated);
      return updated;
    }).toList();
    if (updatedTasks.isEmpty) return;

    await repo.upsertTasks(updatedTasks);
    await _syncNotifications(_allLocalOr(list));
    _dispatchBatchSave(updatedTasks, prevById);
    if (!isClosed) emit(state.copyWith(tasks: list));
  }

  /// Batch-reschedules multiple tasks in a single persistence & emit cycle.
  ///
  /// Returns the previous [Task] snapshots for all modified tasks so the caller
  /// can support one-tap undo via [restoreTasks].
  Future<List<Task>> batchRescheduleTasks(
    Map<String, DateTime> updates, {
    bool incrementPutOff = false,
  }) async {
    if (updates.isEmpty) return const [];

    final previousSnapshots = <Task>[];
    final modifiedTasks = <Task>[];

    final nextList = state.tasks.map((t) {
      final target = updates[t.id];
      if (target == null) return t;
      previousSnapshots.add(t);
      final updated = t.copyWith(
        deadline: target,
        inactiveUntil: t.isRepeating ? target : t.inactiveUntil,
        putOffCount: incrementPutOff ? t.putOffCount + 1 : t.putOffCount,
        syncStatus: SyncStatus.pending,
      );
      modifiedTasks.add(updated);
      return updated;
    }).toList();

    if (modifiedTasks.isEmpty) return const [];

    // Optimistic UI update.
    if (!isClosed) emit(state.copyWith(tasks: nextList));

    try {
      await repo.upsertTasks(modifiedTasks);
    } catch (_) {}

    await _syncNotifications(_allLocalOr(nextList));

    final prevById = {for (final p in previousSnapshots) p.id: p};
    _dispatchBatchSave(modifiedTasks, prevById);

    return previousSnapshots;
  }

  /// Restores a list of [Task] snapshots in a single persistence & emit cycle.
  Future<void> restoreTasks(List<Task> previousSnapshots) async {
    if (previousSnapshots.isEmpty) return;

    final byId = {for (final t in previousSnapshots) t.id: t};
    final currentById = {for (final t in state.tasks) t.id: t};
    final restoredTasks = <Task>[];

    final nextList = state.tasks.map((t) {
      final prev = byId[t.id];
      if (prev == null) return t;
      final restored = prev.copyWith(syncStatus: SyncStatus.pending);
      restoredTasks.add(restored);
      return restored;
    }).toList();

    if (restoredTasks.isEmpty) return;

    if (!isClosed) emit(state.copyWith(tasks: nextList));

    try {
      await repo.upsertTasks(restoredTasks);
    } catch (_) {}

    await _syncNotifications(_allLocalOr(nextList));

    _dispatchBatchSave(restoredTasks, currentById);
  }

  void _dispatchBatchSave(
    List<Task> updatedTasks,
    Map<String, Task> previousById,
  ) {
    if (updatedTasks.isEmpty) return;
    final mode = settings?.getSyncMode() ?? SyncMode.sync;
    if (mode == SyncMode.localOnly || remoteRepo == null) return;

    if (writeQueue != null) {
      writeQueue!.enqueueOp(
        QueueOp(
          type: QueueOpType.saveTasksBatch,
          id: 'batch_${DateTime.now().millisecondsSinceEpoch}',
          payload: <String, dynamic>{
            'tasks': updatedTasks.map((t) => t.toMap()).toList(),
          },
        ),
      );
    } else {
      unawaited(remoteRepo!.saveTasksBatch(updatedTasks));
    }
  }

  void setRemoteRepository(RemoteTaskRepository? r) {
    remoteRepo = r;
  }

  void subscribeToTasksStream(Stream<QuerySnapshot> tasksStream) {
    _tasksSubscription?.cancel();
    _tasksSubscription = tasksStream.listen(
      (snapshot) async {
        try {
          final items = <Task>[];
          for (final d in snapshot.docs) {
            try {
              final data = d.data();
              if (data is Map) {
                final map = Map<String, dynamic>.from(data);
                map['id'] ??= d.id;
                items.add(Task.fromMap(map));
              }
            } catch (e) {
              debugPrint('Failed to parse task ${d.id}: $e');
            }
          }

          // Apply pending deletes filter here too just in case
          final filtered = items
              .where((t) => !_pendingDeletes.contains(t.id))
              .toList();
          _pendingDeletes.removeWhere((id) => !items.any((t) => t.id == id));

          await repo.saveTasks(filtered);
          if (isClosed) return;
          emit(state.copyWith(tasks: filtered));
          await _syncNotifications(filtered, debounce: true);
        } catch (e) {
          debugPrint('subscribeToTasksStream error: $e');
        }
      },
      onError: (Object error, StackTrace stack) {
        debugPrint('Tasks stream error: $error');
      },
    );
  }

  @override
  Future<void> close() {
    _syncNotifDebounceTimer?.cancel();
    NotificationService.instance.taskUpdatesNotifier.removeListener(
      _onNotificationTaskUpdate,
    );
    _tasksSubscription?.cancel();
    return super.close();
  }

  // --- CHANGED METHOD ---
  void attachWriteQueueAndHistory(WriteQueue? wq, HistoryRepository? hr) {
    if (wq != null) {
      writeQueue = wq;
      // Pre-fill pending deletes from the persistent queue to prevent
      // resurrection of deleted tasks on app restart.
      final queuedDeletes = wq.getPendingDeleteTaskIds();
      if (queuedDeletes.isNotEmpty) {
        debugPrint(
          'TaskCubit: Restored ${queuedDeletes.length} pending deletes from queue',
        );
        _pendingDeletes.addAll(queuedDeletes);
      }
    }
    if (hr != null) historyRepo = hr;
  }
  // ----------------------

  Future<void> completeOccurrence(
    String taskId,
    String date, {
    String? completedBy,
  }) async {
    final idx = state.tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;
    final t = state.tasks[idx];

    if (historyRepo != null) {
      final rec = CompletionRecord(
        taskId: taskId,
        date: date,
        completedBy: completedBy,
      );
      await historyRepo!.add(rec);
      final mode = settings?.getSyncMode() ?? SyncMode.sync;
      if (mode != SyncMode.localOnly) {
        if (writeQueue != null) {
          writeQueue!.enqueueOp(
            QueueOp(
              type: QueueOpType.saveHistory,
              id: rec.id,
              payload: rec.toMap(),
            ),
          );
        }
      }
    }
    final current = List<String>.from(t.completedDates ?? <String>[]);
    if (!current.contains(date)) current.add(date);

    // Compute next occurrence and set inactiveUntil so the UI can gray out
    // the task until that datetime. Reuse the task's repeatRule/deadline.
    DateTime? computeNext(Task task) {
      if (!task.isRepeating) return null;
      final (:interval, :unit) = parseRepeatRule(task.repeatRule);
      final now = DateTime.now();
      final localDeadline = (task.deadline ?? now).toLocal();
      final hour = localDeadline.hour;
      final minute = localDeadline.minute;
      final startDate = DateTime(
        localDeadline.year,
        localDeadline.month,
        localDeadline.day,
        hour,
        minute,
      );
      final today = DateTime(now.year, now.month, now.day, hour, minute);
      final nextDayStart = DateTime(now.year, now.month, now.day + 1);

      if (unit == 'day') {
        final diffDays = DateTime.utc(today.year, today.month, today.day)
            .difference(
              DateTime.utc(startDate.year, startDate.month, startDate.day),
            )
            .inDays;
        if (diffDays < 0) return startDate.toUtc();
        final remainder = diffDays % interval;
        final offset = remainder == 0 ? 0 : interval - remainder;
        var candidate = DateTime(
          today.year,
          today.month,
          today.day + offset,
          hour,
          minute,
        );
        if (candidate.isBefore(nextDayStart)) {
          candidate = DateTime(
            candidate.year,
            candidate.month,
            candidate.day + interval,
            hour,
            minute,
          );
        }
        return candidate.toUtc();
      }

      if (unit == 'week') {
        final days = task.repeatDays?.isNotEmpty ?? false
            ? task.repeatDays!
            : <int>[startDate.weekday];
        for (int offset = 1; offset <= 366; offset++) {
          final check = DateTime(now.year, now.month, now.day + offset);
          if (!days.contains(check.weekday)) continue;
          final diff = DateTime.utc(check.year, check.month, check.day)
              .difference(
                DateTime.utc(startDate.year, startDate.month, startDate.day),
              )
              .inDays;
          if (diff < 0) continue;
          final weekIndex = diff ~/ 7;
          if (weekIndex % interval != 0) continue;
          return DateTime(
            check.year,
            check.month,
            check.day,
            hour,
            minute,
          ).toUtc();
        }
        return null;
      }

      if (unit == 'month') {
        final days = task.repeatDays?.isNotEmpty ?? false
            ? task.repeatDays!
            : <int>[startDate.day];
        for (int m = 0; m <= 24; m++) {
          final monthCandidate = DateTime(now.year, now.month + m, 1);
          final monthDiff =
              (monthCandidate.year - startDate.year) * 12 +
              (monthCandidate.month - startDate.month);
          if (monthDiff < 0 || monthDiff % interval != 0) continue;
          final daysInMonth = DateTime(
            monthCandidate.year,
            monthCandidate.month + 1,
            0,
          ).day;
          for (final d in days) {
            if (d < 1 || d > daysInMonth) continue;
            final candidate = DateTime(
              monthCandidate.year,
              monthCandidate.month,
              d,
              hour,
              minute,
            );
            if (!candidate.isBefore(nextDayStart)) return candidate.toUtc();
          }
        }
      }
      return null;
    }

    final next = computeNext(t);

    await updateTask(t.copyWith(completedDates: current, inactiveUntil: next));
    try {
      NotificationService.instance.show('Task completed', '${t.title} — $date');
    } catch (_) {}
  }

  Future<void> uncompleteOccurrence(String taskId, String date) async {
    final idx = state.tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;
    final t = state.tasks[idx];

    if (historyRepo != null) {
      final recs = historyRepo!.forTaskOnDate(taskId, date);
      for (final r in recs) {
        await historyRepo!.remove(r.id);
        final mode = settings?.getSyncMode() ?? SyncMode.sync;
        if (mode != SyncMode.localOnly) {
          if (writeQueue != null) {
            writeQueue!.enqueueOp(
              QueueOp(type: QueueOpType.deleteHistory, id: r.id),
            );
          }
        }
      }
    }
    final current = List<String>.from(t.completedDates ?? <String>[]);
    current.remove(date);
    await updateTask(t.copyWith(completedDates: current));
    try {
      NotificationService.instance.show(
        'Task uncompleted',
        '${t.title} — $date',
      );
    } catch (_) {}
  }

  Future<void> markTaskSyncFailed(String taskId, String? error) async {
    try {
      final t = state.tasks.firstWhere((t) => t.id == taskId);
      final updated = t.copyWith(
        syncStatus: SyncStatus.failed,
        lastSyncError: error,
        isRetrying: false,
      );
      await repo.updateTask(updated);
      final list = state.tasks
          .map((x) => x.id == taskId ? updated : x)
          .toList();
      emit(state.copyWith(tasks: list));
    } catch (_) {}
  }

  Future<bool> retryTask(String taskId) async {
    try {
      final mode = settings?.getSyncMode() ?? SyncMode.sync;
      if (mode == SyncMode.localOnly) return false;
      if (writeQueue == null && remoteRepo == null) return false;

      final t = state.tasks.firstWhere((t) => t.id == taskId);
      final updating = t.copyWith(
        syncStatus: SyncStatus.syncing,
        lastSyncError: null,
        isRetrying: true,
      );
      await repo.updateTask(updating);
      final list = state.tasks
          .map((x) => x.id == taskId ? updating : x)
          .toList();
      if (!isClosed) emit(state.copyWith(tasks: list));

      if (writeQueue != null) {
        writeQueue!.enqueueOp(
          QueueOp(
            type: QueueOpType.saveTask,
            id: updating.id,
            payload: updating.toMap(),
          ),
        );
        final pending = updating.copyWith(
          syncStatus: SyncStatus.pending,
          isRetrying: false,
        );
        await repo.updateTask(pending);
        final list2 = state.tasks
            .map((x) => x.id == taskId ? pending : x)
            .toList();
        if (!isClosed) emit(state.copyWith(tasks: list2));
        return true;
      } else if (remoteRepo != null) {
        try {
          await remoteRepo!.saveTask(updating);
          final done = updating.copyWith(
            syncStatus: SyncStatus.synced,
            isRetrying: false,
          );
          await repo.updateTask(done);
          final list3 = state.tasks
              .map((x) => x.id == taskId ? done : x)
              .toList();
          if (!isClosed) emit(state.copyWith(tasks: list3));
          return true;
        } catch (e) {
          await markTaskSyncFailed(taskId, e.toString());
          return false;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<int> retryAllFailed() async {
    final failed = state.tasks
        .where((t) => t.syncStatus == SyncStatus.failed)
        .toList();
    if (failed.isEmpty) return 0;
    var succeeded = 0;
    for (final t in failed) {
      try {
        final ok = await retryTask(t.id);
        if (ok) succeeded++;
      } catch (_) {}
    }
    return succeeded;
  }

  Future<void> completeAllTasks() async {
    final nowStr = toIsoDateString(DateTime.now());
    final prevs = state.tasks.where((t) => !t.completed).toList();
    if (prevs.isEmpty) return;

    final updatedTasks = state.tasks.map((t) {
      if (t.completed) return t;
      if (t.isRepeating) {
        final currentDates = List<String>.from(t.completedDates ?? <String>[]);
        if (!currentDates.contains(nowStr)) currentDates.add(nowStr);
        return t.copyWith(
          completedDates: currentDates,
          syncStatus: SyncStatus.pending,
        );
      } else {
        return t.copyWith(completed: true, syncStatus: SyncStatus.pending);
      }
    }).toList();

    final prevIds = prevs.map((t) => t.id).toSet();
    final modified = updatedTasks.where((t) => prevIds.contains(t.id)).toList();

    try {
      await repo.upsertTasks(modified);
    } catch (_) {}

    final prevById = {for (final p in prevs) p.id: p};
    _dispatchBatchSave(modified, prevById);

    if (!isClosed) emit(state.copyWith(tasks: updatedTasks));
    await _syncNotifications(_allLocalOr(updatedTasks));
  }
}
