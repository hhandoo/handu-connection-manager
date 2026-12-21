import 'package:dartssh2/dartssh2.dart';

import '../../core/errors/app_exception.dart';
import '../../domain/entities/network_proxy.dart';

/// Opens the TCP connection of a route's first hop through a saved
/// SOCKS5 or HTTP CONNECT proxy, and hands back a socket the SSH layer
/// talks through as if it reached the server directly. Host-key checks
/// still apply to the real server, so the proxy cannot change the session.
abstract interface class ProxyConnector {
  /// Connects to [host]:[port] through [proxy]. [password] is the proxy
  /// login's password, read from the credential store just before the call;
  /// null when the proxy needs no login. The whole exchange with the proxy
  /// must finish within [timeout].
  Future<SSHSocket> connect({
    required NetworkProxy proxy,
    required String host,
    required int port,
    required Duration timeout,
    String? password,
  });
}

/// Used until a proxy implementation is plugged in: refuses every proxied
/// connection, so a connection that should go through a proxy never goes
/// direct instead.
class UnavailableProxyConnector implements ProxyConnector {
  const UnavailableProxyConnector();

  @override
  Future<SSHSocket> connect({
    required NetworkProxy proxy,
    required String host,
    required int port,
    required Duration timeout,
    String? password,
  }) async => throw AppException(
    FailureKind.unsupported,
    'Connecting through a ${proxy.type.label} proxy is not available in this build.',
    hint: 'Remove the proxy from the connection to connect directly.',
  );
}
