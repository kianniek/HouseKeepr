import 'dart:async';
import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:http/http.dart' as http;

import '../core/grocery_parser.dart';
import 'recipe_host_guard_stub.dart'
    if (dart.library.io) 'recipe_host_guard_io.dart'
    as host_guard;

class ImportedRecipe extends Equatable {
  final String title;
  final String url;
  final String sourceName;
  final int? servings;
  final String? imageUrl;
  final List<ParsedGroceryItem> ingredients;

  const ImportedRecipe({
    required this.title,
    required this.url,
    required this.sourceName,
    this.servings,
    this.imageUrl,
    required this.ingredients,
  });

  @override
  List<Object?> get props => [
    title,
    url,
    sourceName,
    servings,
    imageUrl,
    ingredients,
  ];
}

class RecipeFetchException implements Exception {
  final String message;
  final int? statusCode;

  const RecipeFetchException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class RecipeParseException implements Exception {
  final String message;

  const RecipeParseException(this.message);

  @override
  String toString() => message;
}

/// Fetches a recipe webpage and extracts structured recipe metadata &
/// ingredients using Schema.org JSON-LD, Microdata, or HTML list fallbacks.
class RecipeImportService {
  static const int _maxResponseBytes = 2 * 1024 * 1024;
  static const int _maxRedirects = 5;

  final http.Client _client;
  final bool _ownsClient;
  final bool _enforceDnsValidation;
  final Future<void> Function(String host)? _hostValidator;
  final Duration timeout;

  RecipeImportService({
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    bool? enforceDnsValidation,
    Future<void> Function(String host)? hostValidator,
  }) : _client =
           client ?? host_guard.createGuardedHttpClient(isDisallowedIpBytes),
       _ownsClient = client == null,
       _enforceDnsValidation = enforceDnsValidation ?? false,
       _hostValidator = hostValidator;

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// Returns true if [input] looks like a public HTTP(S) URL.
  static bool isRecipeUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    if ((uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        !uri.host.contains('.')) {
      return false;
    }
    if (isBlockedHost(uri.host)) return false;
    return true;
  }

  static bool isBlockedHost(String host) {
    var normalized = host.trim().toLowerCase();
    // Strip trailing dots (e.g. "localhost.", "127.0.0.1.")
    while (normalized.endsWith('.')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.isEmpty ||
        normalized == 'localhost' ||
        normalized.endsWith('.localhost') ||
        normalized.endsWith('.local')) {
      return true;
    }
    final stripped = normalized.startsWith('[') && normalized.endsWith(']')
        ? normalized.substring(1, normalized.length - 1)
        : normalized;
    try {
      final ipv4 = Uri.parseIPv4Address(stripped);
      return isDisallowedIpBytes(ipv4);
    } on FormatException {
      // Not canonical dotted-quad IPv4; try non-standard IPv4 encodings.
    }
    final nonCanonicalIpv4 = _parseNonCanonicalIpv4(stripped);
    if (nonCanonicalIpv4 != null) {
      return isDisallowedIpBytes(nonCanonicalIpv4);
    }
    try {
      final ipv6 = Uri.parseIPv6Address(stripped);
      return isDisallowedIpBytes(ipv6);
    } on FormatException {
      return false;
    }
  }

