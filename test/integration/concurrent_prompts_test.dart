@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Restoring the workspace connects to several servers at once. A secret
/// they share, or a host key they meet together, is asked for once: the
/// others wait for that answer instead of each asking again.
void main() {
  if (!TestSshd.available) {
    test('concurrent prompts', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;

  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() async => sshd.dispose());
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  SshTarget target(String label, String keyId) => SshTarget(
    label: label,
    host: '127.0.0.1',
    port: sshd.port,
    username: sshd.user,
    authMethod: AuthMethod.publicKey,
    keyId: keyId,
    connectTimeout: const Duration(seconds: 15),
    keepAlive: null,
  );

  Future<List<SshConnection>> connectAll(List<SshTarget> targets, ScriptedInteraction ui) async {
    final conns = await Future.wait([for (final t in targets) env.connector.connect(t, ui)]);
    for (final c in conns) {
      addTearDown(c.close);
    }
    return conns;
  }

  test('a key several connections share is unlocked with one passphrase prompt', () async {
    final pem = await sshd.createClientKey(
      'shared_${DateTime.now().microsecondsSinceEpoch}',
      passphrase: 'correct horse',
    );
    final key = await env.vault.importKey(label: 'shared', privatePem: pem, passphrase: 'correct horse');
    await env.knownHosts.add(
      KnownHost(
        id: 'k',
        hostPattern: '[127.0.0.1]:${sshd.port}',
        keyType: 'ssh-ed25519',
        fingerprint: await sshd.hostFingerprint(),
        createdAt: DateTime.now(),
      ),
    );
    final ui = _Slow(passphrases: ['correct horse', 'correct horse', 'correct horse', 'correct horse']);
    final conns = await connectAll([for (var i = 0; i < 4; i++) target('server $i', key.id)], ui);
    expect(conns.every((c) => c.isConnected), isTrue);
    expect(ui.passphraseRequests, 1);
  });

  test('a new host key met by several connections at once is asked about once, and stored once', () async {
    final pem = await sshd.createClientKey('plain_${DateTime.now().microsecondsSinceEpoch}');
    final key = await env.vault.importKey(label: 'plain', privatePem: pem);
    final ui = _Slow();
    final conns = await connectAll([for (var i = 0; i < 3; i++) target('server $i', key.id)], ui);
    expect(conns.every((c) => c.isConnected), isTrue);
    expect(ui.hostKeyRequests, hasLength(1));
    expect(await env.knownHosts.getAll(), hasLength(1));
  });
}

/// Answers as a person would: after a moment.
class _Slow extends ScriptedInteraction {
  _Slow({super.passphrases});

  static const _thinking = Duration(milliseconds: 400);

  @override
  Future<HostKeyDecision> confirmHostKey(HostKeyPromptRequest request) async {
    final answer = await super.confirmHostKey(request);
    await Future<void>.delayed(_thinking);
    return answer;
  }

  @override
  Future<SecretAnswer?> requestPassphrase(String keyLabel, {bool retry = false}) async {
    final answer = await super.requestPassphrase(keyLabel, retry: retry);
    await Future<void>.delayed(_thinking);
    return answer;
  }
}
