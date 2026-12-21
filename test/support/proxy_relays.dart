import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One connection a test proxy was asked to make.
class RelayRequest {
  RelayRequest(this.host, this.port, {this.byName = false, this.username, this.headers = const {}});

  /// The destination as the client sent it.
  final String host;
  final int port;

  /// SOCKS5: the client sent a name for the proxy to look up (ATYP 3)
  /// rather than an address.
  final bool byName;

  /// The login the client gave, if any.
  final String? username;

  /// HTTP CONNECT: the request headers, names in lower case.
  final Map<String, String> headers;

  @override
  String toString() => 'RelayRequest($host:$port${byName ? ', by name' : ''})';
}

/// Reads exact byte counts from a socket, then hands over to piping.
class _Reader {
  _Reader(Socket socket) {
    _sub = socket.listen(
      (chunk) {
        if (_pipeTo != null) {
          _pipeTo!.add(chunk);
          return;
        }
        _buffer.add(chunk);
        _wake();
      },
      onError: (Object _) => _close(),
      onDone: _close,
    );
  }

  late final StreamSubscription<Uint8List> _sub;
  final _buffer = BytesBuilder();
  Completer<void>? _waiting;
  bool _done = false;
  Socket? _pipeTo;
  void Function()? onDone;

  void _wake() {
    final w = _waiting;
    _waiting = null;
    w?.complete();
  }

  void _close() {
    _done = true;
    _wake();
    onDone?.call();
  }

  Future<Uint8List> read(int n) async {
    while (_buffer.length < n) {
      if (_done) throw const SocketException('closed');
      _waiting = Completer<void>();
      await _waiting!.future;
    }
    final all = _buffer.takeBytes();
    _buffer.add(Uint8List.sublistView(all, n));
    return Uint8List.sublistView(all, 0, n);
  }

  /// Reads up to and including the first `\r\n\r\n`.
  Future<String> readHeader({int max = 16384}) async {
    while (true) {
      final bytes = _buffer.toBytes();
      for (var i = 3; i < bytes.length; i++) {
        if (bytes[i - 3] == 13 && bytes[i - 2] == 10 && bytes[i - 1] == 13 && bytes[i] == 10) {
          return latin1.decode(await read(i + 1));
        }
      }
      if (bytes.length > max || _done) throw const SocketException('bad header');
      _waiting = Completer<void>();
      await _waiting!.future;
    }
  }

  /// Sends what is buffered, and everything that arrives later, to [to].
  void pipeTo(Socket to) {
    final rest = _buffer.takeBytes();
    if (rest.isNotEmpty) to.add(rest);
    _pipeTo = to;
  }

  Future<void> cancel() => _sub.cancel();
}

abstract class _Relay {
  _Relay(this._server) {
    _server.listen(_accept);
  }

  final ServerSocket _server;
  final _open = <Socket>{};

  /// Every connection the proxy was asked for, in order.
  final requests = <RelayRequest>[];

  /// Connections the client made to the proxy itself.
  int accepted = 0;

  int get port => _server.port;
  String get host => _server.address.address;

  void _accept(Socket client) {
    accepted++;
    _open.add(client);
    // A write racing the other end's close (a test ending while bytes are
    // relayed) fails the write, not the test.
    client.done.ignore();
    unawaited(_handle(client, _Reader(client)).catchError((Object _) => client.destroy()));
  }

  Future<void> _handle(Socket client, _Reader reader);

  /// Connects to the destination and pipes both ways.
  Future<Socket?> _dial(String host, int port) async {
    try {
      final upstream = await Socket.connect(host, port, timeout: const Duration(seconds: 5));
      _open.add(upstream);
      upstream.done.ignore();
      return upstream;
    } on SocketException {
      return null;
    }
  }

  void _pipe(Socket client, _Reader reader, Socket upstream) {
    reader.pipeTo(upstream);
    reader.onDone = upstream.destroy;
    upstream.listen(client.add, onDone: client.destroy, onError: (Object _) => client.destroy());
  }

  Future<void> close() async {
    await _server.close();
    for (final s in _open) {
      s.destroy();
    }
  }
}

/// A SOCKS5 proxy for tests (RFC 1928, CONNECT only), with optional
/// username/password login (RFC 1929). It really connects, so SSH runs
/// through it end to end; [requests] shows what was asked.
class TestSocks5Proxy extends _Relay {
  TestSocks5Proxy._(super.server, this.username, this.password);

  final String? username;
  final String? password;