  /// Parses decimal, octal, hexadecimal, and shortened (1-3 part) IPv4
  /// notations (e.g. `2130706433`, `0x7f000001`, `0177.0.0.1`, `127.1`)
  /// into 4 IPv4 bytes, or returns `null` if [input] is not such an encoding.
  static List<int>? _parseNonCanonicalIpv4(String input) {
    if (input.isEmpty) return null;
    final parts = input.split('.');
    if (parts.isEmpty || parts.length > 4) return null;

    final values = <int>[];
    for (final part in parts) {
      if (part.isEmpty) return null;
      final int? parsed;
      if (part.startsWith('0x')) {
        if (part.length <= 2) return null;
        final hex = part.substring(2);
        if (!RegExp(r'^[0-9a-f]+$').hasMatch(hex)) return null;
        parsed = int.tryParse(hex, radix: 16);
      } else if (part.length > 1 && part.startsWith('0')) {
        if (!RegExp(r'^[0-7]+$').hasMatch(part)) return null;
        parsed = int.tryParse(part, radix: 8);
      } else {
        if (!RegExp(r'^[0-9]+$').hasMatch(part)) return null;
        parsed = int.tryParse(part, radix: 10);
      }
      if (parsed == null || parsed < 0) return null;
      values.add(parsed);
    }

    // All leading parts must fit in a single byte.
    for (var i = 0; i < values.length - 1; i++) {
      if (values[i] > 255) return null;
    }

    final last = values.last;
    switch (values.length) {
      case 1:
        if (last > 0xFFFFFFFF) return null;
        return [
          (last >> 24) & 0xFF,
          (last >> 16) & 0xFF,
          (last >> 8) & 0xFF,
          last & 0xFF,
        ];
      case 2:
        if (last > 0xFFFFFF) return null;
        return [
          values[0],
          (last >> 16) & 0xFF,
          (last >> 8) & 0xFF,
          last & 0xFF,
        ];
      case 3:
        if (last > 0xFFFF) return null;
        return [values[0], values[1], (last >> 8) & 0xFF, last & 0xFF];
      case 4:
        if (last > 255) return null;
        return values;
      default:
        return null;
    }
  }

  @visibleForTesting
  static bool isDisallowedIpBytes(List<int> b) {
    if (b.length == 4) {
      if (b[0] == 0) return true; // 0.0.0.0/8
      if (b[0] == 10) return true; // 10.0.0.0/8
      if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return true; // CGNAT
      if (b[0] == 127) return true; // 127.0.0.0/8 loopback
      if (b[0] == 169 && b[1] == 254) return true; // 169.254.0.0/16 link-local
      if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true; // 172.16/12
      if (b[0] == 192 && b[1] == 168) return true; // 192.168.0.0/16
      if (b[0] >= 224) return true; // multicast / reserved
    } else if (b.length == 16) {
      final isAllZero = b.take(15).every((v) => v == 0);
      if (isAllZero && (b[15] == 0 || b[15] == 1)) return true; // :: / ::1
      if ((b[0] & 0xfe) == 0xfc) return true; // fc00::/7 ULA
      if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true; // fe80::/10
      if (b[0] == 0xff) return true; // ff00::/8 multicast
      // IPv4-mapped IPv6 (::ffff:0:0/96)
      final isIpv4Mapped =
          b.take(10).every((v) => v == 0) && b[10] == 0xff && b[11] == 0xff;
      if (isIpv4Mapped) return true;
      // Deprecated IPv4-compatible IPv6 (::/96)
      if (b.take(12).every((v) => v == 0)) return true;
      // NAT64 well-known prefix (64:ff9b::/96) & local-use (64:ff9b:1::/48)
      if (b[0] == 0x00 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b) {
        if (b[4] == 0x00 && b[5] == 0x01) return true;
        if (b.sublist(4, 12).every((v) => v == 0)) return true;
      }
      // 6to4 (2002::/16)
      if (b[0] == 0x20 && b[1] == 0x02) return true;
      // Teredo (2001::/32)
      if (b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x00 && b[3] == 0x00) {
        return true;
      }
    }
    return false;
  }

  Future<void> _validatePublicUri(Uri uri) async {
    if (!isRecipeUrl(uri.toString())) {
      throw const RecipeFetchException('Invalid or disallowed recipe URL.');
    }
    if (kIsWeb) return;
    if (_hostValidator != null) {
      try {
        await _hostValidator(uri.host);
      } on FormatException catch (e) {
        throw RecipeFetchException(e.message);
      } on RecipeFetchException {
        rethrow;
      } catch (e) {
        throw RecipeFetchException('Failed to resolve recipe host: $e');
      }
      return;
    }
    // When owning the default client, IO connectionFactory resolves DNS once,
    // validates every IP, and pins the socket directly to that IP (no TOCTOU).
    if (_ownsClient || !_enforceDnsValidation) return;
    try {
      await host_guard.lookupAndValidateHost(uri.host, isDisallowedIpBytes);
    } on FormatException catch (e) {
      throw RecipeFetchException(e.message);
    } catch (e) {
      throw RecipeFetchException('Failed to resolve recipe host: $e');
    }
  }

