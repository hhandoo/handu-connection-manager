import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/known_hosts.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';

import '../support/test_env.dart';

void main() {
  late TestEnv env;
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  final at = DateTime(2026);
  KnownHost entry(String id, String pattern, String fp, {String type = 'ssh-ed25519'}) => KnownHost(
    id: id,
    hostPattern: pattern,
    keyType: type,
    fingerprint: fp,
    source: KnownHostSource.imported,
    createdAt: at,
  );

  Future<(bool, String?)> verify(
    ScriptedInteraction ui, {
    String host = 'h.example',
    int port = 22,
    String algorithm = 'ssh-ed25519',
    String fp = 'SHA256:NEW',
  }) async {
    final (ok, why) = await env.verifier.verify(
      host: host,
      port: port,
      algorithm: algorithm,
      fingerprint: fp,
      interaction: ui,
    );
    return (ok, why?.message);
  }

  Future<HostKeyStatus> statusOf(String host, String fp, {String algorithm = 'ssh-ed25519'}) async =>
      KnownHostsMatcher.check(await env.knownHosts.getAll(), host, 22, algorithm, fp).status;

  group('replacing a changed key', () {
    test('deletes entries for this host alone and keeps shared ones for the other hosts', () async {
      await env.knownHosts.addAll([
        entry('exact', 'H.example', 'SHA256:OLD'),
        entry('list', 'h.example,other.example', 'SHA256:OLD'),
        entry('wild', '*.example', 'SHA256:WILD'),
        entry('other-type', 'h.example', 'SHA256:RSA', type: 'ssh-rsa'),
      ]);
      final ui = ScriptedInteraction(hostKey: HostKeyDecision.trust);
      final (ok, _) = await verify(ui);
      expect(ok, isTrue);
      expect(ui.hostKeyRequests.single.status, HostKeyStatus.changed);

      final byId = {for (final e in await env.knownHosts.getAll()) e.id: e};
      expect(byId.containsKey('exact'), isFalse);
      expect(byId['list']!.hostPattern, 'h.example,other.example,!h.example');
      expect(byId['wild']!.hostPattern, '*.example,!h.example');
      expect(byId['wild']!.source, KnownHostSource.imported);
      expect(byId['other-type']!.hostPattern, 'h.example', reason: 'keys of other types are not touched');

      // The new key is trusted for this host, the old ones no longer are...
      expect(await statusOf('h.example', 'SHA256:NEW'), HostKeyStatus.trusted);
      expect(await statusOf('h.example', 'SHA256:OLD'), HostKeyStatus.changed);
      expect(await statusOf('h.example', 'SHA256:WILD'), HostKeyStatus.changed);
      // ...but other hosts keep the trust they had.
      expect(await statusOf('other.example', 'SHA256:OLD'), HostKeyStatus.trusted);
      expect(await statusOf('x.example', 'SHA256:WILD'), HostKeyStatus.trusted);
    });

    test('a non-standard port is excluded in its bracketed form', () async {
      await env.knownHosts.add(entry('wild', '*', 'SHA256:OLD'));
      final ui = ScriptedInteraction(hostKey: HostKeyDecision.trust);
      expect((await verify(ui, port: 2222)).$1, isTrue);
      final all = await env.knownHosts.getAll();
      expect(all.firstWhere((e) => e.id == 'wild').hostPattern, '*,![h.example]:2222');
      expect(
        KnownHostsMatcher.check(all, 'h.example', 2222, 'ssh-ed25519', 'SHA256:NEW').status,
        HostKeyStatus.trusted,
      );
      expect(KnownHostsMatcher.check(all, 'h.example', 22, 'ssh-ed25519', 'SHA256:OLD').status, HostKeyStatus.trusted);
    });
  });

  group('strict policy', () {
    setUp(() => env.policy = HostKeyPolicy.strict);

    test('rejects a changed key without offering to replace it', () async {
      await env.knownHosts.add(entry('old', 'h.example', 'SHA256:OLD'));
      final ui = ScriptedInteraction(hostKey: HostKeyDecision.trust);
      final (ok, why) = await verify(ui);
      expect(ok, isFalse);
      expect(ui.hostKeyRequests, isEmpty);
      expect(why, allOf(contains('changed'), contains('Known Hosts page')));
      expect((await env.knownHosts.getAll()).single.fingerprint, 'SHA256:OLD');
    });

    test('rejects a key of a type not trusted before', () async {
      await env.knownHosts.add(entry('old', 'h.example', 'SHA256:OLD', type: 'ecdsa-sha2-nistp256'));
      final ui = ScriptedInteraction(hostKey: HostKeyDecision.trust);
      final (ok, why) = await verify(ui);
      expect(ok, isFalse);
      expect(ui.hostKeyRequests, isEmpty);
      expect(why, contains('strict'));
      expect(await env.knownHosts.getAll(), hasLength(1));
    });
  });

  test('a key of a new type is prompted for as such and trusting it keeps the others', () async {
    await env.knownHosts.add(entry('old', 'h.example', 'SHA256:ECDSA', type: 'ecdsa-sha2-nistp256'));
    final ui = ScriptedInteraction(hostKey: HostKeyDecision.trust);
    expect((await verify(ui)).$1, isTrue);
    final request = ui.hostKeyRequests.single;
    expect(request.status, HostKeyStatus.newKeyType);
    expect(request.previous.single.fingerprint, 'SHA256:ECDSA');
    expect(
      (await env.knownHosts.getAll()).map((e) => e.keyType),
      unorderedEquals(['ecdsa-sha2-nistp256', 'ssh-ed25519']),
    );
    expect(await env.verifier.trustedKeyTypes('h.example', 22), {'ecdsa-sha2-nistp256', 'ssh-ed25519'});
  });

  test('a host name with pattern characters is never trusted or stored', () async {
    for (final host in ['*,x.attacker.tld', 'a b', '[h.example]:2222', '!x']) {
      final ui = ScriptedInteraction(hostKey: HostKeyDecision.trust);
      final (ok, why) = await verify(ui, host: host);
      expect(ok, isFalse, reason: host);
      expect(ui.hostKeyRequests, isEmpty, reason: host);
      expect(why, contains('cannot have'), reason: host);
    }
    expect(await env.knownHosts.getAll(), isEmpty);
  });

  test('host key algorithms: trusted types first, then the defaults', () {
    final defaults = const SSHAlgorithms().hostkey;
    expect(SshConnector.hostKeyPreference(const {}), defaults);
    expect(SshConnector.hostKeyPreference(const {'ecdsa-sha2-nistp256'}), [
      SSHHostkeyType.ecdsa256,
      ...defaults.where((t) => t != SSHHostkeyType.ecdsa256),
    ]);
    final rsa = SshConnector.hostKeyPreference(const {'ssh-rsa'});
    expect(rsa.take(2), [SSHHostkeyType.rsaSha512, SSHHostkeyType.rsaSha256]);
    expect(rsa.toSet(), defaults.toSet(), reason: 'nothing is added or dropped');
    expect(SshConnector.hostKeyPreference(const {'ssh-ed25519', 'ecdsa-sha2-nistp384'}).take(2), [
      SSHHostkeyType.ed25519,
      SSHHostkeyType.ecdsa384,
    ]);
  });

  test('ciphers: off Windows, AES-CTR comes before the slow Dart AES-GCM; nothing is added or dropped', () {
    expect(SshConnector.cipherPreference(windows: true), isNull, reason: 'Windows keeps the default, with GCM first');
    final offered = SshConnector.cipherPreference(windows: false)!;
    expect(offered.first, SSHCipherType.chacha20poly1305);
    expect(offered.indexOf(SSHCipherType.aes128ctr), lessThan(offered.indexOf(SSHCipherType.aes256gcm)));
    expect(offered.toSet(), const SSHAlgorithms().cipher.toSet());
    expect(offered, hasLength(offered.toSet().length));
  });
}
