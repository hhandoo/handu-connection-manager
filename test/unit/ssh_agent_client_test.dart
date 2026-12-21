import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/features/ssh/ssh_agent_client.dart';
import 'package:path/path.dart' as p;

import '../support/fake_agent.dart';
import '../support/ssh_certs.dart';

void main() {
  // On Windows the agent is a named pipe.
  final skip = Platform.isWindows ? 'Unix sockets' : null;

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('agent-'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Plain words and a way forward, never Dart's own exception text.
  final explained = isA<AppException>()
      .having((e) => e.kind, 'kind', FailureKind.authentication)
      .having((e) => e.message, 'message', startsWith('Could not talk to the SSH agent'))
      .having(
        (e) => e.message,
        'message',
        allOf(isNot(contains('Exception')), isNot(contains('Bad state')), isNot(contains('OS Error'))),
      )
      .having((e) => e.hint, 'hint', allOf(isNotNull, contains('ssh-add')));

  test('an agent socket that is not there is explained', () async {
    final client = SshAgentClient(socketPath: p.join(dir.path, 'missing.sock'));
    await expectLater(client.identities(), throwsA(explained));
  }, skip: skip);

  test('an agent that hangs up without answering is explained', () async {
    final path = p.join(dir.path, 'agent.sock');
    final server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
    addTearDown(server.close);
    // Reads the request, then closes: the client sees an empty reply.
    server.listen((s) => s.listen((_) => s.destroy()));
    await expectLater(SshAgentClient(socketPath: path).identities(), throwsA(explained));
  }, skip: skip);

  group('through an in-memory agent', () {
    final noKeygen = CertFixtures.available ? null : 'needs ssh-keygen';
    late CertFixtures f;
    late Uint8List rsa;
    late Uint8List rsaCert;
    late Uint8List ed;
    late Uint8List edCert;
    late String rsaFingerprint;
    final sk = FakeAgent.blob('sk-ssh-ed25519@openssh.com', seed: 7);

    Uint8List blobOf(String line) => base64.decode(line.split(' ')[1]);

    setUpAll(() async {
      if (noKeygen != null) return;
      f = await CertFixtures.create();
      await f.key('ca');
      await f.key('rsa', type: 'rsa', bits: 2048);
      await f.key('ed');
      rsa = blobOf(await f.publicKey('rsa'));
      rsaCert = blobOf(await f.sign('rsa', ca: 'ca'));
      ed = blobOf(await f.publicKey('ed'));
      edCert = blobOf(await f.sign('ed', ca: 'ca'));
      rsaFingerprint = await f.fingerprint('rsa');
    });
    tearDownAll(() async {
      if (noKeygen == null) await f.dispose();
    });

    FakeAgent agentWith() => FakeAgent([(ed, 'ed key'), (rsa, 'rsa key'), (rsaCert, 'rsa cert'), (edCert, 'ed cert')]);

    test('RSA keys and RSA certificates sign with SHA-2, never SHA-1', () async {
      final agent = agentWith();
      final client = SshAgentClient(transport: agent.transport);
      final ids = await client.identities();
      final byType = {for (final i in ids) i.comment: i.type};
      expect(byType['rsa key'], 'rsa-sha2-256');
      expect(byType['rsa cert'], 'rsa-sha2-256-cert-v01@openssh.com');
      expect(byType['ed key'], 'ssh-ed25519');
      expect(byType['ed cert'], 'ssh-ed25519-cert-v01@openssh.com');

      for (final id in ids) {
        await id.sign(Uint8List.fromList([1, 2, 3]));
      }
      // SSH_AGENT_RSA_SHA2_256 for both RSA entries, no flags for ed25519.
      expect(agent.signFlags..sort(), [0, 0, 2, 2]);

      final sha512 = SshAgentClient(transport: agent.transport);
      final strong = await sha512.identities(rsaHash: AgentRsaHash.sha512);
      expect(strong.map((i) => i.type), containsAll(['rsa-sha2-512', 'rsa-sha2-512-cert-v01@openssh.com']));
      agent.signFlags.clear();
      await strong.firstWhere((i) => i.comment == 'rsa cert').sign(Uint8List(1));
      expect(agent.signFlags, [4]);
    }, skip: noKeygen);

    test('certificates are offered first', () async {
      final ids = await SshAgentClient(transport: agentWith().transport).identities();
      expect(ids.map((i) => i.comment), ['rsa cert', 'ed cert', 'ed key', 'rsa key']);
    }, skip: noKeygen);

    test('a fingerprint keeps that key and its certificate only', () async {
      final client = SshAgentClient(transport: agentWith().transport);
      final ids = await client.identities(fingerprint: rsaFingerprint);
      expect(ids.map((i) => i.comment), ['rsa cert', 'rsa key']);
      final keys = await client.keys();
      expect(keys.firstWhere((k) => k.comment == 'rsa cert').fingerprint, rsaFingerprint);
      expect(keys.firstWhere((k) => k.comment == 'rsa cert').isCertificate, isTrue);

      await expectLater(
        client.identities(fingerprint: 'SHA256:not-in-the-agent'),
        throwsA(
          isA<AppException>()
              .having((e) => e.kind, 'kind', FailureKind.authentication)
              .having((e) => e.message, 'message', contains('does not hold')),
        ),
      );
    }, skip: noKeygen);

    test('aroundSign wraps each signature and sees the key', () async {
      final agent = FakeAgent([(sk, 'yubikey'), (ed, 'ed key')]);
      final client = SshAgentClient(transport: agent.transport);
      final seen = <String>[];
      final ids = await client.identities(
        aroundSign: (key, sign) async {
          seen.add('${key.comment}:${key.isSecurityKey}');
          return sign();
        },
      );
      for (final id in ids) {
        await id.sign(Uint8List(1));
      }
      expect(seen, ['yubikey:true', 'ed key:false']);
      expect(agent.signFlags, [0, 0]);
    }, skip: noKeygen);

    test('a refused signature is explained', () async {
      final agent = FakeAgent([(sk, 'yubikey')])..refuseSigning = true;
      final ids = await SshAgentClient(transport: agent.transport).identities();
      await expectLater(
        Future.sync(() => ids.single.sign(Uint8List(1))),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('declined to sign'))),
      );
    });

    test('forwardRaw passes a request through unchanged', () async {
      final agent = FakeAgent([(sk, 'yubikey')]);
      final client = SshAgentClient(transport: agent.transport);
      final reply = await client.forwardRaw(Uint8List.fromList([11]));
      expect(reply.first, 12);
      expect(agent.requests.single, [11]);
    });

    test('serialised requests run one at a time, each with its own timeout', () async {
      final agent = FakeAgent([(sk, 'yubikey')])..delay = const Duration(milliseconds: 40);
      final client = SshAgentClient(transport: agent.transport, serialise: true);
      final replies = await Future.wait([
        client.forwardRaw(FakeAgent.signRequest(sk)),
        client.forwardRaw(FakeAgent.signRequest(sk)),
        client.forwardRaw(Uint8List.fromList([11])),
      ]);
      expect(replies.map((r) => r.first), [14, 14, 12]);
      expect(agent.maxInFlight, 1);

      final concurrent = FakeAgent([(sk, 'yubikey')])..delay = const Duration(milliseconds: 40);
      final unix = SshAgentClient(transport: concurrent.transport, serialise: false);
      await Future.wait([
        unix.forwardRaw(Uint8List.fromList([11])),
        unix.forwardRaw(Uint8List.fromList([11])),
      ]);
      expect(concurrent.maxInFlight, 2, reason: 'a Unix socket per request needs no queue');

      // A request that hangs times out, and the next one still gets through.
      final slow = FakeAgent([(sk, 'yubikey')])..delay = const Duration(milliseconds: 300);
      final timed = SshAgentClient(
        transport: slow.transport,
        serialise: true,
        requestTimeout: const Duration(milliseconds: 100),
      );
      final first = timed.forwardRaw(Uint8List.fromList([11]));
      final second = timed.forwardRaw(Uint8List.fromList([11]));
      await expectLater(first, throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)));
      await expectLater(second, throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)));
      slow.delay = Duration.zero;
      expect((await timed.forwardRaw(Uint8List.fromList([11]))).first, 12);
    });
  });
}
