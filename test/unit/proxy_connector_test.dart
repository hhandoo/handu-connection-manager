import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/network_proxy.dart';
import 'package:handu_link/features/ssh/proxy_connector.dart';

import '../support/proxy_relays.dart';

/// An echo server standing in for the SSH server behind the proxy.
class _Echo {
  _Echo._(this._server) {
    _server.listen((s) {
      _open.add(s);
      // A write racing the other end's close fails here, not in the test.
      s.done.ignore();
      s.add(utf8.encode('HELLO\n'));
      s.listen(s.add, onDone: s.destroy, onError: (Object _) => s.destroy());
    });
  }
  final ServerSocket _server;
  final _open = <Socket>[];
  int get port => _server.port;
  static Future<_Echo> start() async => _Echo._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));
  Future<void> close() async {
    await _server.close();
    for (final s in _open) {
      s.destroy();
    }
  }
}

/// A fake proxy that answers with fixed bytes, for replies the test relays
/// never send.
class _Scripted {
  _Scripted._(this._server, this.reply) {
    _server.listen((s) {
      _open.add(s);
      s.listen((data) {
        received.addAll(data);
        final r = reply(received);
        if (r != null) s.add(r);
      }, onError: (Object _) {});
    });
  }
  final ServerSocket _server;
  final List<int>? Function(List<int> received) reply;
  final received = <int>[];
  final _open = <Socket>[];
  int get port => _server.port;
  static Future<_Scripted> start(List<int>? Function(List<int>) reply) async =>
      _Scripted._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), reply);
  Future<void> close() async {
    await _server.close();
    for (final s in _open) {
      s.destroy();
    }
  }
}

NetworkProxy _proxy(ProxyType type, int port, {String username = '', bool remoteDns = true}) {
  final now = DateTime.now();
  return NetworkProxy(
    id: 'p1',
    name: 'Test proxy',
    type: type,
    host: '127.0.0.1',
    port: port,
    username: username,
    remoteDns: remoteDns,
    createdAt: now,
    updatedAt: now,
  );
}

Future<String> _readLine(SSHSocket s, {int bytes = 6}) async {
  final out = <int>[];
  await for (final chunk in s.stream) {
    out.addAll(chunk);
    if (out.length >= bytes) break;
  }
  return utf8.decode(out);
}

Matcher _fails(FailureKind kind, [Pattern? message]) => throwsA(
  isA<AppException>()
      .having((e) => e.kind, 'kind', kind)
      .having((e) => e.message, 'message', message == null ? anything : contains(message)),
);

