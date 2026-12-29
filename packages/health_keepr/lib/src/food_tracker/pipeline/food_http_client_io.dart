import 'dart:convert';
import 'dart:io';

import 'food_http_client.dart';

FoodHttpClient createPlatformFoodHttpClient() => _IoFoodHttpClient();

class _IoFoodHttpClient implements FoodHttpClient {
  @override
  Future<FoodHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(timeout);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(timeout);
      return FoodHttpResponse(statusCode: response.statusCode, body: body);
    } finally {
      client.close(force: true);
    }
  }
}
