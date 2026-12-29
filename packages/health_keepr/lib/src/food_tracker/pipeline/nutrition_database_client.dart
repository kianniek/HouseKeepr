import 'dart:convert';

import '../../contracts/health_data_store.dart';
import '../../contracts/health_record_metadata.dart';
import '../ml/nutrition_catalog.dart';
import '../ml/nutrition_mapper.dart';
import '../models/nutrition_food.dart';
import 'food_http_client.dart';

/// Contract for grounding food labels and barcodes in verified nutrition databases.
abstract class NutritionDatabaseClient {
  /// Looks up a packaged product by EAN/UPC [barcode].
  Future<NutritionFood?> lookupByBarcode(
    String barcode, {
    bool allowNetwork = true,
  });

  /// Resolves a food query or detected label to a grounded [NutritionFood].
  Future<NutritionFood> lookupByQuery(String query, {bool allowNetwork = true});
}

/// Production-grade [NutritionDatabaseClient] combining:
/// 1. Local Hive cache (via [HealthDataStore]) with TTL and negative caching
/// 2. Open Food Facts (`/api/v2/product/{barcode}.json`)
/// 3. USDA FoodData Central (via optional Cloud Functions proxy URL or `--dart-define`)
/// 4. Offline fallback to bundled [NutritionCatalog] / [NutritionMapper]
class HybridNutritionDatabaseClient implements NutritionDatabaseClient {
  HybridNutritionDatabaseClient({
    required this.catalog,
    this.cacheStore,
    FoodHttpClient? httpClient,
    this.usdaFdcProxyBaseUrl,
    this.usdaApiKey = const String.fromEnvironment('USDA_FDC_API_KEY'),
    this.cacheTtl = const Duration(days: 30),
    this.negativeCacheTtl = const Duration(hours: 24),
    this.requestTimeout = const Duration(milliseconds: 2200),
    DateTime Function()? clock,
  }) : _httpClient = httpClient ?? createDefaultFoodHttpClient(),
       _mapper = NutritionMapper(catalog),
       _clock = clock ?? DateTime.now;

  static const String moduleId = 'food_tracker';
  static const String cacheCollection = 'nutrition_db_cache';

  final NutritionCatalog catalog;
  final HealthDataStore? cacheStore;
  final FoodHttpClient _httpClient;
  final NutritionMapper _mapper;
  final String? usdaFdcProxyBaseUrl;
  final String usdaApiKey;
  final Duration cacheTtl;
  final Duration negativeCacheTtl;
  final Duration requestTimeout;
  final DateTime Function() _clock;

