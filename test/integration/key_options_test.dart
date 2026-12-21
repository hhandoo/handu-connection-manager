@Tags(['integration'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_agent_client.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/fake_agent.dart';
import '../support/ssh_certs.dart';
import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Saved keys with user certificates, and security keys used through the
/// agent, against a real OpenSSH server that trusts a test CA and has no
/// authorized keys for the certified keys.
void main() {
  if (!TestSshd.available || !CertFixtures.available) {
    test('key option integration tests', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late CertFixtures certs;
  late TestEnv env;

  setUpAll(() async {
    certs = await CertFixtures.create();
    await certs.key('ca');
    sshd = await TestSshd.start(extraConfig: ['TrustedUserCAKeys ${certs.path('ca.pub')}']);
  });

  tearDownAll(() async {
    await sshd.dispose();
    await certs.dispose();
  });

  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  SshTarget target(String keyId, {Duration timeout = const Duration(seconds: 10)}) => SshTarget(
    profileId: 'p',
    label: 'test',
    host: '127.0.0.1',
    port: sshd.port,
    username: sshd.user,
    authMethod: AuthMethod.publicKey,
    keyId: keyId,
    connectTimeout: timeout,
    keepAlive: null,
  );

  Future<SshKeyMetadata> savedKey(String name, {String type = 'ed25519', int? bits}) async {
    final pem = await certs.key(name, type: type, bits: bits);
    return env.vault.importKey(label: name, privatePem: pem);
  }

  Future<List<ActivityEvent>> skipped() async =>
      (await env.activity.query(const ActivityFilter())).where((e) => e.action == 'certificate_skipped').toList();

  for (final (type, bits, logged) in [('ed25519', null, 'ED25519-CERT'), ('rsa', 2048, 'RSA-CERT')]) {
    test('a $type key logs in with its stored certificate only', () async {
      final name = '${type}_${DateTime.now().microsecondsSinceEpoch}';
      var key = await savedKey(name, type: type, bits: bits);
      final line = await certs.sign(name, ca: 'ca', principals: [sshd.user], serial: 42);
      key = await env.vault.setCertificate(key, certificate: line);
      final conn = await env.connector.connect(target(key.id), ScriptedInteraction());
      expect(conn.isConnected, isTrue);
      expect(sshd.log, contains(logged));
      await conn.close();
      // The activity log names the serial and CA, never the key id inside.
      final events = await env.activity.query(const ActivityFilter());
      expect(events.map((e) => '${e.summary} ${e.details}').join(), isNot(contains('test-id')));
    });
  }

  test('a certificate file is read again at every connection; an expired one is skipped and logged', () async {
    final name = 'file_${DateTime.now().microsecondsSinceEpoch}';
    var key = await savedKey(name);
    await certs.sign(name, ca: 'ca', principals: [sshd.user]);
    final file = certs.path('$name-cert.pub');
    key = await env.vault.setCertificate(key, certificatePath: file);
    final conn = await env.connector.connect(target(key.id), ScriptedInteraction());
    expect(conn.isConnected, isTrue);
    await conn.close();

    // Renewed outside the app with an expired one: skipped, and the plain
    // key is not authorized, so the login fails.
    await certs.sign(name, ca: 'ca', principals: [sshd.user], validity: '20200101:20200102', serial: 7);
    await expectLater(
      env.connector.connect(target(key.id), ScriptedInteraction()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
    );
    final events = await skipped();
    expect(events, hasLength(1));
    expect(events.single.summary, contains('expired'));
    expect('${events.single.details['serial']}', '7');
    expect(events.single.details['ca'], startsWith('SHA256:'));

    // An expired certificate falls back to the key itself when that works.
    await File(sshd.authorizedKeys).writeAsString(await certs.publicKey(name), mode: FileMode.append);
    final fallback = await env.connector.connect(target(key.id), ScriptedInteraction());
    expect(fallback.isConnected, isTrue);
    await fallback.close();
  });

  test('a certificate for another principal does not log in', () async {
    final name = 'principal_${DateTime.now().microsecondsSinceEpoch}';
    var key = await savedKey(name);
    final line = await certs.sign(name, ca: 'ca', principals: ['somebody-else']);
    key = await env.vault.setCertificate(key, certificate: line);
    await expectLater(
      env.connector.connect(target(key.id), ScriptedInteraction()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
    );
  });

  test("attaching another key's certificate is refused", () async {
    final a = await savedKey('a_${DateTime.now().microsecondsSinceEpoch}');
    final bName = 'b_${DateTime.now().microsecondsSinceEpoch}';
    await savedKey(bName);
    final line = await certs.sign(bName, ca: 'ca', principals: [sshd.user]);
    await expectLater(env.vault.setCertificate(a, certificate: line), throwsA(isA<AppException>()));
    expect((await env.keys.getById(a.id))!.certificate, isNull);
  });

  group('security keys through the agent', () {
    final blob = FakeAgent.securityKeyBlob(seed: 5);
    late SshKeyMetadata key;

    setUp(() async {
      key = await env.vault.importSecurityKey(
        label: 'yubikey',
        text: 'sk-ssh-ed25519@openssh.com ${base64Of(blob)} me@laptop',
      );
    });

    SshConnector connector(SshAgentClient agent) =>
        SshConnector(vault: env.vault, verifier: env.verifier, history: env.history, keys: env.keys, agent: agent);

    test('nothing private is stored, and deleting it leaves the store alone', () async {
      expect(key.source, SshKeySource.securityKey);
      expect(env.secrets.debugValues, isEmpty);
      await env.vault.deleteKey(key.id);
      expect(await env.keys.getById(key.id), isNull);
    });

    test(
      'with no agent the message says so',
      skip: SshAgentClient().isConfigured ? 'an agent is running' : null,
      () async {
        await expectLater(
          connector(SshAgentClient(socketPath: null)).connect(target(key.id), ScriptedInteraction()),
          throwsA(isA<AppException>().having((e) => e.message, 'message', contains('no agent is available'))),
        );
      },
    );

    test('a key the agent does not hold is named', () async {
      final agent = FakeAgent([(FakeAgent.blob('ssh-ed25519'), 'other')]);
      await expectLater(
        connector(SshAgentClient(transport: agent.transport)).connect(target(key.id), ScriptedInteraction()),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('not loaded in the SSH agent'))),
      );
    });

    test('waiting for the touch shows the notice and does not count against the timeout', () async {
      final agent = FakeAgent([(blob, 'yubikey')])..refuseSigning = true;
      final ui = ScriptedInteraction();
      final slow = SshAgentClient(
        transport: (framed) async {
          if (framed[4] == 13) await Future<void>.delayed(const Duration(milliseconds: 1500));
          return agent.transport(framed);
        },
      );
      // sshd only asks for a signature for a key it accepts, so the fake
      // key is authorized; the agent then refuses (not touched).
      await File(sshd.authorizedKeys)
          .writeAsString('\nsk-ssh-ed25519@openssh.com ${base64Of(blob)}\n', mode: FileMode.append);
      await expectLater(
        connector(slow).connect(target(key.id, timeout: const Duration(seconds: 1)), ui),
        throwsA(
          isA<AppException>()
              .having((e) => e.kind, 'kind', FailureKind.authentication)
              .having((e) => e.message, 'message', contains('security key did not sign')),
        ),
      );
      expect(ui.securityKeyRequests.single.server, 'test');
      expect(ui.securityKeyDismissals, 1);
    });
  });
}

String base64Of(List<int> bytes) => base64.encode(bytes);
