import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/task.dart';

class TaskRepository {
  final SharedPreferences prefs;
  final _uuid = const Uuid();

  TaskRepository(this.prefs);

  static const _kLegacyKey = 'tasks_v1';
  Future<void>? _migrationFuture;

  /// Migrate legacy SharedPreferences storage (string-list JSON) into Hive.
  Future<void> _migrateFromPrefsIfNeeded() {
    return _migrationFuture ??= _runMigrationFromPrefs();
  }

  Future<void> _runMigrationFromPrefs() async {
    try {
      if (prefs.getStringList(_kLegacyKey) != null) {
        final raw = prefs.getStringList(_kLegacyKey) ?? <String>[];
        if (raw.isNotEmpty) {
          final box = _box;
          final meta = _meta;
          final ids = <String>[];
          for (final s in raw) {
            try {
              final decoded = json.decode(s);
              if (decoded is Map) {
                final map = Map<String, dynamic>.from(decoded);
                final t = Task.fromMap(map);
                if (t.id.isNotEmpty) {
                  await box.put(t.id, t.toMap());
                  ids.add(t.id);
                }
              }
            } catch (_) {}
          }
          if (ids.isNotEmpty) await meta.put('order', ids);
        }
        await prefs.remove(_kLegacyKey);
      }
    } catch (_) {}
  }

  Box get _box => Hive.box('tasks');
  Box get _meta => Hive.box('tasks_meta');

  List<Task> loadTasks() {
    // If legacy SharedPreferences storage exists, parse and return it
    // synchronously so callers (tests) get the expected items immediately.
    if (prefs.getStringList(_kLegacyKey) != null) {
      final raw = prefs.getStringList(_kLegacyKey) ?? <String>[];
      final parsed = <Task>[];
      for (final s in raw) {
        try {
          final decoded = json.decode(s);
          if (decoded is Map) {
            parsed.add(Task.fromMap(Map<String, dynamic>.from(decoded)));
          }
        } catch (_) {}
      }
      // Kick off background migration to Hive
      Future.microtask(() => _migrateFromPrefsIfNeeded());
      return parsed;
    }

    final order = _meta.get('order') as List<dynamic>?;
    final out = <Task>[];
    if (order != null && order.isNotEmpty) {
      final seenIds = <String>{};
      for (final id in order.whereType<String>()) {
        final raw = _box.get(id);
        if (raw == null) continue;
        try {
          out.add(Task.fromMap(Map<String, dynamic>.from(raw)));
          seenIds.add(id);
        } catch (_) {}
      }
      for (final entry in _box.toMap().entries) {
        final key = entry.key?.toString();
        if (key == null || seenIds.contains(key)) continue;
        try {
          out.add(Task.fromMap(Map<String, dynamic>.from(entry.value)));
        } catch (_) {}
      }
    } else {
      for (final raw in _box.values) {
        try {
          out.add(Task.fromMap(Map<String, dynamic>.from(raw)));
        } catch (_) {}
      }
    }
    return out;
  }

  List<Task> loadTasksPage({
    int offset = 0,
    int limit = 20,
    bool includeArchived = false,
  }) {
    final all = loadTasks();
    final filtered = includeArchived
        ? all
        : all.where((t) => t.archived == false).toList();
    if (offset >= filtered.length) return <Task>[];
    final end = (offset + limit) < filtered.length
        ? (offset + limit)
        : filtered.length;
    return filtered.sublist(offset, end);
  }

  Future<void> saveTasks(List<Task> tasks) async {
    // 1. Persist the tasks themselves
    // Write incoming tasks and remove any stale tasks that are no longer
    // present in the provided list. This keeps the local store in sync
    // with the authoritative set (useful when replaceAll/save is used
    // after fetching server snapshots).
    final incomingIds = tasks.map((t) => t.id).toSet();

    // Remove entries that are not in the incoming set.
    final toDelete = _box.keys
        .cast<String>()
        .where((k) => !incomingIds.contains(k))
        .toList();
    if (toDelete.isNotEmpty) {
      await _box.deleteAll(toDelete);
    }

    // Put/update incoming tasks in a single batch
    final toPut = <String, Map<String, dynamic>>{
      for (final t in tasks) t.id: t.toMap(),
    };
    if (toPut.isNotEmpty) {
      await _box.putAll(toPut);
    }

    // 2. Update the stored order to match exactly the incoming tasks' ids.
    // This avoids resurrecting deleted tasks by merging old ids back.
    final orderedIds = tasks.map((t) => t.id).toList();
    await _meta.put('order', orderedIds);
  }

  Future<void> materializeOccurrences({
    required DateTime from,
    required DateTime to,
    int interval = 1,
  }) async {
    // No longer generating synthetic task occurrences.
    // Repeating tasks are now shown/hidden based on their repeat schedule,
    // and completion is tracked via completedDates array.
    return;
  }

  Future<Task> createTask({required String title, String? description}) async {
    final task = Task(id: _uuid.v4(), title: title, description: description);
    await _box.put(task.id, task.toMap());
    final order =
        (_meta.get('order') as List<dynamic>?)?.whereType<String>().toList() ??
        <String>[];
    order.add(task.id);
    await _meta.put('order', order);
    return task;
  }

  Future<void> createTaskObject(Task task) async {
    await _box.put(task.id, task.toMap());
    final order =
        (_meta.get('order') as List<dynamic>?)?.whereType<String>().toList() ??
        <String>[];
    order.add(task.id);
    await _meta.put('order', order);
  }

  Future<void> updateTask(Task task) async {
    if (_box.containsKey(task.id)) {
      await _box.put(task.id, task.toMap());
    }
  }

  /// Inserts or updates [task] without removing unrelated/unpaginated/archived
  /// tasks from Hive. Appends [task.id] to `tasks_meta['order']` if absent.
  Future<void> upsertTask(Task task) async {
    await _box.put(task.id, task.toMap());
    final order =
        (_meta.get('order') as List<dynamic>?)?.whereType<String>().toList() ??
        <String>[];
    if (!order.contains(task.id)) {
      order.add(task.id);
      await _meta.put('order', order);
    }
  }

  /// Inserts or updates [tasks] in batch without removing unrelated/unpaginated/
  /// archived tasks from Hive.
  Future<void> upsertTasks(List<Task> tasks) async {
    if (tasks.isEmpty) return;
    final entries = <String, Map<String, dynamic>>{
      for (final t in tasks) t.id: t.toMap(),
    };
    await _box.putAll(entries);
    final order =
        (_meta.get('order') as List<dynamic>?)?.whereType<String>().toList() ??
        <String>[];
    final seen = order.toSet();
    var orderChanged = false;
    for (final t in tasks) {
      if (seen.add(t.id)) {
        order.add(t.id);
        orderChanged = true;
      }
    }
    if (orderChanged) {
      await _meta.put('order', order);
    }
  }

  Future<void> deleteTask(String id) async {
    await _box.delete(id);
    final order =
        (_meta.get('order') as List<dynamic>?)?.whereType<String>().toList() ??
        <String>[];
    order.removeWhere((s) => s == id);
    await _meta.put('order', order);
  }

  Future<void> deleteTasks(Iterable<String> ids) async {
    final idSet = ids.toSet();
    if (idSet.isEmpty) return;
    await _box.deleteAll(idSet);
    final order =
        (_meta.get('order') as List<dynamic>?)?.whereType<String>().toList() ??
        <String>[];
    order.removeWhere(idSet.contains);
    await _meta.put('order', order);
  }
}
