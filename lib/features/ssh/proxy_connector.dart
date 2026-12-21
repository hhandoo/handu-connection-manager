import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

/// Refuses every proxied connection, so a connection that should go
/// through a proxy never goes direct instead. Used where no network is
/// wanted (tests, previews).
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

/// Opens a TCP connection to the proxy itself.
typedef ProxyDialer = Future<Socket> Function(String host, int port, Duration timeout);

/// Resolves a name locally (SOCKS5 with remote DNS off).
typedef ProxyResolver = Future<List<InternetAddress>> Function(String host);

/// The real [ProxyConnector]: SOCKS5 (RFC 1928, with the username and
/// password login of RFC 1929) and HTTP CONNECT (with Basic login).
///
/// * Only the proxy the user chose is contacted; the environment
///   (HTTPS_PROXY, ALL_PROXY) is never read.
/// * SOCKS5 sends the server's name for the proxy to look up when
///   [NetworkProxy.remoteDns] is on (the default), so this computer's DNS
///   never sees it.
/// * HTTP CONNECT reads at most [maxHeaderBytes] of reply header, needs a
///   2xx status, maps 407 to an authentication error and never follows a
///   redirect.
/// * Bytes the proxy sent after its reply (the server's SSH banner can
///   arrive in the same packet) are handed on, not lost.
class SocketProxyConnector implements ProxyConnector {
  SocketProxyConnector({ProxyDialer? dialer, ProxyResolver? resolver})
    : _dial = dialer ?? ((h, p, t) => Socket.connect(h, p, timeout: t)),
      _resolve = resolver ?? InternetAddress.lookup;

  final ProxyDialer _dial;
  final ProxyResolver _resolve;

  /// The longest HTTP reply header accepted from a proxy.
  static const maxHeaderBytes = 16 * 1024;

  @override
  Future<SSHSocket> connect({
    required NetworkProxy proxy,
    required String host,
    required int port,
    required Duration timeout,
    String? password,
  }) async {
    if (port < 1 || port > 65535) {
      throw AppException(FailureKind.validation, 'Port $port is not valid.');
    }
    if (_hasControl(host) || host.isEmpty) {
      throw AppException(FailureKind.validation, 'The server address cannot be sent to the proxy.');
    }
    final watch = Stopwatch()..start();
    Socket socket;
    try {
      socket = await _dial(proxy.host, proxy.port, timeout).timeout(timeout);
    } on TimeoutException {
      rethrow;
    } on SocketException catch (e) {
      throw AppException(
        FailureKind.network,
        'Could not reach the proxy ${proxy.name} at ${proxy.address}: ${e.osError?.message ?? e.message}',
        cause: e,
        hint: 'Check that the proxy is running and that its address and port are right.',
      );
    }
    final reader = _HandshakeReader(socket);
    final left = timeout - watch.elapsed;
    try {
      final exchange = proxy.type == ProxyType.socks5
          ? _socks5(reader, socket, proxy, host, port, password)
          : _httpConnect(reader, socket, proxy, host, port, password);
      await exchange.timeout(left.isNegative ? Duration.zero : left);
      return reader.handOver();
    } on Object {
      reader.cancel();
      socket.destroy();
      rethrow;
    }
  }

  // ------------------------------------------------------------------ SOCKS5

  Future<void> _socks5(
    _HandshakeReader reader,
    Socket socket,
    NetworkProxy proxy,
    String host,
    int port,
    String? password,
  ) async {
    final login = proxy.username.isNotEmpty;
    // No login (0), and username/password (2) when one is set.
    socket.add(login ? const [5, 2, 0, 2] : const [5, 1, 0]);
    final choice = await reader.read(2);
    if (choice[0] != 5) throw _proxyError(proxy, 'it did not answer as a SOCKS5 proxy');
    switch (choice[1]) {
      case 0:
        break;
      case 2 when login:
        final user = utf8.encode(proxy.username);
        final pass = utf8.encode(password ?? '');
        if (user.length > 255 || pass.length > 255) {
          throw AppException(FailureKind.validation, 'The login for the proxy ${proxy.name} is too long for SOCKS5.');
        }
        socket.add([1, user.length, ...user, pass.length, ...pass]);
        final status = await reader.read(2);
        if (status[1] != 0) {
          throw AppException(
            FailureKind.authentication,
            'The proxy ${proxy.name} refused the username or password.',
            hint: 'Edit the proxy in Settings → Network and check its login.',
          );
        }
      case 0xff:
        throw AppException(
          FailureKind.authentication,
          login
              ? 'The proxy ${proxy.name} accepts none of the login methods offered.'
              : 'The proxy ${proxy.name} needs a login.',
          hint: 'Edit the proxy in Settings → Network and set its username and password.',
        );
      default:
        throw _proxyError(proxy, 'it chose a login method that was not offered');
    }

    final address = await _socksAddress(proxy, host);
    socket.add([5, 1, 0, ...address, port >> 8, port & 0xff]);
    final head = await reader.read(4);
    if (head[0] != 5) throw _proxyError(proxy, 'it did not answer as a SOCKS5 proxy');
    // The bound address that follows is read and ignored.
    switch (head[3]) {
      case 1:
        await reader.read(4 + 2);
      case 4:
        await reader.read(16 + 2);
      case 3:
        final len = (await reader.read(1))[0];
        await reader.read(len + 2);
      default:
        throw _proxyError(proxy, 'its reply was malformed');
    }
    if (head[1] != 0) {
      throw AppException(
        FailureKind.network,
        'The proxy ${proxy.name} could not connect to $host:$port: ${socksReplyText(head[1])}.',
        hint: head[1] == 2 ? 'The proxy\'s rules do not allow this destination.' : null,
      );
    }
  }

