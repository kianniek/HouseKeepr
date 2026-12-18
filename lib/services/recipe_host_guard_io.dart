import 'dart:io' show InternetAddress;

/// IO implementation for DNS host validation to guard against SSRF.
Future<void> lookupAndValidateHost(
  String host,
  bool Function(List<int> rawAddress) isDisallowedIpBytes,
) async {
  final addrs = await InternetAddress.lookup(host);
  if (addrs.isEmpty || addrs.any((a) => isDisallowedIpBytes(a.rawAddress))) {
    throw const FormatException(
      'Blocked recipe URL resolving to private/local address.',
    );
  }
}