  @override
  Future<NutritionFood?> lookupByBarcode(
    String barcode, {
    bool allowNetwork = true,
  }) async {
    final normalized = barcode.replaceAll(RegExp(r'\D'), '');
    if (normalized.isEmpty) return null;

    final cacheKey = 'barcode:$normalized';
    final cached = await _readCache(cacheKey);
    if (cached != null) {
      return cached.isNegative ? null : cached.food;
    }

    if (!allowNetwork) return null;

    try {
      final uri = Uri.https(
        'world.openfoodfacts.org',
        '/api/v2/product/$normalized.json',
        const <String, String>{
          'fields': 'code,product_name,brands,nutriments,serving_quantity',
        },
      );
      final response = await _httpClient.get(
        uri,
        headers: const <String, String>{
          'User-Agent': 'HouseKeepr/1.0 (https://housekeepr.app)',
          'Accept': 'application/json',
        },
        timeout: requestTimeout,
      );

      if (response.statusCode == 404) {
        await _writeNegativeCache(cacheKey);
        return null;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final food = parseOpenFoodFactsProduct(
        response.body,
        fallbackBarcode: normalized,
      );
      if (food == null) {
        await _writeNegativeCache(cacheKey);
        return null;
      }
      await _writeCache(cacheKey, food);
      return food;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<NutritionFood> lookupByQuery(
    String query, {
    bool allowNetwork = true,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return _mapper.mapLabel('');
    }

    // Fast path: exact/alias match in bundled offline catalog needs no network.
    final localMatch = _mapper.mapLabelDetailed(trimmed);
    if (localMatch.kind == NutritionMatchKind.exact ||
        localMatch.kind == NutritionMatchKind.alias) {
      return localMatch.food.copyWith(
        canonicalDbId: localMatch.food.effectiveCanonicalDbId,
      );
    }

    final cacheKey = 'query:${normalizeNutritionTerm(trimmed)}';
    final cached = await _readCache(cacheKey);
    if (cached != null) {
      if (!cached.isNegative && cached.food != null) {
        return cached.food!;
      }
      return localMatch.food.copyWith(
        canonicalDbId: localMatch.food.effectiveCanonicalDbId,
      );
    }

    if (allowNetwork &&
        ((usdaFdcProxyBaseUrl != null &&
                usdaFdcProxyBaseUrl!.trim().isNotEmpty) ||
            usdaApiKey.trim().isNotEmpty)) {
      final remote = await _searchUsdaFdc(trimmed);
      if (remote != null) {
        await _writeCache(cacheKey, remote);
        return remote;
      }
      await _writeNegativeCache(cacheKey);
    }

    return localMatch.food.copyWith(
      canonicalDbId: localMatch.food.effectiveCanonicalDbId,
    );
  }

  Future<NutritionFood?> _searchUsdaFdc(String query) async {
    try {
      final Uri uri;
      final proxy = usdaFdcProxyBaseUrl?.trim();
      if (proxy != null && proxy.isNotEmpty) {
        final base = Uri.parse(proxy);
        uri = base.replace(
          queryParameters: <String, String>{
            ...base.queryParameters,
            'query': query,
          },
        );
      } else {
        uri = Uri.https(
          'api.nal.usda.gov',
          '/fdc/v1/foods/search',
          <String, String>{
            'query': query,
            'pageSize': '3',
            'api_key': usdaApiKey.trim(),
          },
        );
      }
      final response = await _httpClient.get(
        uri,
        headers: const <String, String>{'Accept': 'application/json'},
        timeout: requestTimeout,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      return parseUsdaFdcSearchResult(response.body);
    } catch (_) {
      return null;
    }
  }

  /// Parses an Open Food Facts v2 product JSON payload into a [NutritionFood].
  static NutritionFood? parseOpenFoodFactsProduct(
    String rawJson, {
    String? fallbackBarcode,
  }) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) return null;
    final status = decoded['status'];
    if (status == 0) return null;
    final rawProduct = decoded['product'];
    if (rawProduct is! Map) return null;

    final product = Map<String, dynamic>.from(rawProduct);
    final code = (product['code'] ?? fallbackBarcode ?? '').toString().trim();
    final name = (product['product_name'] ?? '').toString().trim();
    final brands = (product['brands'] ?? '').toString().trim();
    if (name.isEmpty) return null;

    final rawNutriments = product['nutriments'];
    final nutriments = rawNutriments is Map
        ? Map<String, dynamic>.from(rawNutriments)
        : const <String, dynamic>{};

    final kcal =
        _readNum(nutriments['energy-kcal_100g']) ??
        ((_readNum(nutriments['energy_100g']) ?? 0.0) / 4.184);
    final protein = _readNum(nutriments['proteins_100g']) ?? 0.0;
    final carbs = _readNum(nutriments['carbohydrates_100g']) ?? 0.0;
    final fat = _readNum(nutriments['fat_100g']) ?? 0.0;
    final fiber = _readNum(nutriments['fiber_100g']) ?? 0.0;
    final sugar = _readNum(nutriments['sugars_100g']) ?? 0.0;
    final sodiumG = _readNum(nutriments['sodium_100g']);
    final saltG = _readNum(nutriments['salt_100g']);
    final sodiumMg = sodiumG != null
        ? sodiumG * 1000.0
        : (saltG != null ? saltG * 400.0 : 0.0);
    final servingGrams = _readNum(product['serving_quantity']) ?? 100.0;

    final displayName = brands.isNotEmpty && !name.contains(brands)
        ? '$brands $name'
        : name;

    return NutritionFood(
      id: code.isNotEmpty ? 'off_$code' : 'off_unknown',
      canonicalDbId: code.isNotEmpty ? 'off:$code' : 'off:unknown',
      name: displayName,
      category: 'packaged',
      kcalPer100g: kcal,
      proteinPer100g: protein,
      carbsPer100g: carbs,
      fatPer100g: fat,
      fiberPer100g: fiber,
      sugarPer100g: sugar,
      sodiumMgPer100g: sodiumMg,
      defaultServingGrams: servingGrams > 0 ? servingGrams : 100.0,
      servingLabel: servingGrams > 0
          ? '1 serving (${servingGrams.round()}g)'
          : '100g',
    );
  }

  /// Parses a USDA FoodData Central search JSON payload into a [NutritionFood].
  static NutritionFood? parseUsdaFdcSearchResult(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) return null;
    final foods = decoded['foods'];
    if (foods is! List || foods.isEmpty || foods.first is! Map) return null;

    final item = Map<String, dynamic>.from(foods.first as Map);
    final fdcId = (item['fdcId'] ?? '').toString().trim();
    final description = (item['description'] ?? '').toString().trim();
    if (fdcId.isEmpty || description.isEmpty) return null;

    double kcal = 0;
    double protein = 0;
    double carbs = 0;
    double fat = 0;
    double fiber = 0;
    double sugar = 0;
    double sodiumMg = 0;

    final nutrients = item['foodNutrients'];
    if (nutrients is List) {
      for (final raw in nutrients) {
        if (raw is! Map) continue;
        final name = (raw['nutrientName'] ?? '').toString().toLowerCase();
        final number = (raw['nutrientNumber'] ?? '').toString();
        final val = _readNum(raw['value']) ?? 0.0;
        if (number == '208' || (name == 'energy' && val > kcal)) {
          final unit = (raw['unitName'] ?? 'kcal').toString().toLowerCase();
          kcal = unit == 'kj' ? val / 4.184 : val;
        } else if (number == '203' || name.contains('protein')) {
          protein = val;
        } else if (number == '205' || name.contains('carbohydrate')) {
          carbs = val;
        } else if (number == '204' || name.contains('total lipid')) {
          fat = val;
        } else if (number == '291' || name.contains('fiber')) {
          fiber = val;
        } else if (number == '269' || name.contains('sugars')) {
          sugar = val;
        } else if (number == '307' || name.contains('sodium')) {
          sodiumMg = val;
        }
      }
    }

    final servingSize = _readNum(item['servingSize']) ?? 100.0;
    return NutritionFood(
      id: 'usda_$fdcId',
      canonicalDbId: 'usda_fdc:$fdcId',
      name: description,
      category: (item['foodCategory'] ?? 'mixed').toString().toLowerCase(),
      kcalPer100g: kcal,
      proteinPer100g: protein,
      carbsPer100g: carbs,
      fatPer100g: fat,
      fiberPer100g: fiber,
      sugarPer100g: sugar,
      sodiumMgPer100g: sodiumMg,
      defaultServingGrams: servingSize > 0 ? servingSize : 100.0,
      servingLabel: servingSize > 0
          ? '1 serving (${servingSize.round()}g)'
          : '100g',
    );
  }

  static double? _readNum(Object? raw) {
    if (raw is num) {
      final v = raw.toDouble();
      return (v.isFinite && v >= 0) ? v : null;
    }
    if (raw is String) {
      final v = double.tryParse(raw.trim().replaceAll(',', '.'));
      return (v != null && v.isFinite && v >= 0) ? v : null;
    }
    return null;
  }

  Future<({bool isNegative, NutritionFood? food})?> _readCache(
    String key,
  ) async {
    final store = cacheStore;
    if (store == null) return null;
    final record = await store.readRecord(moduleId, cacheCollection, key);
    if (record == null) return null;

    final rawExpiresAt = record['expiresAt']?.toString();
    final expiresAt = rawExpiresAt != null
        ? DateTime.tryParse(rawExpiresAt)?.toUtc()
        : null;
    if (expiresAt != null && !_clock().toUtc().isBefore(expiresAt)) {
      await store.deleteRecord(moduleId, cacheCollection, key);
      return null;
    }
    if (record['negative'] == true) {
      return (isNegative: true, food: null);
    }
    final rawFood = record['food'];
    if (rawFood is Map) {
      return (
        isNegative: false,
        food: NutritionFood.fromJson(Map<String, dynamic>.from(rawFood)),
      );
    }
    return null;
  }

  Future<void> _writeCache(String key, NutritionFood food) async {
    final store = cacheStore;
    if (store == null) return;
    final now = _clock().toUtc();
    await store.upsertRecord(moduleId, cacheCollection, <String, dynamic>{
      'id': key,
      'negative': false,
      'food': food.toJson(),
      'expiresAt': now.add(cacheTtl).toIso8601String(),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }

  Future<void> _writeNegativeCache(String key) async {
    final store = cacheStore;
    if (store == null) return;
    final now = _clock().toUtc();
    await store.upsertRecord(moduleId, cacheCollection, <String, dynamic>{
      'id': key,
      'negative': true,
      'expiresAt': now.add(negativeCacheTtl).toIso8601String(),
      'updatedAt': HealthRecordMetadata.nowUtcIso(),
      'isSynced': false,
    });
  }
}
