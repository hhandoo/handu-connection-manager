@TestOn('!windows')
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/platform/external_tool.dart';
import 'package:handu_link/core/platform/local_process.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ansible/ansible_plan.dart';
import 'package:handu_link/features/ansible/ansible_runner.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';

/// An Ansible run uses each connection as it is used: what its group gives
/// it (user, key, proxy, command policy, environment tag) decides whether
/// it takes part and how it signs in.
void main() {
  final at = DateTime(2026);
  late TestEnv env;
  late AnsibleRunner runner;

  setUp(() async {
    env = TestEnv();
    runner = AnsibleRunner(
      runner: LocalProcessRunner(),
      locator: ExternalToolLocator(),
      resolver: SshTargetResolver(
        env.connections,
        groups: env.groups,
        groupSettings: env.groupSettings,
        proxies: env.proxies,
      ),
      keys: env.keys,
      knownHosts: env.knownHosts,
      vault: env.vault,
    );
    await env.keys.upsert(
      SshKeyMetadata(
        id: 'k1',
        label: 'team key',
        algorithm: 'ssh-ed25519',
        publicKey: 'ssh-ed25519 AAAA',
        fingerprint: 'SHA256:abc',
        encrypted: false,
        privateKeyRef: 'ref',
        createdAt: at,
        updatedAt: at,
      ),
    );
    await env.proxies.upsert(
      NetworkProxy(id: 'px', name: 'Relay', host: '127.0.0.1', port: 1080, createdAt: at, updatedAt: at),
    );
    for (final g in ['team', 'edge', 'locked', 'reader', 'prod']) {
      await env.groups.upsert(ConnectionGroup(id: g, name: g));
    }
    GroupDefaults withLogin(String id, {String? proxyId, ExecutionPolicy? policy, EnvironmentTag? environment}) =>
        GroupDefaults(
          groupId: id,
          username: 'deploy',
          authMethod: AuthMethod.publicKey,
          keyId: 'k1',
          proxyId: proxyId,
          executionPolicy: policy,
          environment: environment,
        );
    await env.groupSettings.save(withLogin('team'));
    await env.groupSettings.save(withLogin('edge', proxyId: 'px'));
    await env.groupSettings.save(withLogin('locked', policy: ExecutionPolicy.off));
    await env.groupSettings.save(withLogin('reader', policy: ExecutionPolicy.readOnly));
    await env.groupSettings.save(withLogin('prod', environment: EnvironmentTag.production));
  });
  tearDown(() => env.dispose());

  /// Stores a wrong user and a password login, no proxy, the most open
  /// policy and no environment tag: anything else comes from the group.
  Future<ConnectionProfile> member(String id, String group) async {
    final p = ConnectionProfile(
      id: id,
      name: id,
      host: '10.0.0.${id.length}',
      username: 'root',
      authMethod: AuthMethod.password,
      groupId: group,
      inheritedFields: const {
        InheritableField.username,
        InheritableField.login,
        InheritableField.proxy,
        InheritableField.executionPolicy,
        InheritableField.environment,
      },
      createdAt: at,
      updatedAt: at,
    );
    await env.connections.upsert(p);
    return p;
  }

  test("the group's user and key reach the inventory and the run's agent", () async {
    final web = await member('web', 'team');
    final plan = await runner.plan([web], const AppSettings(), checkMode: false);
    expect(plan.excluded, isEmpty);
    final host = plan.hosts.single;
    expect(host.hop.target.username, 'deploy');
    expect(plan.keyIds, {'k1'});
    final inventory = jsonDecode(AnsiblePlanner.inventory(plan)) as Map<String, Object?>;
    expect(((inventory['all']! as Map)['hosts'] as Map)['web'], {
      'ansible_host': 'web',
      'ansible_port': 22,
      'ansible_user': 'deploy',
    });
    expect(
      AnsiblePlanner.sshConfig(
        plan,
        agentSocket: '/tmp/a.sock',
        knownHostsCommand: '/tmp/k',
        noKeyFile: '/tmp/none',
        publicKeyPath: (id) => '/tmp/$id.pub',
      ),
      allOf(contains('User deploy'), isNot(contains('User root')), contains('ForwardAgent no')),
    );
  });

  test('a connection that takes a proxy from its group is left out', () async {
    final web = await member('web', 'team');
    final edge = await member('edge-1', 'edge');
    final plan = await runner.plan([web, edge], const AppSettings(), checkMode: true);
    expect(plan.hosts.map((h) => h.profile.id), ['web']);
    expect(plan.excluded.single.profile.id, 'edge-1');
    expect(plan.excluded.single.reason, contains('proxy'));
    expect(AnsiblePlanner.inventory(plan), isNot(contains('edge-1')));
  });

  test("the group's command policy applies", () async {
    final off = await member('off', 'locked');
    final ro = await member('ro', 'reader');
    final real = await runner.plan([off, ro], const AppSettings(), checkMode: false);
    expect(real.hosts, isEmpty);
    expect(real.excluded.firstWhere((e) => e.profile.id == 'off').reason, contains('Off'));
    expect(real.excluded.firstWhere((e) => e.profile.id == 'ro').reason, contains('Read-only'));
    // Read-only servers take part in check mode.
    final check = await runner.plan([off, ro], const AppSettings(), checkMode: true);
    expect(check.hosts.map((h) => h.profile.id), ['ro']);
  });

  test("the group's Production tag counts for the typed confirmation", () async {
    final db = await member('db', 'prod');
    final plan = await runner.plan([db], const AppSettings(), checkMode: false);
    expect(plan.production.map((p) => p.id), ['db']);
  });

  test('the stored row alone would have been wrong: nothing inherited means the own values', () async {
    final own = (await member('own', 'edge')).copyWith(inheritedFields: const {});
    await env.connections.upsert(own);
    final plan = await runner.plan([own], const AppSettings(), checkMode: false);
    // Its own password login, not the group's key or proxy.
    expect(plan.excluded.single.reason, contains('password'));
  });
}