  /// The SOCKS5 address of [host]: a literal address as such, a name as
  /// a name (remote DNS) or as the address this computer resolves.
  Future<List<int>> _socksAddress(NetworkProxy proxy, String host) async {
    final bare = host.startsWith('[') && host.endsWith(']') ? host.substring(1, host.length - 1) : host;
    final literal = InternetAddress.tryParse(bare);
    if (literal != null) {
      return literal.type == InternetAddressType.IPv6 ? [4, ...literal.rawAddress] : [1, ...literal.rawAddress];
    }
    if (proxy.remoteDns) {
      final name = utf8.encode(bare);
      if (name.length > 255) throw AppException(FailureKind.validation, 'The server name is too long for SOCKS5.');
      return [3, name.length, ...name];
    }
    final List<InternetAddress> found;
    try {
      found = await _resolve(bare);
    } on SocketException catch (e) {
      throw AppException(FailureKind.network, 'Could not look up $bare: ${e.osError?.message ?? e.message}');
    }
    final pick = found.where((a) => a.type == InternetAddressType.IPv4).firstOrNull ?? found.firstOrNull;
    if (pick == null) throw AppException(FailureKind.network, 'Could not look up $bare.');
    return pick.type == InternetAddressType.IPv6 ? [4, ...pick.rawAddress] : [1, ...pick.rawAddress];
  }

  /// RFC 1928 reply codes, in words.
  static String socksReplyText(int code) => switch (code) {
    1 => 'general failure',
    2 => 'not allowed by the proxy\'s rules',
    3 => 'network unreachable',
    4 => 'host unreachable',
    5 => 'connection refused',
    6 => 'TTL expired',
    7 => 'command not supported',
    8 => 'address type not supported',
    _ => 'error $code',
  };

  // ------------------------------------------------------------ HTTP CONNECT

  Future<void> _httpConnect(
    _HandshakeReader reader,
    Socket socket,
    NetworkProxy proxy,
    String host,
    int port,
    String? password,
  ) async {
    final bare = host.startsWith('[') && host.endsWith(']') ? host.substring(1, host.length - 1) : host;
    final authority = bare.contains(':') ? '[$bare]:$port' : '$bare:$port';
    final request = StringBuffer()
      ..write('CONNECT $authority HTTP/1.1\r\n')
      ..write('Host: $authority\r\n');
    if (proxy.username.isNotEmpty) {
      if (proxy.username.contains(':') || _hasControl(proxy.username) || _hasControl(password ?? '')) {
        throw AppException(
          FailureKind.validation,
          'The proxy username cannot contain ":" or control characters for HTTP Basic login.',
        );
      }
      final token = base64.encode(utf8.encode('${proxy.username}:${password ?? ''}'));
      request.write('Proxy-Authorization: Basic $token\r\n');
    }
    request.write('\r\n');
    socket.add(utf8.encode(request.toString()));

    final header = await reader.readHeader(maxHeaderBytes);
    if (header == null) throw _proxyError(proxy, 'its reply header was longer than $maxHeaderBytes bytes');
    final status = parseHttpStatus(header);
    if (status == null) throw _proxyError(proxy, 'it did not answer as an HTTP proxy');
    if (status == 407) {
      throw AppException(
        FailureKind.authentication,
        proxy.username.isEmpty
            ? 'The proxy ${proxy.name} needs a login.'
            : 'The proxy ${proxy.name} refused the username or password.',
        hint: 'Edit the proxy in Settings → Network and check its login.',
      );
    }
    if (status < 200 || status > 299) {
      throw AppException(
        FailureKind.network,
        'The proxy ${proxy.name} refused to connect to $host:$port (HTTP $status).',
        hint: status >= 300 && status < 400
            ? 'The proxy answered with a redirect, which is never followed.'
            : 'Many HTTP proxies only allow port 443; check the proxy\'s rules.',
      );
    }
  }