void main() {
  late _Echo echo;
  final connector = SocketProxyConnector();
  const timeout = Duration(seconds: 5);

  setUp(() async => echo = await _Echo.start());
  tearDown(() => echo.close());

  group('SOCKS5', () {
    test('without a login, the server name goes to the proxy (remote DNS)', () async {
      final relay = await TestSocks5Proxy.start();
      addTearDown(relay.close);
      final s = await connector.connect(
        proxy: _proxy(ProxyType.socks5, relay.port),
        host: 'localhost',
        port: echo.port,
        timeout: timeout,
      );
      expect(await _readLine(s), 'HELLO\n');
      expect(relay.requests.single.host, 'localhost');
      expect(relay.requests.single.byName, isTrue);
      s.destroy();
    });

    test('with remote DNS off, this computer looks the name up and sends the address', () async {
      final relay = await TestSocks5Proxy.start();
      addTearDown(relay.close);
      final looked = <String>[];
      final local = SocketProxyConnector(
        resolver: (h) async {
          looked.add(h);
          return [InternetAddress.loopbackIPv4];
        },
      );
      final s = await local.connect(
        proxy: _proxy(ProxyType.socks5, relay.port, remoteDns: false),
        host: 'server.internal',
        port: echo.port,
        timeout: timeout,
      );
      expect(await _readLine(s), 'HELLO\n');
      expect(looked, ['server.internal']);
      expect(relay.requests.single.byName, isFalse);
      expect(relay.requests.single.host, '127.0.0.1');
      s.destroy();
    });

    test('an address is sent as an address', () async {
      final relay = await TestSocks5Proxy.start();
      addTearDown(relay.close);
      final s = await connector.connect(
        proxy: _proxy(ProxyType.socks5, relay.port),
        host: '127.0.0.1',
        port: echo.port,
        timeout: timeout,
      );
      expect(await _readLine(s), 'HELLO\n');
      expect(relay.requests.single.byName, isFalse);
      s.destroy();
    });

    test('a username and password log in', () async {
      final relay = await TestSocks5Proxy.start(username: 'me', password: 'pw');
      addTearDown(relay.close);
      final s = await connector.connect(
        proxy: _proxy(ProxyType.socks5, relay.port, username: 'me'),
        host: '127.0.0.1',
        port: echo.port,
        timeout: timeout,
        password: 'pw',
      );
      expect(await _readLine(s), 'HELLO\n');
      expect(relay.requests.single.username, 'me');
      s.destroy();
    });

    test('a wrong password is an authentication failure', () async {
      final relay = await TestSocks5Proxy.start(username: 'me', password: 'pw');
      addTearDown(relay.close);
      await expectLater(
        connector.connect(
          proxy: _proxy(ProxyType.socks5, relay.port, username: 'me'),
          host: '127.0.0.1',
          port: echo.port,
          timeout: timeout,
          password: 'wrong',
        ),
        _fails(FailureKind.authentication, 'refused the username or password'),
      );
    });

    test('a proxy that needs a login, given none, says so', () async {
      final relay = await TestSocks5Proxy.start(username: 'me', password: 'pw');
      addTearDown(relay.close);
      await expectLater(
        connector.connect(
          proxy: _proxy(ProxyType.socks5, relay.port),
          host: '127.0.0.1',
          port: echo.port,
          timeout: timeout,
        ),
        _fails(FailureKind.authentication, 'needs a login'),
      );
    });

    test('a refused destination reports the reply code in words', () async {
      final relay = await TestSocks5Proxy.start();
      addTearDown(relay.close);
      final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = closed.port;
      await closed.close();
      await expectLater(
        connector.connect(proxy: _proxy(ProxyType.socks5, relay.port), host: '127.0.0.1', port: port, timeout: timeout),
        _fails(FailureKind.network, 'connection refused'),
      );
    });

    test('bytes sent with the reply are handed on, not lost', () async {
      final banner = utf8.encode('SSH-2.0-banner\r\n');
      final fake = await _Scripted.start((r) {
        if (r.length == 3) return [5, 0];
        if (r.length > 3) return [5, 0, 0, 1, 127, 0, 0, 1, 0, 22, ...banner];
        return null;
      });
      addTearDown(fake.close);
      final s = await connector.connect(
        proxy: _proxy(ProxyType.socks5, fake.port),
        host: 'example.com',
        port: 22,
        timeout: timeout,
      );
      expect(await _readLine(s, bytes: banner.length), 'SSH-2.0-banner\r\n');
      // The request named the host for the proxy to resolve.
      expect(fake.received.sublist(3, 8), [5, 1, 0, 3, 'example.com'.length]);
      s.destroy();
    });

    test('reply codes read as words', () {
      expect(SocketProxyConnector.socksReplyText(2), contains('not allowed'));
      expect(SocketProxyConnector.socksReplyText(5), 'connection refused');
      expect(SocketProxyConnector.socksReplyText(99), 'error 99');
    });
  });

  group('HTTP CONNECT', () {
    test('connects and pipes both ways', () async {
      final relay = await TestHttpConnectProxy.start();
      addTearDown(relay.close);
      final s = await connector.connect(
        proxy: _proxy(ProxyType.http, relay.port),
        host: '127.0.0.1',
        port: echo.port,
        timeout: timeout,
      );
      // One listener for the whole exchange: cancelling it after the banner
      // would shut the socket's reading side while the echo is on its way.
      final received = <int>[];
      final more = StreamController<void>.broadcast();
      final sub = s.stream.listen((chunk) {
        received.addAll(chunk);
        more.add(null);
      });
      Future<void> until(String text) async {
        while (utf8.decode(received, allowMalformed: true) != text) {
          await more.stream.first.timeout(timeout);
        }
      }

      await until('HELLO\n');
      s.sink.add(utf8.encode('ping'));
      await until('HELLO\nping');
      expect(relay.requests.single.headers['host'], '127.0.0.1:${echo.port}');
      expect(relay.requests.single.headers.containsKey('proxy-authorization'), isFalse);
      await sub.cancel();
      await more.close();
      s.destroy();
    });

    test('Basic login from the store', () async {
      final relay = await TestHttpConnectProxy.start(username: 'me', password: 'pw');
      addTearDown(relay.close);
      final s = await connector.connect(
        proxy: _proxy(ProxyType.http, relay.port, username: 'me'),
        host: '127.0.0.1',
        port: echo.port,
        timeout: timeout,
        password: 'pw',
      );
      expect(await _readLine(s), 'HELLO\n');
      expect(relay.requests.single.username, 'me');
      s.destroy();
    });

    test('407 is an authentication failure', () async {
      final relay = await TestHttpConnectProxy.start(username: 'me', password: 'pw');
      addTearDown(relay.close);
      await expectLater(
        connector.connect(
          proxy: _proxy(ProxyType.http, relay.port, username: 'me'),
          host: '127.0.0.1',
          port: echo.port,
          timeout: timeout,
          password: 'nope',
        ),
        _fails(FailureKind.authentication),
      );
    });

    test('a redirect is not followed', () async {
      final fake = await _Scripted.start(
        (r) => utf8.decode(r, allowMalformed: true).contains('\r\n\r\n')
            ? utf8.encode('HTTP/1.1 302 Found\r\nLocation: http://elsewhere/\r\n\r\n')
            : null,
      );
      addTearDown(fake.close);
      await expectLater(
        connector.connect(proxy: _proxy(ProxyType.http, fake.port), host: 'h', port: 22, timeout: timeout),
        _fails(FailureKind.network, 'HTTP 302'),
      );
    });

    test('a reply header over 16 KB is refused', () async {
      final fake = await _Scripted.start(
        (r) => !utf8.decode(r, allowMalformed: true).contains('\r\n\r\n')
            ? null
            : utf8.encode('HTTP/1.1 200 OK\r\nX: ${'a' * 20000}\r\n\r\n'),
      );
      addTearDown(fake.close);
      await expectLater(
        connector.connect(proxy: _proxy(ProxyType.http, fake.port), host: 'h', port: 22, timeout: timeout),
        _fails(FailureKind.network, 'longer than'),
      );
    });

    test('bytes after the header are handed on', () async {
      final fake = await _Scripted.start(
        (r) => utf8.decode(r, allowMalformed: true).contains('\r\n\r\n')
            ? utf8.encode('HTTP/1.0 200 Connection established\r\n\r\nSSH-2.0-x\r\n')
            : null,
      );
      addTearDown(fake.close);
      final s = await connector.connect(
        proxy: _proxy(ProxyType.http, fake.port),
        host: '::1',
        port: 2222,
        timeout: timeout,
      );
      expect(await _readLine(s, bytes: 11), 'SSH-2.0-x\r\n');
      expect(utf8.decode(fake.received), startsWith('CONNECT [::1]:2222 HTTP/1.1\r\nHost: [::1]:2222\r\n'));
      s.destroy();
    });

    test('a username with a colon cannot be sent as Basic login', () async {
      final relay = await TestHttpConnectProxy.start();
      addTearDown(relay.close);
      await expectLater(
        connector.connect(
          proxy: _proxy(ProxyType.http, relay.port, username: 'a:b'),
          host: '127.0.0.1',
          port: echo.port,
          timeout: timeout,
        ),
        _fails(FailureKind.validation),
      );
    });

    test('status lines parse', () {
      expect(SocketProxyConnector.parseHttpStatus('HTTP/1.1 200 Connection established\r\n'), 200);
      expect(SocketProxyConnector.parseHttpStatus('HTTP/1.0 407\r\n'), 407);
      expect(SocketProxyConnector.parseHttpStatus('SSH-2.0-OpenSSH\r\n'), isNull);
    });
  });

  test('a proxy that never answers times out', () async {
    final silent = await _Scripted.start((_) => null);
    addTearDown(silent.close);
    await expectLater(
      connector.connect(
        proxy: _proxy(ProxyType.socks5, silent.port),
        host: 'h',
        port: 22,
        timeout: const Duration(milliseconds: 300),
      ),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('a proxy that is not running is named in the error', () async {
    final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = s.port;
    await s.close();
    await expectLater(
      connector.connect(proxy: _proxy(ProxyType.socks5, port), host: 'h', port: 22, timeout: timeout),
      _fails(FailureKind.network, 'Could not reach the proxy Test proxy'),
    );
  });

  test('control characters in the server name are never sent', () async {
    await expectLater(
      connector.connect(proxy: _proxy(ProxyType.http, 1), host: 'h\r\nX: y', port: 22, timeout: timeout),
      _fails(FailureKind.validation),
    );
  });

  test('pausing the stream holds back reading (back-pressure)', () async {
    final relay = await TestSocks5Proxy.start();
    addTearDown(relay.close);
    final s = await connector.connect(
      proxy: _proxy(ProxyType.socks5, relay.port),
      host: '127.0.0.1',
      port: echo.port,
      timeout: timeout,
    );
    final got = <int>[];
    final sub = s.stream.listen(got.addAll);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    sub.pause();
    final before = got.length;
    s.sink.add(Uint8List(1000));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(got.length, before);
    sub.resume();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(got.length, before + 1000);
    await sub.cancel();
    s.destroy();
  });
}
