import 'dart:convert';

import 'package:health_keepr/health_keepr.dart';
import 'package:http/http.dart' as http;

import '../models/exercise_set.dart';
import '../models/server_connection.dart';
import '../models/workout_log.dart';
import 'open_gym_server_client.dart';

/// Result of a two-way sync pass against a connected self-hosted server.
class SyncResult {
  const SyncResult({
    required this.pushedCount,
    required this.pulledCount,
    required this.syncedAt,
  });

  final int pushedCount;
  final int pulledCount;
  final String syncedAt;
}

/// Handles local JSON export/import and optional two-way server sync.
class OpenGymSyncService {
  OpenGymSyncService({
    required HealthDataStore store,
    OpenGymServerClient? client,
  }) : _store = store,
       _client = client ?? OpenGymServerClient();

  static const String moduleId = 'open_gym';
  static const List<String> syncableCollections = <String>[
    'workouts',
    'templates',
    'exercises',
    'weigh_ins',
    'measurements',
    'programmes',
  ];

  final HealthDataStore _store;
  final OpenGymServerClient _client;

  /// Exports all local OpenGym collections and preferences as a portable JSON string.
  Future<String> exportBackupJson() async {
    final dump = <String, dynamic>{
      'format': 'open_gym_flutter_backup_v1',
      'exportedAt': HealthRecordMetadata.nowUtcIso(),
      'collections': <String, dynamic>{},
    };
    final collections = dump['collections'] as Map<String, dynamic>;
    for (final col in syncableCollections) {
      collections[col] = await _store.readCollection(moduleId, col);
    }
    final prefs = await _store.readRecord(
      moduleId,
      'settings',
      'default_preferences',
    );
    if (prefs != null) {
      dump['preferences'] = prefs;
    }
    return const JsonEncoder.withIndent('  ').convert(dump);
  }

