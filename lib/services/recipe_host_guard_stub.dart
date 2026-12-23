import 'package:http/http.dart' as http;

/// Web/stub implementation for DNS host validation.
/// On web, browser fetch/CORS enforces network boundaries and `dart:io`
/// `InternetAddress.lookup` is unavailable.
Future<void> lookupAndValidateHost(
  String host,
  bool Function(List<int> rawAddress) isDisallowedIpBytes,
) async {}

/// Web/stub implementation returning a standard [http.Client].
http.Client createGuardedHttpClient(
  bool Function(List<int> rawAddress) isDisallowedIpBytes,
) => http.Client();
