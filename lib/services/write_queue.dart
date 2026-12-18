import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

typedef AsyncOp = Future<void> Function();

enum QueueOpType {
  saveTask,
  deleteTask,
  saveShopping,
  deleteShopping,
  saveHistory,
  deleteHistory,
  saveGrocery,
  deleteGrocery,
  saveTasksBatch,
  deleteTasksBatch,
  saveGroceryItemsBatch,
  deleteGroceryItemsBatch,
}

class QueueOp {
  final QueueOpType type;
  final String id; // document id
  final Map<String, dynamic>? payload; // serialized model data
  int attempts;

  QueueOp({
    required this.type,
    required this.id,
    this.payload,
    this.attempts = 0,
  });

  Map<String, dynamic> toJson() => {
    'type': type.index,
    'id': id,
    'payload': payload,
    'attempts': attempts,
  };

  static QueueOp fromJson(Map<String, dynamic> j) => QueueOp(
    type: QueueOpType.values[j['type'] as int],
    id: j['id'] as String,
    payload: (j['payload'] as Map?)?.cast<String, dynamic>(),
    attempts: (j['attempts'] as int?) ?? 0,
  );
}

class WriteQueue {
  static const _kKey = 'write_queue_v1';
  final SharedPreferences prefs;
  final _queue = <QueueOp>[];
  bool _running = false;
  int _generation = 0;
  String? _userId;

  // optional attached repositories (set when user signs in)
  AsyncOp Function(QueueOp op)? _opBuilder;
  // Optional failure handler called when a persistent QueueOp fails after
  // exhausting retry attempts. Signature: (op, lastError)
  void Function(QueueOp op, Object? lastError)? _failureHandler;

  WriteQueue(this.prefs) {
    _loadFromPrefs();
  }

  // Attach a builder that converts QueueOp -> AsyncOp using concrete repos.
  // Passing null detaches the builder (pauses processing).
  void attachOpBuilder(AsyncOp Function(QueueOp op)? builder) {
    if (builder == null) {
      _generation++;
      _running = false;
    }
    _opBuilder = builder;
    // try to resume running if there are ops
    _run();
  }

  /// Attach a failure handler which will be called when a persisted QueueOp
  /// cannot be completed after all retry attempts. The handler receives the
  /// original [QueueOp] and the last thrown error (if any).
  void attachFailureHandler(void Function(QueueOp op, Object? lastError)? h) {
    _failureHandler = h;
  }

  // Set the active user id for queue scoping. When a user signs in, call
  // setUserId(uid) to load the user's persisted queue. When signing out,
  // call setUserId(null) to clear the in-memory queue.
  // This also attempts to migrate any existing global queue (old key)
  // into the user's queue on first sign-in.
  void setUserId(String? uid) {
    // if unchanged, do nothing
    if (_userId == uid) return;
    _generation++;
    _running = false;
    // If switching to null (sign out), clear in-memory queue and pause
    if (uid == null) {
      _userId = null;
      _queue.clear();
      return;
    }

    // Switching to a concrete user id. Migrate global queue if present.
    final perKey = '${_kKey}_$uid';
    final globalRaw = prefs.getString(_kKey);
    final perRaw = prefs.getString(perKey);
    if (globalRaw != null && perRaw == null) {
      // migrate global -> per-user
      prefs.setString(perKey, globalRaw);
      prefs.remove(_kKey);
    }
    _userId = uid;
    _queue.clear();
    _loadFromPrefs();
    // try to resume processing with any attached builder
    _run();
  }

  void enqueueOp(QueueOp op) {
    _queue.add(op);
    _saveToPrefs();
    _run();
  }

  // Backwards-compatible: allow enqueueing raw AsyncOp (non-persistent)
  void enqueue(AsyncOp op) {
    // wrap into a QueueOp-less execution
    _runRaw(op);
  }

  // --- ADDED METHOD ---
  /// Returns the set of task IDs that are currently queued for deletion.
  /// This helps other components (like TaskCubit) know which tasks should
  /// be hidden from the UI even if the server returns them.
  Set<String> getPendingDeleteTaskIds() {
    final ids = <String>{};
    for (final op in _queue) {
      if (op.type == QueueOpType.deleteTask) {
        ids.add(op.id);
      } else if (op.type == QueueOpType.deleteTasksBatch) {
        final hhIds = (op.payload?['householdIds'] as List?)
            ?.whereType<String>();
        final personalIds = (op.payload?['personalIds'] as List?)
            ?.whereType<String>();
        if (hhIds != null) ids.addAll(hhIds);
        if (personalIds != null) ids.addAll(personalIds);
      }
    }
    return ids;
  }

  /// Returns the set of grocery item IDs that currently have pending save or
  /// delete operations in the queue.
  Set<String> getPendingGroceryIds() {
    final ids = <String>{};
    for (final op in _queue) {
      if (op.type == QueueOpType.saveGrocery ||
          op.type == QueueOpType.deleteGrocery) {
        ids.add(op.id);
      } else if (op.type == QueueOpType.saveGroceryItemsBatch) {
        final items = (op.payload?['items'] as List?)?.whereType<Map>();
        if (items != null) {
          for (final item in items) {
            final id = item['id'];
            if (id is String && id.isNotEmpty) ids.add(id);
          }
        }
      } else if (op.type == QueueOpType.deleteGroceryItemsBatch) {
        final batchIds = (op.payload?['ids'] as List?)?.whereType<String>();
        if (batchIds != null) ids.addAll(batchIds);
      }
    }
    return ids;
  }
  // --------------------

  Future<void> _runRaw(AsyncOp op) async {
    var attempt = 0;
    var success = false;
    while (!success && attempt < 5) {
      try {
        await op();
        success = true;
      } catch (_) {
        attempt++;
        final delay = Duration(milliseconds: 200 * (1 << attempt));
        await Future.delayed(delay);
      }
    }
  }

  Future<void> _run() async {
    if (_running) return;
    if (_queue.isEmpty) return;
    if (_opBuilder == null) return; // cannot process until builder attached
    _running = true;
    final gen = _generation;
    try {
      while (_queue.isNotEmpty && gen == _generation && _opBuilder != null) {
        final op = _queue.first;
        var success = false;
        Object? lastError;
        while (!success && op.attempts < 5) {
          final builder = _opBuilder;
          if (gen != _generation || builder == null) break;
          try {
            final realOp = builder(op);
            await realOp();
            if (gen != _generation) break;
            success = true;
          } catch (e) {
            if (gen != _generation) break;
            lastError = e;
            op.attempts++;
            final delay = Duration(milliseconds: 200 * (1 << op.attempts));
            await Future.delayed(delay);
          }
        }
        if (gen != _generation || _opBuilder == null) break;
        if (!success) {
          try {
            _failureHandler?.call(op, lastError);
          } catch (_) {}
        }
        if (_queue.isNotEmpty && identical(_queue.first, op)) {
          _queue.removeAt(0);
        }
        _saveToPrefs();
      }
    } finally {
      if (gen == _generation) {
        _running = false;
      }
    }
  }

  void _saveToPrefs() {
    final list = _queue.map((e) => e.toJson()).toList();
    final key = _userId == null ? _kKey : '${_kKey}_$_userId';
    prefs.setString(key, jsonEncode(list));
  }

  void _loadFromPrefs() {
    final key = _userId == null ? _kKey : '${_kKey}_$_userId';
    final raw = prefs.getString(key);
    if (raw == null) return;
    try {
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      _queue.clear();
      for (final j in list) {
        _queue.add(QueueOp.fromJson(j));
      }
    } catch (_) {}
  }
}