  /// Restores records and preferences from a JSON backup using last-write-wins on `updatedAt`.
  Future<int> importBackupJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('Invalid backup JSON');
    }
    final collections = decoded['collections'];
    if (collections is! Map) {
      throw const FormatException('Missing collections in backup JSON');
    }

    int imported = 0;
    for (final col in syncableCollections) {
      final list = collections[col];
      if (list is! List) continue;
      for (final item in list) {
        if (item is Map) {
          final merged = await _mergeRecord(
            col,
            Map<String, dynamic>.from(item),
            markSynced: false,
          );
          if (merged) imported++;
        }
      }
    }

    final rawPrefs = decoded['preferences'];
    if (rawPrefs is Map) {
      final prefsMap = Map<String, dynamic>.from(rawPrefs);
      prefsMap['id'] ??= 'default_preferences';
      final merged = await _mergeRecord(
        'settings',
        prefsMap,
        markSynced: false,
      );
      if (merged) imported++;
    }
    return imported;
  }

  /// Exports all logged workouts as RFC-4180 CSV.
  Future<String> exportCsv() async {
    final raw = await _store.readCollection(moduleId, 'workouts');
    final logs = raw.map(WorkoutLog.fromJson).toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));

    final buf = StringBuffer();
    buf.writeln(
      'Date,Workout Name,Exercise Name,Set Order,Weight,Reps,RPE,RIR,Warmup,Failure,Notes',
    );
    for (final log in logs) {
      for (final entry in log.entries) {
        for (var i = 0; i < entry.sets.length; i++) {
          final s = entry.sets[i];
          buf.writeln(
            [
              _csvEscape(log.startedAt),
              _csvEscape(log.title),
              _csvEscape(entry.exerciseName),
              '${i + 1}',
              '${s.weight}',
              '${s.totalReps}',
              s.rpe != null ? '${s.rpe}' : '',
              s.rir != null ? '${s.rir}' : '',
              s.isWarmup ? 'true' : 'false',
              s.isFailure ? 'true' : 'false',
              _csvEscape(s.note ?? s.notes ?? ''),
            ].join(','),
          );
        }
      }
    }
    return buf.toString();
  }

  /// Exports workout templates (and optional schedule) as a shareable plan JSON.
  Future<String> exportPlanJson({List<String>? templateIds}) async {
    final rawTemplates = await _store.readCollection(moduleId, 'templates');
    final selected = templateIds == null
        ? rawTemplates
        : rawTemplates
              .where((t) => templateIds.contains(t['id']))
              .toList(growable: false);
    final prefs = await _store.readRecord(
      moduleId,
      'settings',
      'default_preferences',
    );
    final payload = <String, dynamic>{
      'format': 'open_gym_plan_v1',
      'exportedAt': HealthRecordMetadata.nowUtcIso(),
      'templates': selected,
      if (prefs != null && prefs['weeklySchedule'] != null)
        'weeklySchedule': prefs['weeklySchedule'],
      if (prefs != null && prefs['rotationSequence'] != null)
        'rotationSequence': prefs['rotationSequence'],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Merges templates from an exported plan JSON into local storage.
  Future<int> importPlanJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('Invalid plan JSON');
    }
    final rawTemplates = decoded['templates'];
    if (rawTemplates is! List) {
      throw const FormatException('Missing templates in plan JSON');
    }
    int imported = 0;
    for (final item in rawTemplates) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final id = map['id'] as String?;
      if (id == null || id.isEmpty) {
        map['id'] = HealthRecordMetadata.generateId();
      }
      map['updatedAt'] ??= HealthRecordMetadata.nowUtcIso();
      map['isSynced'] = false;
      await _store.upsertRecord(moduleId, 'templates', map);
      imported++;
    }
    return imported;
  }

  /// Idempotently imports workouts from Strong, Hevy, FitNotes, FitNotes 2,
  /// Gravl, or custom CSV exports.
  Future<({int workoutsImported, int setsImported, String detectedFormat})>
  importCsv(String rawCsv, {String? formatHint}) async {
    final rows = _parseCsv(rawCsv);
    if (rows.length < 2) {
      return (
        workoutsImported: 0,
        setsImported: 0,
        detectedFormat: formatHint ?? 'unknown',
      );
    }
    final headers = rows.first.map((h) => h.trim().toLowerCase()).toList();
    final format = formatHint ?? _detectCsvFormat(headers);

    int idxOf(List<String> candidates) {
      for (final c in candidates) {
        final idx = headers.indexOf(c);
        if (idx >= 0) return idx;
      }
      for (final c in candidates) {
        final idx = headers.indexWhere((h) => h.contains(c));
        if (idx >= 0) return idx;
      }
      return -1;
    }

    final dateIdx = idxOf(const <String>['date', 'start_time', 'started_at']);
    final titleIdx = idxOf(const <String>[
      'workout name',
      'title',
      'workout',
      'routine',
    ]);
    final exIdx = idxOf(const <String>[
      'exercise name',
      'exercise_title',
      'exercise',
    ]);
    final weightIdx = idxOf(const <String>[
      'weight_kg',
      'weight_lbs',
      'weight (kgs)',
      'weight (lbs)',
      'weight',
    ]);
    final repsIdx = idxOf(const <String>['reps']);
    final rpeIdx = idxOf(const <String>['rpe']);
    final rirIdx = idxOf(const <String>['rir']);
    final secIdx = idxOf(const <String>[
      'duration_seconds',
      'seconds',
      'time',
      'duration',
    ]);
    final distIdx = idxOf(const <String>[
      'distance_km',
      'distance_meters',
      'distance',
    ]);
    final setTypeIdx = idxOf(const <String>['set_type', 'set order']);
    final notesIdx = idxOf(const <String>['exercise_notes', 'notes', 'note']);

    if (exIdx < 0) {
      throw const FormatException('CSV missing exercise column');
    }

    final grouped = <String, _CsvWorkoutBuilder>{};
    for (var r = 1; r < rows.length; r++) {
      final row = rows[r];
      if (row.every((c) => c.trim().isEmpty)) continue;
      String cell(int i) => (i >= 0 && i < row.length) ? row[i].trim() : '';

      final rawDate = cell(dateIdx);
      final parsedDate = _parseFlexibleDate(rawDate);
      final isoDate = parsedDate.toUtc().toIso8601String();
      final dateBucket =
          '${parsedDate.year}-${parsedDate.month.toString().padLeft(2, '0')}-${parsedDate.day.toString().padLeft(2, '0')}';
      final rawTitle = cell(titleIdx);
      final title = rawTitle.isNotEmpty ? rawTitle : 'Imported Workout';
      final key = '${format}_${dateBucket}_${title.toLowerCase()}';

      final builder = grouped.putIfAbsent(
        key,
        () => _CsvWorkoutBuilder(
          id: 'csv_${_stableHash(key)}',
          title: title,
          startedAt: isoDate,
        ),
      );

      final exName = cell(exIdx);
      if (exName.isEmpty) continue;
      final weight = double.tryParse(cell(weightIdx)) ?? 0;
      final reps = int.tryParse(cell(repsIdx)) ?? 0;
      final rpe = double.tryParse(cell(rpeIdx));
      final rir = int.tryParse(cell(rirIdx));
      final secs = int.tryParse(cell(secIdx));
      final dist = double.tryParse(cell(distIdx));
      final setTypeRaw = cell(setTypeIdx).toLowerCase();
      final isWarmup = setTypeRaw == 'warmup' || setTypeRaw == 'w';
      final isFailure = setTypeRaw == 'failure' || setTypeRaw == 'f';
      final note = cell(notesIdx);

      final set = ExerciseSet(
        id: 'csv_set_${_stableHash('$key|$exName|$r')}',
        weight: weight,
        reps: reps,
        durationSeconds: secs,
        distanceMeters: dist,
        isWarmup: isWarmup,
        isFailure: isFailure,
        isCompleted: true,
        rpe: rpe,
        rir: rir,
        note: note.isNotEmpty ? note : null,
        updatedAt: isoDate,
      );
      builder.addSet(exName, set);
    }

    int workoutsImported = 0;
    int setsImported = 0;
    for (final b in grouped.values) {
      final existing = await _store.readRecord(moduleId, 'workouts', b.id);
      if (existing != null) continue; // Idempotent: skip already-imported.
      final log = b.build();
      await _store.upsertRecord(moduleId, 'workouts', log.toJson());
      workoutsImported++;
      setsImported += log.completedSetsCount;
    }

    return (
      workoutsImported: workoutsImported,
      setsImported: setsImported,
      detectedFormat: format,
    );
  }

  /// Idempotently imports workouts from the Hevy v1 REST API.
  Future<({int workoutsImported, int setsImported})> importFromHevyApi({
    required String apiKey,
    http.Client? httpClient,
    int maxPages = 20,
  }) async {
    final client = httpClient ?? http.Client();
    int workoutsImported = 0;
    int setsImported = 0;
    try {
      for (var page = 1; page <= maxPages; page++) {
        final uri = Uri.parse(
          'https://api.hevyapp.com/v1/workouts?page=$page&pageSize=10',
        );
        final res = await client.get(
          uri,
          headers: <String, String>{
            'api-key': apiKey,
            'Accept': 'application/json',
          },
        );
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw FormatException('Hevy API error (${res.statusCode})');
        }
        final decoded = jsonDecode(res.body);
        if (decoded is! Map) break;
        final workouts = decoded['workouts'];
        if (workouts is! List || workouts.isEmpty) break;

        for (final w in workouts) {
          if (w is! Map) continue;
          final remoteId = (w['id'] ?? '').toString();
          if (remoteId.isEmpty) continue;
          final localId = 'hevy_$remoteId';
          final existing = await _store.readRecord(
            moduleId,
            'workouts',
            localId,
          );
          if (existing != null) continue;

          final startedAt =
              (w['start_time'] as String?) ?? HealthRecordMetadata.nowUtcIso();
          final finishedAt = w['end_time'] as String?;
          final startDt = DateTime.tryParse(startedAt);
          final endDt = finishedAt != null
              ? DateTime.tryParse(finishedAt)
              : null;
          final durationSec = (startDt != null && endDt != null)
              ? endDt.difference(startDt).inSeconds.clamp(0, 86400)
              : 0;

          final entries = <WorkoutEntry>[];
          final rawExercises = w['exercises'] as List<dynamic>? ?? const [];
          for (final ex in rawExercises) {
            if (ex is! Map) continue;
            final exTitle = (ex['title'] as String?) ?? 'Exercise';
            final exId =
                (ex['exercise_template_id'] as String?) ??
                'hevy_ex_${_stableHash(exTitle.toLowerCase())}';
            final sets = <ExerciseSet>[];
            final rawSets = ex['sets'] as List<dynamic>? ?? const [];
            for (var i = 0; i < rawSets.length; i++) {
              final s = rawSets[i];
              if (s is! Map) continue;
              final typeStr = (s['type'] as String?) ?? 'normal';
              sets.add(
                ExerciseSet(
                  id: 'hevy_set_${remoteId}_${entries.length}_$i',
                  weight: (s['weight_kg'] as num?)?.toDouble() ?? 0,
                  reps: (s['reps'] as num?)?.toInt() ?? 0,
                  distanceMeters: (s['distance_meters'] as num?)?.toDouble(),
                  durationSeconds: (s['duration_seconds'] as num?)?.toInt(),
                  isWarmup: typeStr == 'warmup',
                  isFailure: typeStr == 'failure',
                  isCompleted: true,
                  rpe: (s['rpe'] as num?)?.toDouble(),
                  updatedAt: startedAt,
                ),
              );
            }
            if (sets.isNotEmpty) {
              entries.add(
                WorkoutEntry(
                  exerciseId: exId,
                  exerciseName: exTitle,
                  bodyPart: 'full body',
                  equipment: 'other',
                  sets: sets,
                  notes: ex['notes'] as String?,
                ),
              );
            }
          }

          final log = WorkoutLog(
            id: localId,
            title: (w['title'] as String?) ?? 'Hevy Workout',
            startedAt: startedAt,
            finishedAt: finishedAt,
            durationSeconds: durationSec,
            entries: entries,
            notes: w['description'] as String?,
            updatedAt: startedAt,
          );
          await _store.upsertRecord(moduleId, 'workouts', log.toJson());
          workoutsImported++;
          setsImported += log.completedSetsCount;
        }

        final pageCount = (decoded['page_count'] as num?)?.toInt();
        if (pageCount != null && page >= pageCount) break;
      }
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
    return (workoutsImported: workoutsImported, setsImported: setsImported);
  }

  /// Pushes unsynced local records (`isSynced == false`) and pulls remote updates.
  Future<SyncResult> syncWithServer(ServerConnectionConfig config) async {
    final unsyncedPayload = <String, List<Map<String, dynamic>>>{};
    int pushedCount = 0;

    for (final col in syncableCollections) {
      final records = await _store.readCollection(moduleId, col);
      final unsynced = records.where((r) => r['isSynced'] != true).toList();
      if (unsynced.isNotEmpty) {
        unsyncedPayload[col] = unsynced;
        pushedCount += unsynced.length;
      }
    }

    if (pushedCount > 0) {
      await _client.pushSync(config, <String, dynamic>{
        'collections': unsyncedPayload,
      });
      for (final entry in unsyncedPayload.entries) {
        for (final record in entry.value) {
          final id = record['id'] as String?;
          if (id == null || id.isEmpty) continue;
          final current = await _store.readRecord(moduleId, entry.key, id);
          if (current != null && current['updatedAt'] != record['updatedAt']) {
            continue;
          }
          final updated = Map<String, dynamic>.from(current ?? record)
            ..['isSynced'] = true;
          await _store.upsertRecord(moduleId, entry.key, updated);
        }
      }
    }

    final remote = await _client.pullSync(config, since: config.lastSyncedAt);
    int pulledCount = 0;
    final remoteCollections = remote['collections'];
    if (remoteCollections is Map) {
      for (final col in syncableCollections) {
        final list = remoteCollections[col];
        if (list is! List) continue;
        for (final item in list) {
          if (item is Map) {
            final merged = await _mergeRecord(
              col,
              Map<String, dynamic>.from(item),
              markSynced: true,
            );
            if (merged) pulledCount++;
          }
        }
      }
    }

    final serverSyncedAt = remote['syncedAt'] as String?;
    return SyncResult(
      pushedCount: pushedCount,
      pulledCount: pulledCount,
      syncedAt: (serverSyncedAt != null && serverSyncedAt.isNotEmpty)
          ? serverSyncedAt
          : HealthRecordMetadata.nowUtcIso(),
    );
  }

  Future<bool> _mergeRecord(
    String collection,
    Map<String, dynamic> incoming, {
    required bool markSynced,
  }) async {
    final id = incoming['id'] as String?;
    if (id == null || id.isEmpty) return false;
    final existing = await _store.readRecord(moduleId, collection, id);
    if (existing != null) {
      final localTs = DateTime.tryParse(existing['updatedAt'] as String? ?? '');
      final remoteTs = DateTime.tryParse(
        incoming['updatedAt'] as String? ?? '',
      );
      if (localTs != null && (remoteTs == null || !remoteTs.isAfter(localTs))) {
        return false;
      }
    }
    final toSave = Map<String, dynamic>.from(incoming)
      ..['isSynced'] = markSynced;
    await _store.upsertRecord(moduleId, collection, toSave);
    return true;
  }

  static String _csvEscape(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  static String _detectCsvFormat(List<String> headers) {
    if (headers.contains('start_time') && headers.contains('exercise_title')) {
      return 'hevy';
    }
    if (headers.contains('set order') && headers.contains('workout name')) {
      return 'strong';
    }
    if (headers.contains('category') && headers.contains('exercise')) {
      if (headers.contains('time') && headers.contains('rpe')) {
        return 'fitnotes2';
      }
      return 'fitnotes';
    }
    if (headers.contains('unit') && headers.contains('workout')) {
      return 'gravl';
    }
    return 'custom';
  }

  static DateTime _parseFlexibleDate(String raw) {
    if (raw.isEmpty) return DateTime.now().toUtc();
    final direct = DateTime.tryParse(raw);
    if (direct != null) return direct.toUtc();
    final normalized = raw.replaceAll('/', '-').replaceFirst(' ', 'T');
    return DateTime.tryParse(normalized)?.toUtc() ?? DateTime.now().toUtc();
  }

  static String _stableHash(String input) {
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash.toRadixString(16);
  }

  static List<List<String>> _parseCsv(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          row.add(field.toString());
          field.clear();
        } else if (ch == '\r') {
          if (i + 1 < input.length && input[i + 1] == '\n') i++;
          row.add(field.toString());
          field.clear();
          rows.add(row);
          row = <String>[];
        } else if (ch == '\n') {
          row.add(field.toString());
          field.clear();
          rows.add(row);
          row = <String>[];
        } else {
          field.write(ch);
        }
      }
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      rows.add(row);
    }
    return rows;
  }
}

class _CsvWorkoutBuilder {
  _CsvWorkoutBuilder({
    required this.id,
    required this.title,
    required this.startedAt,
  });

  final String id;
  final String title;
  final String startedAt;
  final Map<String, List<ExerciseSet>> _entries = <String, List<ExerciseSet>>{};

  void addSet(String exerciseName, ExerciseSet set) {
    _entries.putIfAbsent(exerciseName, () => <ExerciseSet>[]).add(set);
  }

  WorkoutLog build() {
    final entries = _entries.entries
        .map(
          (e) => WorkoutEntry(
            exerciseId:
                'csv_ex_${OpenGymSyncService._stableHash(e.key.toLowerCase())}',
            exerciseName: e.key,
            bodyPart: 'full body',
            equipment: 'other',
            sets: e.value,
          ),
        )
        .toList();
    return WorkoutLog(
      id: id,
      title: title,
      startedAt: startedAt,
      finishedAt: startedAt,
      entries: entries,
      updatedAt: startedAt,
    );
  }
}