  /// The status code of an HTTP reply header, or null.
  static int? parseHttpStatus(String header) {
    final line = header.split('\r\n').first;
    final match = RegExp(r'^HTTP/1\.[01] (\d{3})(?: .*)?$').firstMatch(line);
    return match == null ? null : int.parse(match.group(1)!);
  }

  static AppException _proxyError(NetworkProxy proxy, String why) =>
      AppException(FailureKind.network, 'The proxy ${proxy.name} failed: $why.');

  static bool _hasControl(String s) => s.codeUnits.any((c) => c < 0x20 || c == 0x7f);
}

/// Reads the proxy's handshake from the socket, then hands the socket on
/// with whatever came after the handshake.
class _HandshakeReader {
  _HandshakeReader(this._socket) {
    _sub = _socket.listen(
      (chunk) {
        _buffer.add(chunk);
        _wake();
      },
      onError: (Object e) {
        _error = e;
        _wake();
      },
      onDone: () {
        _done = true;
        _wake();
      },
    );
  }

  final Socket _socket;
  late final StreamSubscription<Uint8List> _sub;
  final _buffer = BytesBuilder();
  Completer<void>? _waiting;
  bool _done = false;
  Object? _error;

  void _wake() {
    final w = _waiting;
    _waiting = null;
    w?.complete();
  }

  Future<void> _more() async {
    if (_error != null) {
      throw AppException(FailureKind.network, 'The proxy connection failed.', cause: _error);
    }
    if (_done) throw AppException(FailureKind.network, 'The proxy closed the connection.');
    _waiting = Completer<void>();
    await _waiting!.future;
  }

  Future<Uint8List> read(int n) async {
    while (_buffer.length < n) {
      await _more();
    }
    final all = _buffer.takeBytes();
    _buffer.add(Uint8List.sublistView(all, n));
    return Uint8List.sublistView(all, 0, n);
  }

  /// The header up to and including the blank line; null when it grows
  /// past [max] bytes.
  Future<String?> readHeader(int max) async {
    var scanned = 0;
    while (true) {
      final bytes = _buffer.toBytes();
      for (var i = scanned < 3 ? 3 : scanned; i < bytes.length && i < max; i++) {
        if (bytes[i - 3] == 13 && bytes[i - 2] == 10 && bytes[i - 1] == 13 && bytes[i] == 10) {
          return latin1.decode(await read(i + 1));
        }
      }
      if (bytes.length >= max) return null;
      scanned = bytes.length;
      await _more();
    }
  }

  void cancel() => unawaited(_sub.cancel());

  SSHSocket handOver() {
    _sub.pause();
    final leftover = _buffer.takeBytes();
    return _ProxiedSocket(_socket, _sub, leftover, done: _done, error: _error);
  }
}

/// The socket to the proxy once it relays to the server: bytes that
/// arrived with the proxy's reply come first, and pausing the stream
/// pauses reading from the network (back-pressure).
class _ProxiedSocket implements SSHSocket {
  _ProxiedSocket(
    this._socket,
    StreamSubscription<Uint8List> sub,
    Uint8List leftover, {
    bool done = false,
    Object? error,
  }) : _sub = sub {
    _controller = StreamController<Uint8List>(
      onListen: () {
        if (leftover.isNotEmpty) _controller.add(leftover);
        if (error != null) _controller.addError(error);
        if (done) {
          unawaited(_controller.close());
          return;
        }
        _sub
          ..onData(_controller.add)
          ..onError(_controller.addError)
          ..onDone(() => unawaited(_controller.close()))
          ..resume();
      },
      onPause: _sub.pause,
      onResume: _sub.resume,
      onCancel: _sub.cancel,
    );
  }

  final Socket _socket;
  final StreamSubscription<Uint8List> _sub;
  late final StreamController<Uint8List> _controller;

  @override
  Stream<Uint8List> get stream => _controller.stream;

  @override
  StreamSink<List<int>> get sink => _socket;

  @override
  Future<void> get done => _socket.done;

  @override
  Future<void> close() => _socket.close();

  @override
  void destroy() {
    _socket.destroy();
    unawaited(_sub.cancel());
  }

  @override
  Future<void> flush() => _socket.flush();

  @override
  String toString() => '_ProxiedSocket';
}
