import 'food_http_client_stub.dart'
    if (dart.library.io) 'food_http_client_io.dart';

/// Minimal HTTP response returned by [FoodHttpClient].
class FoodHttpResponse {
  const FoodHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

/// Platform-safe HTTP GET abstraction for Open Food Facts / USDA FDC clients.
abstract class FoodHttpClient {
  Future<FoodHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    Duration timeout = const Duration(seconds: 3),
  });
}

/// Creates the default platform [FoodHttpClient] (IO on Android/Desktop, stub on web).
FoodHttpClient createDefaultFoodHttpClient() => createPlatformFoodHttpClient();
