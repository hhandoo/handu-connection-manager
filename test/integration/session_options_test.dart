@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/ssh/connection_manager.dart';
import 'package:handu_link/features/ssh/proxy_connector.dart';
import 'package:handu_link/features/ssh/session_setup_notice.dart';
import 'package:handu_link/features/ssh/ssh_agent_client.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/ssh_certs.dart';
import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Connects straight to the server, recording what it was asked: stands in
/// for a SOCKS or HTTP proxy, which this layer only hands the first hop to.
class _RecordingProxy implements ProxyConnector {
  final calls = <(String proxyId, String host, int port, String? password)>[];

  @override
  Future<SSHSocket> connect({
    required NetworkProxy proxy,
    required String host,
    required int port,
    required Duration timeout,
    String? password,
  }) {
    calls.add((proxy.id, host, port, password));
    return SSHSocket.connect(host, port, timeout: timeout);
  }
}

/// A running ssh-agent with keys added from files.
class _Agent {
  _Agent._(this.socket, this._process);
  final String socket;
  final Process _process;

  static Future<_Agent> start(String dir) async {
    final socket = p.join(dir, 'agent-${DateTime.now().microsecondsSinceEpoch}.sock');
    final process = await Process.start('ssh-agent', ['-D', '-a', socket]);
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (FileSystemEntity.typeSync(socket) == FileSystemEntityType.notFound) {
      if (DateTime.now().isAfter(deadline)) throw TimeoutException('ssh-agent did not start');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return _Agent._(socket, process);
  }

  Future<ProcessResult> sshAdd(List<String> args) =>
      Process.run('ssh-add', args, environment: {'SSH_AUTH_SOCK': socket});

  Future<void> stop() async {
    _process.kill();
    await _process.exitCode;
  }
}

/// Runs [command] in an interactive shell and returns what it printed.
Future<String> _inShell(SshConnection conn, String command, {void Function(SessionSetupNotice)? onNotice}) async {
  final shell = await conn.openShell(columns: 200, rows: 50, onNotice: onNotice);
  final out = StringBuffer();
  final sub = shell.stdout.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true)).listen(out.write);
  shell.write(Uint8List.fromList(utf8.encode('$command; exit\n')));
  await shell.done.timeout(const Duration(seconds: 20));
  await sub.cancel();
  return out.toString();
}

