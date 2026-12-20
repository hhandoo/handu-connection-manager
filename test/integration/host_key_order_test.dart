@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/known_hosts.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// A server with an Ed25519 and an ECDSA host key, trusted only with the
/// ECDSA one: the client must ask for ECDSA first (as OpenSSH does), or a
/// man-in-the-middle with a fresh Ed25519 key would get a routine prompt.
void main() {
  if (!TestSshd.available) {
    test('host key order', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late Directory keysDir;
  late String ecdsaKey;
  late TestSshd sshd;
  late TestEnv env;
  late String keyId;

  setUpAll(() async {
    keysDir = await Directory.systemTemp.createTemp('hostkey-order-');
    ecdsaKey = p.join(keysDir.path, 'host_ecdsa');
    final r = await Process.run('ssh-keygen', ['-q', '-t', 'ecdsa', '-b', '256', '-N', '', '-f', ecdsaKey]);
    if (r.exitCode != 0) throw StateError('ssh-keygen failed: ${r.stderr}');
    sshd = await TestSshd.start(extraConfig: ['HostKey $ecdsaKey']);
  });

  tearDownAll(() async {
    await sshd.dispose();
    await keysDir.delete(recursive: true);
  });

  setUp(() async {
    env = TestEnv();
    final pem = await sshd.createClientKey('client_${DateTime.now().microsecondsSinceEpoch}');
    keyId = (await env.vault.importKey(label: 'test key', privatePem: pem)).id;
  });

  tearDown(() => env.dispose());

  Future<String> fingerprint(String publicKey) async {
    final r = await Process.run('ssh-keygen', ['-l', '-E', 'sha256', '-f', publicKey]);
    return (r.stdout as String).split(' ')[1];
  }

  SshTarget target() => SshTarget(
    label: 'test',
    host: '127.0.0.1',
    port: sshd.port,
    username: sshd.user,
    authMethod: AuthMethod.publicKey,
    keyId: keyId,
    connectTimeout: const Duration(seconds: 10),
    keepAlive: null,
  );

  Future<void> trust(String keyType, String fp) => env.knownHosts.add(
    KnownHost(
      id: keyType,
      hostPattern: '[127.0.0.1]:${sshd.port}',
      keyType: keyType,
      fingerprint: fp,
      createdAt: DateTime.now(),
    ),
  );

  test('a trusted ECDSA key is asked for first and connects without a prompt', () async {
    await trust('ecdsa-sha2-nistp256', await fingerprint('$ecdsaKey.pub'));
    final ui = ScriptedInteraction(hostKey: HostKeyDecision.reject);
    final conn = await env.connector.connect(target(), ui);
    expect(conn.isConnected, isTrue);
    expect(ui.hostKeyRequests, isEmpty, reason: 'the server presented the trusted ECDSA key, not its Ed25519 one');
    await conn.close();
  });

  test('without a trusted type to offer, the new key type is reported as such', () async {
    // The server has no RSA key, so it presents its Ed25519 one.
    await trust('ssh-rsa', 'SHA256:not-this-server');
    final ui = ScriptedInteraction(hostKey: HostKeyDecision.reject);
    await expectLater(
      env.connector.connect(target(), ui),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.hostKeyRejected)),
    );
    expect(ui.hostKeyRequests.single.status, HostKeyStatus.newKeyType);
    expect(ui.hostKeyRequests.single.keyType, 'ssh-ed25519');
    expect(ui.hostKeyRequests.single.fingerprint, await sshd.hostFingerprint());
  });
}