  Duration _remainingTimeout(DateTime deadline) {
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      throw const RecipeFetchException('Recipe request timed out.');
    }
    return remaining;
  }

  /// Derives a friendly display name for the recipe's source domain.
  static String deriveSourceName(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return 'Recipe';
    var host = uri.host.toLowerCase();
    if (host.startsWith('www.')) {
      host = host.substring(4);
    }
    if (host == 'ah.nl' || host.endsWith('.ah.nl')) {
      return 'Albert Heijn';
    }
    if (host == 'jumbo.com' || host.endsWith('.jumbo.com')) {
      return 'Jumbo';
    }
    if (host == 'plus.nl' || host.endsWith('.plus.nl')) {
      return 'PLUS';
    }
    if (host == 'lidl.nl' || host.endsWith('.lidl.nl')) {
      return 'Lidl';
    }
    if (host == 'aldi.nl' || host.endsWith('.aldi.nl')) {
      return 'Aldi';
    }
    return host;
  }

  /// Fetches [url] and parses its recipe data.
  Future<ImportedRecipe> fetchAndParse(String url) async {
    final trimmedUrl = url.trim();
    var currentUri = Uri.tryParse(trimmedUrl);
    if (currentUri == null || !isRecipeUrl(trimmedUrl)) {
      throw const RecipeFetchException('Invalid recipe URL.');
    }

    const requestHeaders = {
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
      'Accept-Language': 'nl-NL,nl;q=0.9,en-US;q=0.8,en;q=0.7',
      'Upgrade-Insecure-Requests': '1',
      'Sec-Fetch-Dest': 'document',
      'Sec-Fetch-Mode': 'navigate',
      'Sec-Fetch-Site': 'none',
      'Sec-Fetch-User': '?1',
    };

    final deadline = DateTime.now().add(timeout);
    http.StreamedResponse? streamed;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      await _validatePublicUri(currentUri!);
      final req = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers.addAll(requestHeaders);
      try {
        streamed = await _client.send(req).timeout(_remainingTimeout(deadline));
      } on RecipeFetchException {
        rethrow;
      } on TimeoutException {
        throw const RecipeFetchException('Recipe request timed out.');
      } catch (e) {
        throw RecipeFetchException('Failed to fetch recipe page: $e');
      }

      if (streamed.statusCode >= 300 && streamed.statusCode < 400) {
        await streamed.stream.drain<void>();
        final location = streamed.headers['location'];
        if (location == null || location.isEmpty || hop == _maxRedirects) {
          throw const RecipeFetchException('Too many or invalid redirects.');
        }
        final Uri nextUri;
        try {
          nextUri = currentUri.resolve(location);
        } on FormatException {
          throw const RecipeFetchException('Invalid redirect URL.');
        }
        if (currentUri.scheme.toLowerCase() == 'https' &&
            nextUri.scheme.toLowerCase() == 'http') {
          throw const RecipeFetchException(
            'Blocked insecure redirect downgrade from HTTPS to HTTP.',
          );
        }
        currentUri = nextUri;
        continue;
      }
      break;
    }

