/// Web/stub implementation for DNS host validation.
/// On web, browser fetch/CORS enforces network boundaries and `dart:io`
/// `InternetAddress.lookup` is unavailable.
Future<void> lookupAndValidateHost(
  String host,
  bool Function(List<int> rawAddress) isDisallowedIpBytes,
) async {}
