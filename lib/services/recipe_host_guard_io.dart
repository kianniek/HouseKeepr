import 'dart:io' show ConnectionTask, HttpClient, InternetAddress, Socket;

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// IO implementation for DNS host validation to guard against SSRF.
///
/// Resolves [host] once and verifies every returned address is public.
Future<void> lookupAndValidateHost(
  String host,
  bool Function(List<int> rawAddress) isDisallowedIpBytes,
) async {
  await _resolveAndValidate(host, isDisallowedIpBytes);
}

Future<List<InternetAddress>> _resolveAndValidate(
  String host,
  bool Function(List<int> rawAddress) isDisallowedIpBytes,
) async {
  final stripped = host.startsWith('[') && host.endsWith(']')
      ? host.substring(1, host.length - 1)
      : host;
  final literal = InternetAddress.tryParse(stripped);
  final addrs = literal != null
      ? <InternetAddress>[literal]
      : await InternetAddress.lookup(stripped);
  if (addrs.isEmpty || addrs.any((a) => isDisallowedIpBytes(a.rawAddress))) {
    throw const FormatException(
      'Blocked recipe URL resolving to private/local address.',
    );
  }
  return addrs;
}

/// Creates an [http.Client] that resolves DNS once per connection via
/// [HttpClient.connectionFactory], validates all returned IPs against
/// [isDisallowedIpBytes], and connects directly to the validated IP address
/// to prevent DNS rebinding (TOCTOU).
http.Client createGuardedHttpClient(
  bool Function(List<int> rawAddress) isDisallowedIpBytes,
) {
  final ioClient = HttpClient();
  ioClient.autoUncompress = true;
  ioClient.findProxy = (_) => 'DIRECT';
  ioClient.connectionFactory = (Uri uri, String? proxyHost, int? proxyPort) {
    return _connectPinned(uri, proxyHost, proxyPort, isDisallowedIpBytes);
  };
  return IOClient(ioClient);
}

Future<ConnectionTask<Socket>> _connectPinned(
  Uri uri,
  String? proxyHost,
  int? proxyPort,
  bool Function(List<int> rawAddress) isDisallowedIpBytes,
) async {
  if (proxyHost != null && proxyHost.isNotEmpty) {
    final proxyAddrs = await _resolveAndValidate(
      proxyHost,
      isDisallowedIpBytes,
    );
    return Socket.startConnect(proxyAddrs.first, proxyPort ?? 80);
  }

  final addrs = await _resolveAndValidate(uri.host, isDisallowedIpBytes);
  final port = uri.hasPort
      ? uri.port
      : (uri.scheme.toLowerCase() == 'https' ? 443 : 80);
  return Socket.startConnect(addrs.first, port);
}