    if (streamed == null) {
      throw const RecipeFetchException('Failed to fetch recipe page.');
    }

    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      await streamed.stream.drain<void>();
      throw RecipeFetchException(
        'Recipe page returned HTTP ${streamed.statusCode}.',
        statusCode: streamed.statusCode,
      );
    }

    final contentType = (streamed.headers['content-type'] ?? '').toLowerCase();
    if (contentType.isNotEmpty &&
        !contentType.contains('text/html') &&
        !contentType.contains('application/xhtml+xml') &&
        !contentType.contains('text/plain')) {
      await streamed.stream.drain<void>();
      throw const RecipeFetchException('Recipe URL did not return HTML.');
    }

    final contentLength = streamed.contentLength;
    if (contentLength != null && contentLength > _maxResponseBytes) {
      await streamed.stream.drain<void>();
      throw const RecipeFetchException(
        'Recipe page exceeded maximum allowed size.',
      );
    }

    final bytes = <int>[];
    final iterator = StreamIterator<List<int>>(streamed.stream);
    try {
      while (true) {
        final hasNext = await iterator.moveNext().timeout(
          _remainingTimeout(deadline),
        );
        if (!hasNext) break;
        final chunk = iterator.current;
        if (bytes.length + chunk.length > _maxResponseBytes) {
          throw const RecipeFetchException(
            'Recipe page exceeded maximum allowed size.',
          );
        }
        bytes.addAll(chunk);
      }
    } on TimeoutException {
      throw const RecipeFetchException('Recipe request timed out.');
    } finally {
      await iterator.cancel();
    }

    final html = utf8.decode(bytes, allowMalformed: true);
    return parseHtml(html, url: currentUri!.toString());
  }

  /// Builds an [ImportedRecipe] from manually pasted ingredient lines when
  /// a website blocks automated fetching (e.g. HTTP 403).
  ImportedRecipe fromManualIngredients({
    required String url,
    required String title,
    int? servings,
    required String rawIngredientsText,
  }) {
    final trimmedUrl = url.trim();
    final sourceName = deriveSourceName(trimmedUrl);
    final lines = rawIngredientsText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final ingredients = _parseIngredientLines(lines);
    if (ingredients.isEmpty) {
      throw const RecipeParseException(
        'No recipe ingredients could be found in the pasted text.',
      );
    }
    return ImportedRecipe(
      title: title.trim().isEmpty ? sourceName : title.trim(),
      url: trimmedUrl,
      sourceName: sourceName,
      servings: servings,
      ingredients: ingredients,
    );
  }

  /// Parses raw [html] from [url] into an [ImportedRecipe].
  ImportedRecipe parseHtml(String html, {required String url}) {
    final sourceName = deriveSourceName(url);

    // 1. Try Schema.org JSON-LD first (used by AH, Jumbo, WordPress recipe plugins, etc.)
    final jsonLdRecipe = _extractFromJsonLd(html);
    if (jsonLdRecipe != null && jsonLdRecipe.rawIngredients.isNotEmpty) {
      final parsedIngredients = _parseIngredientLines(
        jsonLdRecipe.rawIngredients,
      );
      if (parsedIngredients.isNotEmpty) {
        return ImportedRecipe(
          title:
              _cleanText(jsonLdRecipe.title) ??
              _extractPageTitle(html) ??
              sourceName,
          url: url,
          sourceName: sourceName,
          servings: jsonLdRecipe.servings,
          imageUrl: jsonLdRecipe.imageUrl,
          ingredients: parsedIngredients,
        );
      }
    }

    // 2. Fallback: Microdata (itemprop="recipeIngredient")
    final microdataIngredients = _extractMicrodataIngredients(html);
    if (microdataIngredients.isNotEmpty) {
      final parsedIngredients = _parseIngredientLines(microdataIngredients);
      if (parsedIngredients.isNotEmpty) {
        return ImportedRecipe(
          title:
              _extractMicrodataName(html) ??
              _extractPageTitle(html) ??
              sourceName,
          url: url,
          sourceName: sourceName,
          servings: _extractMicrodataServings(html),
          ingredients: parsedIngredients,
        );
      }
    }

    // 3. Fallback: Heuristic HTML ingredient list
    final heuristicIngredients = _extractHeuristicIngredients(html);
    if (heuristicIngredients.isNotEmpty) {
      final parsedIngredients = _parseIngredientLines(heuristicIngredients);
      if (parsedIngredients.isNotEmpty) {
        return ImportedRecipe(
          title: _extractPageTitle(html) ?? sourceName,
          url: url,
          sourceName: sourceName,
          ingredients: parsedIngredients,
        );
      }
    }

    throw const RecipeParseException(
      'No recipe ingredients could be found on this page.',
    );
  }

  List<ParsedGroceryItem> _parseIngredientLines(List<String> lines) {
    final result = <ParsedGroceryItem>[];
    for (final raw in lines) {
      final cleaned = _cleanText(raw);
      if (cleaned == null || cleaned.isEmpty) continue;
      final parsed = GroceryParser.parseLine(cleaned);
      if (parsed.name.isNotEmpty) {
        result.add(parsed);
      }
    }
    return result;
  }

  _RawRecipeData? _extractFromJsonLd(String html) {
    final scriptRegex = RegExp(
      r'''<script[^>]*type\s*=\s*["']application/ld\+json["'][^>]*>([\s\S]*?)</script>''',
      caseSensitive: false,
    );

    for (final match in scriptRegex.allMatches(html)) {
      final rawJson = match.group(1)?.trim();
      if (rawJson == null || rawJson.isEmpty) continue;

      dynamic decoded;
      try {
        decoded = json.decode(rawJson);
      } catch (_) {
        continue;
      }

      final recipeNode = _findRecipeNode(decoded);
      if (recipeNode == null) continue;

      final rawIngredients = _extractStringList(recipeNode['recipeIngredient']);
      if (rawIngredients.isEmpty) continue;

      final title = recipeNode['name'] is String
          ? recipeNode['name'] as String
          : null;
      final servings = _parseServings(recipeNode['recipeYield']);
      final imageUrl = _extractImageUrl(recipeNode['image']);

      return _RawRecipeData(
        title: title,
        rawIngredients: rawIngredients,
        servings: servings,
        imageUrl: imageUrl,
      );
    }
    return null;
  }

  Map<String, dynamic>? _findRecipeNode(dynamic node) {
    if (node is Map<String, dynamic>) {
      if (_isRecipeType(node['@type'])) {
        return node;
      }
      final graph = node['@graph'];
      if (graph is List) {
        for (final item in graph) {
          final found = _findRecipeNode(item);
          if (found != null) return found;
        }
      }
      for (final value in node.values) {
        if (value is Map || value is List) {
          final found = _findRecipeNode(value);
          if (found != null) return found;
        }
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _findRecipeNode(item);
        if (found != null) return found;
      }
    }
    return null;
  }

  bool _isRecipeType(dynamic typeField) {
    if (typeField is String) {
      return typeField.toLowerCase() == 'recipe' ||
          typeField.toLowerCase().endsWith('/recipe');
    }
    if (typeField is List) {
      return typeField.any(_isRecipeType);
    }
    return false;
  }

  List<String> _extractStringList(dynamic raw) {
    if (raw is List) {
      return raw.whereType<String>().toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .split(RegExp(r'\r?\n'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return const [];
  }

  int? _parseServings(dynamic rawYield) {
    String? text;
    if (rawYield is int) return rawYield > 0 ? rawYield : null;
    if (rawYield is num) return rawYield > 0 ? rawYield.toInt() : null;
    if (rawYield is String) {
      text = rawYield;
    } else if (rawYield is List && rawYield.isNotEmpty) {
      text = rawYield.first.toString();
    }
    if (text == null) return null;
    final match = RegExp(r'\b(\d{1,2})\b').firstMatch(text);
    if (match == null) return null;
    final parsed = int.tryParse(match.group(1)!);
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  String? _extractImageUrl(dynamic rawImage) {
    if (rawImage is String && rawImage.startsWith('http')) {
      return rawImage;
    }
    if (rawImage is List && rawImage.isNotEmpty) {
      return _extractImageUrl(rawImage.first);
    }
    if (rawImage is Map<String, dynamic>) {
      final url = rawImage['url'] ?? rawImage['contentUrl'];
      if (url is String && url.startsWith('http')) return url;
    }
    return null;
  }

  List<String> _extractMicrodataIngredients(String html) {
    final regex = RegExp(
      r'''itemprop\s*=\s*["'](?:recipeIngredient|ingredients)["'][^>]*>([\s\S]*?)</(?:li|span|p|div)>''',
      caseSensitive: false,
    );
    return regex
        .allMatches(html)
        .map((m) => _stripHtmlTags(m.group(1) ?? ''))
        .where((s) => s.isNotEmpty)
        .toList();
  }

  String? _extractMicrodataName(String html) {
    final regex = RegExp(
      r'''itemtype\s*=\s*["']https?://schema\.org/Recipe["'][\s\S]{0,2000}?itemprop\s*=\s*["']name["'][^>]*>([\s\S]*?)</''',
      caseSensitive: false,
    );
    final match = regex.firstMatch(html);
    if (match == null) return null;
    return _cleanText(_stripHtmlTags(match.group(1) ?? ''));
  }

  int? _extractMicrodataServings(String html) {
    final regex = RegExp(
      r'''itemprop\s*=\s*["']recipeYield["'][^>]*>([\s\S]*?)</''',
      caseSensitive: false,
    );
    final match = regex.firstMatch(html);
    if (match == null) return null;
    return _parseServings(_stripHtmlTags(match.group(1) ?? ''));
  }

  List<String> _extractHeuristicIngredients(String html) {
    final containerRegex = RegExp(
      r'''<(?:ul|ol)[^>]*class\s*=\s*["'][^"']*ingredient[^"']*["'][^>]*>([\s\S]*?)</(?:ul|ol)>''',
      caseSensitive: false,
    );
    final liRegex = RegExp(r'<li[^>]*>([\s\S]*?)</li>', caseSensitive: false);
    for (final container in containerRegex.allMatches(html)) {
      final items = liRegex
          .allMatches(container.group(1) ?? '')
          .map((m) => _stripHtmlTags(m.group(1) ?? ''))
          .where((s) => s.isNotEmpty)
          .toList();
      if (items.isNotEmpty) return items;
    }
    return const [];
  }

  String? _extractPageTitle(String html) {
    final ogTitle = RegExp(
      r'''<meta[^>]*property\s*=\s*["']og:title["'][^>]*content\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(html);
    if (ogTitle != null) {
      final cleaned = _cleanText(ogTitle.group(1));
      if (cleaned != null && cleaned.isNotEmpty) return cleaned;
    }

    final h1 = RegExp(
      r'<h1[^>]*>([\s\S]*?)</h1>',
      caseSensitive: false,
    ).firstMatch(html);
    if (h1 != null) {
      final cleaned = _cleanText(_stripHtmlTags(h1.group(1) ?? ''));
      if (cleaned != null && cleaned.isNotEmpty) return cleaned;
    }

    final titleTag = RegExp(
      r'<title[^>]*>([\s\S]*?)</title>',
      caseSensitive: false,
    ).firstMatch(html);
    if (titleTag != null) {
      final cleaned = _cleanText(_stripHtmlTags(titleTag.group(1) ?? ''));
      if (cleaned != null && cleaned.isNotEmpty) return cleaned;
    }
    return null;
  }

  static String _stripHtmlTags(String raw) {
    return raw.replaceAll(RegExp(r'<[^>]*>'), ' ');
  }

  static String? _cleanText(String? raw) {
    if (raw == null) return null;
    var text = _decodeHtmlEntities(raw);
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.isEmpty ? null : text;
  }

  static String _decodeHtmlEntities(String input) {
    var result = input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&frac12;', '1/2')
        .replaceAll('&frac14;', '1/4')
        .replaceAll('&frac34;', '3/4')
        .replaceAll('½', '1/2')
        .replaceAll('¼', '1/4')
        .replaceAll('¾', '3/4');

    result = result.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      return (code != null && code >= 0 && code <= 0x10FFFF)
          ? String.fromCharCode(code)
          : m.group(0)!;
    });
    result = result.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return (code != null && code >= 0 && code <= 0x10FFFF)
          ? String.fromCharCode(code)
          : m.group(0)!;
    });
    return result;
  }
}

class _RawRecipeData {
  final String? title;
  final List<String> rawIngredients;
  final int? servings;
  final String? imageUrl;

  const _RawRecipeData({
    required this.title,
    required this.rawIngredients,
    this.servings,
    this.imageUrl,
  });
}
