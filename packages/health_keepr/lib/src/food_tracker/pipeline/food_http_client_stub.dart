import 'food_http_client.dart';

FoodHttpClient createPlatformFoodHttpClient() => _StubFoodHttpClient();

class _StubFoodHttpClient implements FoodHttpClient {
  @override
  Future<FoodHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    Duration timeout = const Duration(seconds: 3),
  }) async {
    return const FoodHttpResponse(statusCode: 503, body: '');
  }
}
