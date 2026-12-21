@Tags(['integration'])
library;

import 'package:dartssh2/dartssh2.dart' show SSHSocket;
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/remote/remote_access.dart';
import 'package:handu_link/features/snippets/multi_run/multi_run_dialog.dart';
import 'package:handu_link/features/snippets/multi_run/multi_run_service.dart';
import 'package:handu_link/features/ssh/connection_manager.dart';
import 'package:handu_link/features/ssh/proxy_connector.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/proxy_relays.dart';
import '../support/test_env.dart';
import '../support/test_sshd.dart';

void main() {
  if (!TestSshd.available) {
    test('multi-run live tests', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late String keyId;
  final at = DateTime(2026, 5, 1);

  // Agent forwarding and HANDU_* variables would be accepted: a run that
  // asked for either would show it.
  setUpAll(() async => sshd = await TestSshd.start(extraConfig: ['AcceptEnv HANDU_*', 'AllowAgentForwarding yes']));
  tearDownAll(() => sshd.dispose());

  setUp(() async {
    env = TestEnv();
    final pem = await sshd.createClientKey('client_${DateTime.now().microsecondsSinceEpoch}');
    keyId = (await env.vault.importKey(label: 'test key', privatePem: pem)).id;
  });
  tearDown(() => env.dispose());

  ConnectionProfile profile(String id, String name, {ExecutionPolicy policy = ExecutionPolicy.approval}) =>
      ConnectionProfile(
        id: id,
        name: name,
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: keyId,
        executionPolicy: policy,
        createdAt: at,
        updatedAt: at,
      );

  MultiRunService service(List<ConnectionProfile> profiles, String command) {
    final access = RemoteAccess(
      manager: env.manager,
      resolveTarget: (p) async => SshTarget(
        profileId: p.id,
        label: p.name,
        host: p.host,
        port: p.port,
        username: p.username,
        authMethod: AuthMethod.publicKey,
        keyId: p.keyId,
        connectTimeout: const Duration(seconds: 10),
        keepAlive: null,
      ),
      interaction: ScriptedInteraction(),
      sessionSecrets: env.session,
    );
    return MultiRunService(
      snippetName: 'Names',
      template: command,
      profiles: profiles,
      activity: env.recorder,
      loadProfile: env.connections.getById,
      connect: (p) async {
        final lease = await access.lease(p);
        return MultiRunLink(lease.runner, lease.release);
      },
    );
  }

  test('two servers run `echo {{@name}}; exit 3`, each with its own name, recorded in the activity log', () async {
    final a = profile('a', 'web one');
    final b = profile('b', "db 'two'");
    await env.connections.upsert(a);
    await env.connections.upsert(b);
    final s = service([a, b], 'echo {{@name}}; exit 3');
    await s.start(approved: true);
    expect(s.targets.map((t) => t.status), [MultiRunStatus.failed, MultiRunStatus.failed]);
    expect(s.targets.map((t) => t.exitCode), [3, 3]);
    expect(s.targets.map((t) => t.output.trim()), ['web one', "db 'two'"]);
    expect(s.summary, '2 failed');
    final events = (await env.activity.watch(const ActivityFilter()).first)
        .where((e) => e.action == 'snippet.multiRun')
        .toList();
    expect(events, hasLength(2));
    expect(events.map((e) => e.details['exitCode']).toSet(), {'3'});
    // Every lease was released: no connection left open.
    expect(env.manager.active.where((c) => c.users > 0), isEmpty);
  });

  test('a server whose policy is off is not contacted', () async {
    final a = profile('a', 'allowed');
    final b = profile('b', 'locked', policy: ExecutionPolicy.off);
    await env.connections.upsert(a);
    await env.connections.upsert(b);
    final s = service([a, b], 'echo hi');
    await s.start(approved: true);
    expect(s.targets.map((t) => t.status), [MultiRunStatus.succeeded, MultiRunStatus.refused]);
    expect(s.targets.first.output.trim(), 'hi');
  });

  group('settings a server takes from its group', () {
    late SshTargetResolver resolver;
    late ConnectionManager manager;
    late int direct;
    late bool allowDirect;
    late TestSocks5Proxy relay;

    setUp(() async {
      relay = await TestSocks5Proxy.start();
      direct = 0;
      allowDirect = false;
      resolver = SshTargetResolver(
        env.connections,
        groups: env.groups,
        groupSettings: env.groupSettings,
        proxies: env.proxies,
      );
      manager = ConnectionManager(
        connector: SshConnector(
          vault: env.vault,
          verifier: env.verifier,
          history: env.history,
          keys: env.keys,
          proxyConnector: SocketProxyConnector(),
          socketFactory: (h, port, t) {
            direct++;
            if (allowDirect) return SSHSocket.connect(h, port, timeout: t);
            throw StateError('went direct to $h:$port');
          },
        ),
        history: env.history,
        connections: env.connections,
      );
      await env.proxies.upsert(
        NetworkProxy(id: 'px', name: 'Relay', host: '127.0.0.1', port: relay.port, createdAt: at, updatedAt: at),
      );
      await env.groups.upsert(const ConnectionGroup(id: 'team', name: 'Team'));
    });
    tearDown(() async {
      await manager.dispose();
      await relay.close();
    });

    /// A connection that stores a wrong user, a password login, no proxy,
    /// no forwarding and no variables, and takes [fields] from its group.
    Future<ConnectionProfile> member(String id, Set<InheritableField> fields) async {
      final stored = ConnectionProfile(
        id: id,
        name: id,
        host: 'localhost',
        port: sshd.port,
        username: 'nobody-here',
        authMethod: AuthMethod.password,
        groupId: 'team',
        inheritedFields: fields,
        createdAt: at,
        updatedAt: at,
      );
      await env.connections.upsert(stored);
      return stored;
    }

    Future<MultiRunService> wired(List<ConnectionProfile> stored, String command) async {
      final effective = await resolver.effectiveProfiles(stored, const AppSettings());
      return wireMultiRunService(
        snippetName: 'Group',
        command: command,
        choice: MultiRunChoice(effective),
        access: RemoteAccess(
          manager: manager,
          resolveTarget: (p) => resolver.resolve(p, const AppSettings()),
          interaction: ScriptedInteraction(),
          sessionSecrets: env.session,
        ),
        loadStored: env.connections.getById,
        loadEffective: (id) async {
          final p = await env.connections.getById(id);
          return p == null ? null : resolver.effectiveProfile(p, const AppSettings());
        },
        activity: env.recorder,
      );
    }

    test('user, key and proxy come from the group; the run goes through the proxy, never direct', () async {
      await env.groupSettings.save(
        GroupDefaults(
          groupId: 'team',
          username: sshd.user,
          authMethod: AuthMethod.publicKey,
          keyId: keyId,
          proxyId: 'px',
          agentForwarding: AgentForwarding.on,
          envVars: const [ConnectionEnvVar(id: 'v1', name: 'HANDU_GROUP_VAR', value: 'leaked')],
        ),
      );
      final web = await member('web', const {
        InheritableField.username,
        InheritableField.login,
        InheritableField.proxy,
        InheritableField.agentForwarding,
        InheritableField.envVars,
      });
      final s = await wired([web], r'echo {{@user}} $(id -un) ${SSH_AUTH_SOCK:-no-agent} ${HANDU_GROUP_VAR:-no-var}');
      // The placeholder is the group's user, not the stored one.
      expect(s.targets.single.command, startsWith('echo ${sshd.user} '));
      expect(s.targets.single.command, isNot(contains('nobody-here')));
      await s.start(approved: true);
      final t = s.targets.single;
      expect(t.status, MultiRunStatus.succeeded, reason: t.message);
      // Logged in as the group's user with the group's key, through the
      // group's proxy; a run is an exec on a shared connection, so it
      // neither forwards the agent nor sends variables.
      expect(t.output.trim(), '${sshd.user} ${sshd.user} no-agent no-var');
      expect(relay.requests, hasLength(1));
      expect(relay.requests.single.host, 'localhost');
      expect(relay.requests.single.port, sshd.port);
      expect(direct, 0);
    });

    test('a proxy that is down fails the run; it never falls back to a direct connection', () async {
      await relay.close();
      await env.groupSettings.save(
        GroupDefaults(
          groupId: 'team',
          username: sshd.user,
          authMethod: AuthMethod.publicKey,
          keyId: keyId,
          proxyId: 'px',
        ),
      );
      final web = await member('web', const {
        InheritableField.username,
        InheritableField.login,
        InheritableField.proxy,
      });
      final s = await wired([web], 'echo hi');
      await s.start(approved: true);
      expect(s.targets.single.status, MultiRunStatus.failed);
      expect(direct, 0);
    });

    test("the group's command policy applies, both at the check and just before sending", () async {
      await env.groupSettings.save(
        GroupDefaults(
          groupId: 'team',
          username: sshd.user,
          authMethod: AuthMethod.publicKey,
          keyId: keyId,
          executionPolicy: ExecutionPolicy.readOnly,
        ),
      );
      final web = await member('web', const {
        InheritableField.username,
        InheritableField.login,
        InheritableField.executionPolicy,
      });
      final s = await wired([web], 'rm -rf /tmp/handu-multi-run-never');
      expect(s.check().single.refused, isTrue);
      await s.start(approved: true);
      expect(s.targets.single.status, MultiRunStatus.refused);
      expect(relay.requests, isEmpty);

      // Loosened in the stored row only: the group still says read-only, so
      // the check just before sending refuses too.
      await env.connections.upsert(web.copyWith(executionPolicy: ExecutionPolicy.standard));
      final again = await wired([web], 'touch /tmp/handu-multi-run-never');
      expect(again.check().single.refused, isTrue);

      // The group turns commands off after the dialog allowed a read: the
      // second check, with the group's policy as it is now, refuses.
      await env.groupSettings.save(
        GroupDefaults(
          groupId: 'team',
          username: sshd.user,
          authMethod: AuthMethod.publicKey,
          keyId: keyId,
          executionPolicy: ExecutionPolicy.approval,
        ),
      );
      final late = await wired([web], 'echo fine');
      expect(late.check().single.refused, isFalse);
      await env.groupSettings.save(
        GroupDefaults(
          groupId: 'team',
          username: sshd.user,
          authMethod: AuthMethod.publicKey,
          keyId: keyId,
          executionPolicy: ExecutionPolicy.off,
        ),
      );
      await late.start(approved: true);
      expect(late.targets.single.status, MultiRunStatus.refused);
      expect(direct, 0);
    });
    test('a connection opened before the group added a proxy (Reconnect to apply) is not reused by a run', () async {
      await env.groupSettings.save(
        GroupDefaults(groupId: 'team', username: sshd.user, authMethod: AuthMethod.publicKey, keyId: keyId),
      );
      final web = await member('web', const {
        InheritableField.username,
        InheritableField.login,
        InheritableField.proxy,
      });
      // Open before the change, directly, and kept open (as SFTP or a
      // monitor would).
      allowDirect = true;
      final before = await resolver.resolve(web, const AppSettings());
      final old = await manager.shared(before, ScriptedInteraction());
      old.retain();
      expect(before.proxy, isNull);
      allowDirect = false;

      await env.groupSettings.save(
        GroupDefaults(
          groupId: 'team',
          username: sshd.user,
          authMethod: AuthMethod.publicKey,
          keyId: keyId,
          proxyId: 'px',
        ),
      );
      // What the terminal's "Reconnect to apply" bar checks.
      expect(before.differsForSession(await resolver.resolve(web, const AppSettings())), isTrue);

      final s = await wired([web], 'echo via-proxy');
      await s.start(approved: true);
      expect(s.targets.single.status, MultiRunStatus.succeeded, reason: s.targets.single.message);
      expect(s.targets.single.output.trim(), 'via-proxy');
      expect(relay.requests, hasLength(1), reason: 'a new connection, through the proxy');
      expect(direct, 1, reason: 'only the connection opened before the change went direct');
      // The older connection is left alone for whoever holds it.
      expect(old.isConnected, isTrue);
      await old.release();
    });
  });
}