/// Session options and routes against a real OpenSSH server: environment
/// variables, agent forwarding, agent certificates and keys, and the proxy
/// hook for the first hop.
void main() {
  if (!TestSshd.available || !CertFixtures.available) {
    test('session option integration tests', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestSshd strict;
  late CertFixtures certs;
  late TestEnv env;
  late _Agent agent;
  late String keyName;

  setUpAll(() async {
    certs = await CertFixtures.create();
    await certs.key('ca');
    sshd = await TestSshd.start(
      extraConfig: ['AcceptEnv HANDU_*', 'AllowAgentForwarding yes', 'TrustedUserCAKeys ${certs.path('ca.pub')}'],
    );
    strict = await TestSshd.start(extraConfig: ['AllowAgentForwarding no']);
  });

  tearDownAll(() async {
    await sshd.dispose();
    await strict.dispose();
    await certs.dispose();
  });

  setUp(() async {
    env = TestEnv();
    keyName = 'agent_${DateTime.now().microsecondsSinceEpoch}';
    await sshd.createClientKey(keyName);
    await File(sshd.authorizedKeys).copy(strict.authorizedKeys);
    agent = await _Agent.start(sshd.dir.path);
    final add = await agent.sshAdd([p.join(sshd.dir.path, keyName)]);
    expect(add.exitCode, 0, reason: '${add.stderr}');
  });

  tearDown(() async {
    await env.manager.disconnectAll();
    await agent.stop();
    await env.dispose();
  });

  SshConnector connector({SshAgentClient? agentClient, ProxyConnector? proxy}) => SshConnector(
    vault: env.vault,
    verifier: env.verifier,
    history: env.history,
    keys: env.keys,
    agent: agentClient ?? SshAgentClient(socketPath: agent.socket),
    proxyConnector: proxy,
  );

  SshTarget target(
    TestSshd server, {
    AgentForwarding forwarding = AgentForwarding.off,
    List<SshEnvVar> envVars = const [],
    String? agentKey,
    Duration timeout = const Duration(seconds: 10),
  }) => SshTarget(
    profileId: 'p',
    label: 'test',
    host: '127.0.0.1',
    port: server.port,
    username: server.user,
    authMethod: AuthMethod.agent,
    connectTimeout: timeout,
    keepAlive: null,
    agentForwarding: forwarding,
    envVars: envVars,
    agentKeyFingerprint: agentKey,
  );

  test('environment variables reach the shell; a refused one is reported and the shell stays', () async {
    final scope = SecretScope.connection('p');
    final saved = await env.vault.saveEnvVars(scope, [
      const ConnectionEnvVar(id: 'plain', name: 'HANDU_PLAIN', value: 'hello world'),
      const ConnectionEnvVar(id: 'secret', name: 'HANDU_SECRET', value: 's3cret', secret: true),
      const ConnectionEnvVar(id: 'other', name: 'NOT_ACCEPTED', value: 'x'),
    ]);
    expect(saved[1].value, '', reason: 'the secret lives in the store');
    final conn = await connector().connect(
      target(sshd, envVars: [for (final v in saved) SshEnvVar(v, scope)]),
      ScriptedInteraction(),
    );
    final notices = <SessionSetupNotice>[];
    final out = await _inShell(
      conn,
      r'''printf 'R:%s:%s:%s:R\n' "$HANDU_PLAIN" "$HANDU_SECRET" "${NOT_ACCEPTED:-unset}"''',
      onNotice: notices.add,
    );
    expect(out, contains('R:hello world:s3cret:unset:R'));
    expect(notices, [const SessionSetupNotice(SessionNoticeKind.environment, subject: 'NOT_ACCEPTED')]);

    // The app's own commands get no variables.
    expect((await conn.run(r'echo "[${HANDU_PLAIN:-none}]"')).trim(), '[none]');
    await conn.close();
  });

  test('agent forwarding lets the server use the key but not change the agent', () async {
    final conn = await connector().connect(target(sshd, forwarding: AgentForwarding.on), ScriptedInteraction());
    final out = await _inShell(conn, 'ssh-add -l; echo "LIST=\$?"; ssh-add -D; echo "DELETE=\$?"');
    final fingerprint = (await agent.sshAdd(['-l'])).stdout.toString().split(' ')[1];
    expect(out, contains(fingerprint));
    expect(out, contains('LIST=0'));
    expect(out, isNot(contains('DELETE=0')));
    // The local agent still has the key.
    expect((await agent.sshAdd(['-l'])).stdout, contains(fingerprint));

    // A connection without forwarding gives the server no agent.
    final plain = await connector().connect(target(sshd), ScriptedInteraction());
    expect(await _inShell(plain, 'ssh-add -l; echo "LIST=\$?"'), contains('LIST=2'));
    await conn.close();
    await plain.close();
  });

  test('ask mode asks before the server signs, and a denial reaches the server as a failure', () async {
    final ui = ScriptedInteraction()..agentUse = AgentUseDecision.deny;
    final conn = await connector().connect(target(sshd, forwarding: AgentForwarding.ask), ui);
    // Listing is not asked about; signing (ssh-keygen -Y sign) is.
    final pub = p.join(sshd.dir.path, '$keyName.pub');
    final out = await _inShell(
      conn,
      'ssh-add -l >/dev/null; echo "LIST=\$?"; echo data | ssh-keygen -Y sign -n test -f $pub >/dev/null 2>&1; echo "SIGN=\$?"',
    );
    expect(out, contains('LIST=0'));
    expect(out, isNot(contains('SIGN=0')));
    expect(ui.agentUseRequests, isNotEmpty);
    expect(ui.agentUseRequests.first.server, 'test');

    ui.agentUse = AgentUseDecision.allowOnce;
    final allowed = await _inShell(
      conn,
      'echo data | ssh-keygen -Y sign -n test -f $pub >/dev/null 2>&1; echo "SIGN=\$?"',
    );
    expect(allowed, contains('SIGN=0'));
    await conn.close();
  });

  test('a server that refuses agent forwarding still opens the shell, with a notice', () async {
    final conn = await connector().connect(target(strict, forwarding: AgentForwarding.on), ScriptedInteraction());
    final notices = <SessionSetupNotice>[];
    final out = await _inShell(conn, 'echo "SHELL=ok"', onNotice: notices.add);
    expect(out, contains('SHELL=ok'));
    expect(notices.map((n) => n.kind), [SessionNoticeKind.agentForwarding]);
    await conn.close();
  });

  test('forwarding asked for with no agent here: the shell opens and says so', () async {
    final pem = await sshd.createClientKey('direct_${DateTime.now().microsecondsSinceEpoch}');
    final key = await env.vault.importKey(label: 'direct', privatePem: pem);
    final noAgent = SshAgentClient();
    final conn = await connector(agentClient: noAgent).connect(
      SshTarget(
        label: 'test',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: key.id,
        keepAlive: null,
        agentForwarding: AgentForwarding.on,
      ),
      ScriptedInteraction(),
    );
    final notices = <SessionSetupNotice>[];
    expect(await _inShell(conn, 'echo "SHELL=ok"', onNotice: notices.add), contains('SHELL=ok'));
    expect(notices.map((n) => n.kind), [SessionNoticeKind.agentUnavailable]);
    await conn.close();
  }, skip: SshAgentClient().isConfigured ? 'an agent is running for this test process' : null);

  test('an agent-held RSA certificate logs in with SHA-2 (ssh-rsa is off in OpenSSH 8.8+)', () async {
    await certs.key('rsa_user', type: 'rsa', bits: 2048);
    await certs.sign('rsa_user', ca: 'ca', principals: [sshd.user]);
    final rsaAgent = await _Agent.start(certs.dir.path);
    try {
      // ssh-add loads rsa_user-cert.pub next to the key as well.
      final add = await rsaAgent.sshAdd([certs.path('rsa_user')]);
      expect(add.exitCode, 0, reason: '${add.stderr}');
      expect((await rsaAgent.sshAdd(['-l'])).stdout, contains('RSA-CERT'));
      final conn = await connector(agentClient: SshAgentClient(socketPath: rsaAgent.socket))
          .connect(target(sshd, agentKey: await certs.fingerprint('rsa_user')), ScriptedInteraction());
      expect(conn.isConnected, isTrue);
      expect(sshd.log, contains('RSA-CERT'));
      await conn.close();
    } finally {
      await rsaAgent.stop();
    }
  });

  test('a pinned agent key is the only one offered', () async {
    final stranger = 'stranger_${DateTime.now().microsecondsSinceEpoch}';
    await sshd.createClientKey(stranger, authorize: false);
    await agent.sshAdd([p.join(sshd.dir.path, stranger)]);
    final fingerprint = (await Process.run('ssh-keygen', [
      '-l',
      '-E',
      'sha256',
      '-f',
      p.join(sshd.dir.path, '$stranger.pub'),
    ])).stdout.toString().split(' ')[1];

    await expectLater(
      connector().connect(target(sshd, agentKey: fingerprint), ScriptedInteraction()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
    );
    final good = (await Process.run('ssh-keygen', [
      '-l',
      '-E',
      'sha256',
      '-f',
      p.join(sshd.dir.path, '$keyName.pub'),
    ])).stdout.toString().split(' ')[1];
    final conn = await connector().connect(target(sshd, agentKey: good), ScriptedInteraction());
    expect(conn.isConnected, isTrue);
    await conn.close();
  });

  test('waiting for the agent to sign does not count against the connect timeout', () async {
    final real = SshAgentClient(socketPath: agent.socket);
    final slow = SshAgentClient(
      transport: (framed) async {
        if (framed[4] == 13) await Future<void>.delayed(const Duration(milliseconds: 1500));
        return real.forwardRaw(Uint8List.sublistView(framed, 4));
      },
    );
    final conn = await connector(agentClient: slow)
        .connect(target(sshd, timeout: const Duration(seconds: 1)), ScriptedInteraction());
    expect(conn.isConnected, isTrue);
    await conn.close();
  });

  test('the first hop goes through the proxy, with its password from the store; later hops do not', () async {
    final proxyPassword = await env.vault.savePassword(label: 'proxy', username: 'me', password: 'proxy-pw');
    final now = DateTime.now();
    final proxy = NetworkProxy(
      id: 'tor',
      name: 'Tor',
      host: '127.0.0.1',
      port: 9050,
      username: 'me',
      credentialId: proxyPassword.id,
      createdAt: now,
      updatedAt: now,
    );
    final recording = _RecordingProxy();
    final hop = target(sshd).copyWith(profileId: () => null, label: 'jump', proxy: () => proxy);
    final viaJump = target(sshd).copyWith(jumpChain: [hop]);
    final conn = await connector(proxy: recording).connect(viaJump, ScriptedInteraction());
    expect(conn.isConnected, isTrue);
    expect(recording.calls, [('tor', '127.0.0.1', sshd.port, 'proxy-pw')]);
    await conn.close();
  });

  test('without a proxy implementation a proxied connection fails instead of going direct', () async {
    final now = DateTime.now();
    final proxy = NetworkProxy(id: 'tor', name: 'Tor', host: '127.0.0.1', port: 9050, createdAt: now, updatedAt: now);
    var direct = 0;
    final c = SshConnector(
      vault: env.vault,
      verifier: env.verifier,
      history: env.history,
      keys: env.keys,
      agent: SshAgentClient(socketPath: agent.socket),
      socketFactory: (h, port, t) {
        direct++;
        return SSHSocket.connect(h, port, timeout: t);
      },
    );
    await expectLater(
      c.connect(target(sshd).copyWith(proxy: () => proxy), ScriptedInteraction()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.unsupported)),
    );
    expect(direct, 0);
  });

  test('a proxy added while connected is not bypassed by the shared connection', () async {
    final manager = ConnectionManager(connector: connector(), history: env.history, connections: env.connections);
    addTearDown(manager.dispose);
    final direct = target(sshd);
    final first = await manager.shared(direct, ScriptedInteraction());
    final now = DateTime.now();
    final proxy = NetworkProxy(id: 'tor', name: 'Tor', host: '127.0.0.1', port: 9050, createdAt: now, updatedAt: now);
    // The default connector has no proxy implementation: the attempt must
    // fail rather than reuse the direct connection.
    await expectLater(
      manager.shared(direct.copyWith(proxy: () => proxy), ScriptedInteraction()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.unsupported)),
    );
    expect(first.isConnected, isTrue);
  });
}