  static Future<TestSocks5Proxy> start({String? username, String? password}) async =>
      TestSocks5Proxy._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), username, password);

  @override
  Future<void> _handle(Socket client, _Reader reader) async {
    final hello = await reader.read(2);
    if (hello[0] != 5) return client.destroy();
    final methods = await reader.read(hello[1]);
    final needLogin = username != null;
    final method = needLogin ? 2 : 0;
    if (!methods.contains(method)) {
      client.add([5, 0xff]);
      return _hangUp(client);
    }
    client.add([5, method]);
    String? user;
    if (needLogin) {
      final ver = await reader.read(2);
      final name = utf8.decode(await reader.read(ver[1]));
      final passLen = (await reader.read(1))[0];
      final pass = utf8.decode(await reader.read(passLen));
      final ok = name == username && pass == password;
      client.add([1, ok ? 0 : 1]);
      if (!ok) return _hangUp(client);
      user = name;
    }
    final head = await reader.read(4);
    if (head[1] != 1) {
      // Only CONNECT.
      client.add([5, 7, 0, 1, 0, 0, 0, 0, 0, 0]);
      return client.destroy();
    }
    final String host;
    var byName = false;
    switch (head[3]) {
      case 1:
        host = InternetAddress.fromRawAddress(await reader.read(4)).address;
      case 4:
        host = InternetAddress.fromRawAddress(await reader.read(16)).address;
      case 3:
        final len = (await reader.read(1))[0];
        host = utf8.decode(await reader.read(len));
        byName = true;
      default:
        client.add([5, 8, 0, 1, 0, 0, 0, 0, 0, 0]);
        return client.destroy();
    }
    final portBytes = await reader.read(2);
    final port = portBytes[0] << 8 | portBytes[1];
    requests.add(RelayRequest(host, port, byName: byName, username: user));
    final upstream = await _dial(host, port);
    if (upstream == null) {
      // Connection refused.
      client.add([5, 5, 0, 1, 0, 0, 0, 0, 0, 0]);
      return client.destroy();
    }
    client.add([5, 0, 0, 1, 127, 0, 0, 1, 0, 0]);
    _pipe(client, reader, upstream);
  }
}

/// An HTTP CONNECT proxy for tests, with optional Basic login. It really
/// connects, so SSH runs through it end to end.
class TestHttpConnectProxy extends _Relay {
  TestHttpConnectProxy._(super.server, this.username, this.password);

  final String? username;
  final String? password;

  static Future<TestHttpConnectProxy> start({String? username, String? password}) async =>
      TestHttpConnectProxy._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), username, password);

  @override
  Future<void> _handle(Socket client, _Reader reader) async {
    final header = await reader.readHeader();
    final lines = header.split('\r\n');
    final parts = lines.first.split(' ');
    final headers = <String, String>{
      for (final l in lines.skip(1))
        if (l.contains(':'))
          l.substring(0, l.indexOf(':')).trim().toLowerCase(): l.substring(l.indexOf(':') + 1).trim(),
    };
    if (parts.length != 3 || parts[0] != 'CONNECT') {
      client.write('HTTP/1.1 405 Method Not Allowed\r\n\r\n');
      return client.destroy();
    }
    final target = parts[1];
    final colon = target.lastIndexOf(':');
    var host = target.substring(0, colon);
    if (host.startsWith('[') && host.endsWith(']')) host = host.substring(1, host.length - 1);
    final port = int.parse(target.substring(colon + 1));
    String? user;
    if (username != null) {
      final expected = 'Basic ${base64.encode(utf8.encode('$username:$password'))}';
      if (headers['proxy-authorization'] != expected) {
        requests.add(RelayRequest(host, port, byName: true, headers: headers));
        client.write('HTTP/1.1 407 Proxy Authentication Required\r\nProxy-Authenticate: Basic realm="test"\r\n\r\n');
        return client.destroy();
      }
      user = username;
    }
    requests.add(RelayRequest(host, port, byName: true, username: user, headers: headers));
    final upstream = await _dial(host, port);
    if (upstream == null) {
      client.write('HTTP/1.1 502 Bad Gateway\r\n\r\n');
      return client.destroy();
    }
    client.write('HTTP/1.1 200 Connection established\r\n\r\n');
    _pipe(client, reader, upstream);
  }
}

/// Sends what was written, then closes. `destroy()` drops unsent bytes, and
/// on Windows the client may then see only part of the last reply.
Future<void> _hangUp(Socket client) async {
  try {
    await client.flush();
    await client.close();
  } on Object {
    client.destroy();
  }
}
