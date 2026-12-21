@Tags(['integration'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/proxy_connector.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/proxy_relays.dart';
import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// SSH and SFTP through the real SOCKS5 and HTTP CONNECT connector and the
/// test relays, against a real OpenSSH server.
void main() {
  if (!TestSshd.available) {
    test('proxy integration tests', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late SshKeyMetadata key;

  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() => sshd.dispose());

  setUp(() async {
    env = TestEnv();
    final pem = await sshd.createClientKey('proxy_${DateTime.now().microsecondsSinceEpoch}');
    key = await env.vault.importKey(label: 'k', privatePem: pem);
  });
  tearDown(() => env.dispose());

  SshConnector connector({SocketFactory? direct}) => SshConnector(
    vault: env.vault,
    verifier: env.verifier,
    history: env.history,
    keys: env.keys,
    proxyConnector: SocketProxyConnector(),
    socketFactory: direct,
  );

  NetworkProxy proxy(ProxyType type, int port, {String username = '', String? credentialId}) {
    final now = DateTime.now();
    return NetworkProxy(
      id: 'px',
      name: 'Relay',
      type: type,
      host: '127.0.0.1',
      port: port,
      username: username,
      credentialId: credentialId,
      createdAt: now,
      updatedAt: now,
    );
  }

  SshTarget target({NetworkProxy? via, String host = '127.0.0.1'}) => SshTarget(
    profileId: 'p',
    label: 'test',
    host: host,
    port: sshd.port,
    username: sshd.user,
    authMethod: AuthMethod.publicKey,
    keyId: key.id,
    keepAlive: null,
    connectTimeout: const Duration(seconds: 10),
    proxy: via,
  );

  for (final type in ProxyType.values) {
    test('${type.label}: SSH runs through the proxy, never direct', () async {
      final relay = type == ProxyType.socks5 ? await TestSocks5Proxy.start() : await TestHttpConnectProxy.start();
      addTearDown(relay.close);
      var direct = 0;
      final conn = await connector(
        direct: (h, port, t) {
          direct++;
          throw StateError('went direct');
        },
      ).connect(target(via: proxy(type, relay.port), host: 'localhost'), ScriptedInteraction());
      expect((await conn.run('echo via-proxy')).trim(), 'via-proxy');
      expect(direct, 0);
      expect(relay.requests.single.host, 'localhost');
      expect(relay.requests.single.port, sshd.port);
      await conn.close();
    });

    test('${type.label}: the login comes from the store; a wrong one fails as authentication', () async {
      final relay = type == ProxyType.socks5
          ? await TestSocks5Proxy.start(username: 'me', password: 'right')
          : await TestHttpConnectProxy.start(username: 'me', password: 'right');
      addTearDown(relay.close);
      final good = await env.vault.savePassword(label: 'proxy', username: 'me', password: 'right');
      final conn = await connector().connect(
        target(
          via: proxy(type, relay.port, username: 'me', credentialId: good.id),
        ),
        ScriptedInteraction(),
      );
      expect(conn.isConnected, isTrue);
      await conn.close();

      final bad = await env.vault.savePassword(label: 'proxy2', username: 'me', password: 'wrong');
      await expectLater(
        connector().connect(
          target(
            via: proxy(type, relay.port, username: 'me', credentialId: bad.id),
          ),
          ScriptedInteraction(),
        ),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
      );
    });
  }

  test('through a jump host: only the first hop uses the proxy', () async {
    final relay = await TestSocks5Proxy.start();
    addTearDown(relay.close);
    final hop = target(via: proxy(ProxyType.socks5, relay.port)).copyWith(profileId: () => null, label: 'jump');
    final conn = await connector().connect(target().copyWith(jumpChain: [hop]), ScriptedInteraction());
    expect((await conn.run('echo ok')).trim(), 'ok');
    expect(relay.requests, hasLength(1));
    await conn.close();
  });

  test('a stopped proxy fails the connection instead of going direct', () async {
    final relay = await TestSocks5Proxy.start();
    final port = relay.port;
    await relay.close();
    var direct = 0;
    await expectLater(
      connector(
        direct: (h, p, t) {
          direct++;
          throw StateError('went direct');
        },
      ).connect(target(via: proxy(ProxyType.socks5, port)), ScriptedInteraction()),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('Could not reach the proxy'))),
    );
    expect(direct, 0);
  });

  test('an SFTP transfer of 50 MB through the proxy arrives whole', () async {
    final relay = await TestHttpConnectProxy.start();
    addTearDown(relay.close);
    final conn = await connector().connect(target(via: proxy(ProxyType.http, relay.port)), ScriptedInteraction());
    final sftp = await conn.sftp();
    final data = Uint8List(50 * 1024 * 1024);
    for (var i = 0; i < data.length; i++) {
      data[i] = (i * 31) & 0xff;
    }
    final path = p.join(sshd.dir.path, 'big.bin');
    final file = await sftp.open(path, mode: SftpFileOpenModeHelper.create);
    await file.writeBytes(data);
    await file.close();
    expect(File(path).lengthSync(), data.length);
    final back = await sftp.open(path);
    final read = await back.readBytes();
    await back.close();
    expect(read.length, data.length);
    expect(read.sublist(data.length - 16), data.sublist(data.length - 16));
    await conn.close();
  }, timeout: const Timeout(Duration(minutes: 3)));
}

/// Open modes for a new file.
class SftpFileOpenModeHelper {
  static final create = SftpFileOpenMode.create | SftpFileOpenMode.write | SftpFileOpenMode.truncate;
}
