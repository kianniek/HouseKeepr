import 'dart:convert';
import 'dart:typed_data';

import 'package:health_keepr/health_keepr.dart';
import 'package:http/http.dart' as http;

/// Resolves and locally caches exercise stills (`.webp`) and animation URLs (`.mp4`).
///
/// Uses the connected self-hosted server if configured, otherwise falls back to
/// the public `DuarteSantos8/openGym` media repository. Cached stills are
/// stored in `health_keepr.db` so they remain available offline on Android & Web.
class ExerciseMediaService {
  ExerciseMediaService({
    required HealthDataStore store,
    http.Client? httpClient,
  }) : _store = store,
       _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  static const String moduleId = 'open_gym';
  static const String _cacheCollection = 'media_cache';
  static const String _publicMediaBase =
      'https://raw.githubusercontent.com/DuarteSantos8/openGym/main/catalogue/media';
  static const int _maxMemoryCacheEntries = 100;

  final HealthDataStore _store;
  final http.Client _client;
  final bool _ownsClient;
  final Map<String, Uint8List> _memoryStillCache = <String, Uint8List>{};

  void _putMemoryCache(String id, Uint8List bytes) {
    _memoryStillCache.remove(id);
    _memoryStillCache[id] = bytes;
    while (_memoryStillCache.length > _maxMemoryCacheEntries) {
      _memoryStillCache.remove(_memoryStillCache.keys.first);
    }
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  static final RegExp _safeIdRegex = RegExp(r'^[A-Za-z0-9_-]+$');

  static String _sanitizeExerciseId(String exerciseId) {
    final trimmed = exerciseId.trim();
    if (!_safeIdRegex.hasMatch(trimmed)) {
      throw ArgumentError.value(
        exerciseId,
        'exerciseId',
        'Invalid exerciseId format',
      );
    }
    return Uri.encodeComponent(trimmed);
  }

  /// Returns the `.webp` still URL for [exerciseId].
  static String stillUrlFor(String exerciseId, {String? serverUrl}) {
    final safeId = _sanitizeExerciseId(exerciseId);
    if (serverUrl != null && serverUrl.trim().isNotEmpty) {
      final base = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
      return '$base/exercise-media/still/$safeId.webp';
    }
    return '$_publicMediaBase/still/$safeId.webp';
  }

  /// Returns the looping `.mp4` animation clip URL for [exerciseId].
  static String clipUrlFor(String exerciseId, {String? serverUrl}) {
    final safeId = _sanitizeExerciseId(exerciseId);
    if (serverUrl != null && serverUrl.trim().isNotEmpty) {
      final base = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
      return '$base/exercise-media/clip/$safeId.mp4';
    }
    return '$_publicMediaBase/clip/$safeId.mp4';
  }

  /// Loads the `.webp` still bytes from local cache, or fetches & caches them.
  ///
  /// Returns `null` if offline and not yet cached, or if the exercise has no
  /// matching media (e.g. custom user exercises).
  Future<Uint8List?> loadStillBytes(
    String exerciseId, {
    String? serverUrl,
  }) async {
    final mem = _memoryStillCache[exerciseId];
    if (mem != null) {
      _putMemoryCache(exerciseId, mem);
      return mem;
    }

    final cacheKey = 'still_$exerciseId';
    try {
      final cached = await _store.readRecord(
        moduleId,
        _cacheCollection,
        cacheKey,
      );
      final b64 = cached?['data'] as String?;
      if (b64 != null && b64.isNotEmpty) {
        final bytes = base64Decode(b64);
        _putMemoryCache(exerciseId, bytes);
        return bytes;
      }
    } catch (_) {
      // Ignore cache read failures and attempt network fetch.
    }

    try {
      final uri = Uri.parse(stillUrlFor(exerciseId, serverUrl: serverUrl));
      final res = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          res.bodyBytes.isNotEmpty) {
        final bytes = res.bodyBytes;
        _putMemoryCache(exerciseId, bytes);
        await _store.upsertRecord(moduleId, _cacheCollection, <String, dynamic>{
          'id': cacheKey,
          'data': base64Encode(bytes),
        });
        return bytes;
      }
    } catch (_) {
      // Offline or unreachable.
    }
    return null;
  }
}
