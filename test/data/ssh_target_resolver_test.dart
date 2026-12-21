import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/domain/entities/connection_group.dart';
import 'package:handu_link/domain/entities/connection_profile.dart';
import 'package:handu_link/domain/entities/connection_settings.dart';
import 'package:handu_link/domain/entities/network_proxy.dart';
import 'package:handu_link/domain/entities/sftp_profile.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';

/// The per-hop settings only the resolver fills: proxy on the first network
/// hop, forwarding and environment variables on the final target only, and
/// the agent key on every hop.
void main() {
  late TestEnv env;
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  final now = DateTime(2026);

  ConnectionProfile profile(
    String id, {
    String? jump,
    String proxyJump = '',
    String? proxy,
    AgentForwarding forwarding = AgentForwarding.off,
    List<ConnectionEnvVar> env = const [],
    String? agentKey,
    String? groupId,
    Set<InheritableField> inherits = const {},
  }) => ConnectionProfile(
    id: id,
    name: id,
    host: '$id.example.com',
    username: 'u',
    jumpHostId: jump,
    proxyJump: proxyJump,
    proxyId: proxy,
    agentForwarding: forwarding,
    envVars: env,
    agentKeyFingerprint: agentKey,
    groupId: groupId,
    inheritedFields: inherits,
    createdAt: now,
    updatedAt: now,
  );

  NetworkProxy proxy(String id) =>
      NetworkProxy(id: id, name: 'Proxy $id', host: '$id.proxy.local', port: 9050, createdAt: now, updatedAt: now);

  SshTargetResolver resolver() =>
      SshTargetResolver(env.connections, groups: env.groups, groupSettings: env.groupSettings, proxies: env.proxies);

  Future<SshTarget> resolve(String id) async =>
      resolver().resolve((await env.connections.getById(id))!, const AppSettings());

  test('a connection saved before 0.4.0 resolves exactly as before', () async {
    await env.connections.upsert(profile('plain'));
    final t = await resolve('plain');
    expect(t.proxy, isNull);
    expect(t.agentForwarding, AgentForwarding.off);
    expect(t.envVars, isEmpty);
    expect(t.agentKeyFingerprint, isNull);
    expect(t.hasSessionOptions, isFalse);
    expect(identical(t.withoutSessionOptions(), t), isTrue);
    // The resolver without the new repositories gives the same target.
    final bare = await SshTargetResolver(env.connections).resolve(profile('plain'), const AppSettings());
    expect(bare.routeFingerprint, t.routeFingerprint);
  });

  test('a direct connection carries its own proxy', () async {
    await env.proxies.upsert(proxy('tor'));
    await env.connections.upsert(profile('web', proxy: 'tor'));
    final t = await resolve('web');
    expect(t.proxy?.id, 'tor');
    expect(t.firstHopProxy?.id, 'tor');
  });

  test('through jump hosts, only the first network hop has a proxy', () async {
    await env.proxies.upsert(proxy('tor'));
    await env.proxies.upsert(proxy('corp'));
    await env.connections.upsert(profile('outer'));
    await env.connections.upsert(profile('inner', jump: 'outer', proxy: 'corp'));
    await env.connections.upsert(profile('web', jump: 'inner', proxy: 'tor'));

    final t = await resolve('web');
    expect(t.jumpChain.map((h) => h.label), ['outer', 'inner']);
    // inner's proxy would only apply when inner is reached directly. The
    // route starts at outer, which has none: the target's proxy is used.
    expect(t.jumpChain[0].proxy?.id, 'tor');
    expect(t.jumpChain[1].proxy, isNull);
    expect(t.proxy, isNull);

    // A first hop with a proxy of its own keeps it.
    await env.connections.upsert(profile('outer', proxy: 'corp'));
    final t2 = await resolve('web');
    expect(t2.jumpChain[0].proxy?.id, 'corp');
    expect(t2.firstHopProxy?.id, 'corp');
  });

  test('an unsaved ProxyJump hop is reached through the target\'s proxy', () async {
    await env.proxies.upsert(proxy('tor'));
    await env.connections.upsert(profile('web', proxyJump: 'me@bastion.example.net,me@inner.lan', proxy: 'tor'));
    final t = await resolve('web');
    expect(t.jumpChain.map((h) => h.host), ['bastion.example.net', 'inner.lan']);
    expect(t.jumpChain[0].proxy?.id, 'tor');
    expect(t.jumpChain[1].proxy, isNull);
    expect(t.proxy, isNull);
  });

  test('a proxy that no longer exists stops the connection instead of going direct', () async {
    // Deleted behind the resolver's back (the database would set it to null).
    final dangling = profile('web', proxy: 'gone');
    await expectLater(
      resolver().resolve(dangling, const AppSettings()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notFound)),
    );
  });

  test('forwarding and variables reach the final target only; the agent key every hop', () async {
    await env.connections.upsert(
      profile(
        'bastion',
        forwarding: AgentForwarding.on,
        agentKey: 'SHA256:bastion',
        env: [ConnectionEnvVar.create('B')],
      ),
    );
    await env.connections.upsert(
      profile(
        'web',
        jump: 'bastion',
        forwarding: AgentForwarding.ask,
        agentKey: 'SHA256:web',
        env: [
          ConnectionEnvVar.create('LANG', value: 'C'),
          ConnectionEnvVar.create('API_TOKEN'),
        ],
      ),
    );
    final t = await resolve('web');
    final hop = t.jumpChain.single;
    expect(hop.agentForwarding, AgentForwarding.off, reason: 'jump hosts never get the agent');
    expect(hop.envVars, isEmpty);
    expect(hop.agentKeyFingerprint, 'SHA256:bastion');
    expect(t.agentForwarding, AgentForwarding.ask);
    expect(t.agentKeyFingerprint, 'SHA256:web');
    expect(t.envVars.map((v) => v.name), ['LANG', 'API_TOKEN']);
    expect(t.envVars.last.variable.secret, isTrue);
    expect(t.envVars.every((v) => v.scope!.prefix == SecretScope.connection('web').prefix), isTrue);

    final pooled = t.withoutSessionOptions();
    expect(pooled.agentForwarding, AgentForwarding.off);
    expect(pooled.envVars, isEmpty);
    expect(pooled.agentKeyFingerprint, 'SHA256:web', reason: 'the login stays the same');
  });

  test('a record whose id cannot hold secrets keeps its plain variables only', () async {
    await env.connections.upsert(profile('web.prod', env: [ConnectionEnvVar.create('LANG', value: 'C')]));
    final t = await resolve('web.prod');
    expect(t.envVars.single.name, 'LANG');
    expect(t.envVars.single.scope, isNull);

    await env.connections.upsert(profile('web.prod', env: [ConnectionEnvVar.create('API_TOKEN')]));
    await expectLater(
      resolve('web.prod'),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
    );
  });

  test('group settings apply through the resolver, with group-scoped secrets', () async {
    await env.proxies.upsert(proxy('tor'));
    await env.groups.upsert(const ConnectionGroup(id: 'prod', name: 'Prod'));
    await env.groupSettings.save(
      const GroupDefaults(
        groupId: 'prod',
        proxyId: 'tor',
        agentForwarding: AgentForwarding.ask,
        envVars: [ConnectionEnvVar(id: 'gv', name: 'GROUP_TOKEN', secret: true)],
      ),
    );
    await env.connections.upsert(
      profile(
        'web',
        groupId: 'prod',
        inherits: {InheritableField.proxy, InheritableField.agentForwarding, InheritableField.envVars},
      ),
    );
    final t = await resolve('web');
    expect(t.proxy?.id, 'tor');
    expect(t.agentForwarding, AgentForwarding.ask);
    expect(t.envVars.single.scope!.prefix, SecretScope.group('prod').prefix);

    // Not inheriting: the group changes nothing.
    await env.connections.upsert(profile('web', groupId: 'prod'));
    final own = await resolve('web');
    expect(own.proxy, isNull);
    expect(own.agentForwarding, AgentForwarding.off);
  });

  test('resolving the effective profile again gives the same target (group secrets keep their scope)', () async {
    await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'G'));
    await env.groupSettings.save(
      const GroupDefaults(
        groupId: 'g',
        port: 2200,
        envVars: [
          ConnectionEnvVar(id: 'gv', name: 'API_TOKEN', secret: true),
          ConnectionEnvVar(id: 'gl', name: 'LANG', value: 'C'),
        ],
      ),
    );
    await env.connections.upsert(
      profile(
        'c',
        groupId: 'g',
        env: const [ConnectionEnvVar(id: 'own', name: 'MINE', value: '1')],
        inherits: {InheritableField.envVars, InheritableField.port, InheritableField.username},
      ),
    );
    final stored = (await env.connections.getById('c'))!;
    final r = resolver();
    const settings = AppSettings();
    final once = await r.resolve(stored, settings);
    // What the Connections page, the dashboard and the monitor hand over.
    final effective = await r.effectiveProfile(stored, settings);
    final twice = await r.resolve(effective, settings);
    expect(once.envVars.map((v) => v.identity), [
      'API_TOKEN=secret:${SecretScope.group('g').envRef('gv')}',
      'LANG=value:C',
      'MINE=value:1',
    ]);
    expect(twice.envVars.map((v) => v.identity), once.envVars.map((v) => v.identity));
    expect(twice.routeFingerprint, once.routeFingerprint);
    expect(twice.differsForSession(once), isFalse);
    expect(once.port, 2200);
  });

  test("a group's deleted jump host means no jump, not the parent group's", () async {
    await env.connections.upsert(profile('bastion-root'));
    await env.connections.upsert(profile('bastion-child'));
    await env.groups.upsert(const ConnectionGroup(id: 'root', name: 'Root'));
    await env.groups.upsert(const ConnectionGroup(id: 'child', name: 'Child', parentId: 'root'));
    await env.groupSettings.save(const GroupDefaults(groupId: 'root', jumpHostId: 'bastion-root'));
    await env.groupSettings.save(const GroupDefaults(groupId: 'child', jumpHostId: 'bastion-child'));
    await env.connections.upsert(profile('web', groupId: 'child', inherits: {InheritableField.jump}));
    expect((await resolve('web')).jumpChain.single.host, 'bastion-child.example.com');

    await env.connections.delete('bastion-child');
    expect((await env.groupSettings.get('child'))!.jumpHostId, isNull);
    expect((await resolve('web')).jumpChain, isEmpty, reason: 'not through bastion-root');
  });

  test('SFTP servers take their own proxy and agent key, and never forward', () async {
    await env.proxies.upsert(proxy('tor'));
    await env.connections.upsert(profile('bastion'));
    final sftp = SftpProfile(
      id: 's1',
      name: 'files',
      host: 'files.example.com',
      username: 'u',
      proxyId: 'tor',
      agentKeyFingerprint: 'SHA256:files',
      createdAt: now,
      updatedAt: now,
    );
    final direct = await resolver().resolveSftp(sftp, const AppSettings());
    expect(direct.proxy?.id, 'tor');
    expect(direct.agentKeyFingerprint, 'SHA256:files');
    expect(direct.hasSessionOptions, isFalse);

    final viaJump = await resolver().resolveSftp(sftp.copyWith(jumpHostId: () => 'bastion'), const AppSettings());
    expect(viaJump.jumpChain.single.proxy?.id, 'tor');
    expect(viaJump.proxy, isNull);
  });

  group('route fingerprint', () {
    const base = SshTarget(profileId: 'p', label: 'web', host: 'web.example.com', username: 'u');
    final tor = proxy('tor');

    test('changes with anything that decides the route or what the server may do', () {
      final variants = <String, SshTarget>{
        'base': base,
        'proxy': base.copyWith(proxy: () => tor),
        'other proxy port': base.copyWith(proxy: () => tor.copyWith(port: 9150)),
        'proxy local DNS': base.copyWith(proxy: () => tor.copyWith(remoteDns: false)),
        'forwarding ask': base.copyWith(agentForwarding: AgentForwarding.ask),
        'forwarding on': base.copyWith(agentForwarding: AgentForwarding.on),
        'env': base.copyWith(
          envVars: [SshEnvVar(const ConnectionEnvVar(id: 'a', name: 'A', value: '1'), SecretScope.connection('p'))],
        ),
        'env value': base.copyWith(
          envVars: [SshEnvVar(const ConnectionEnvVar(id: 'a', name: 'A', value: '2'), SecretScope.connection('p'))],
        ),
        'agent key': base.copyWith(agentKeyFingerprint: () => 'SHA256:x'),
        'jump with proxy': base.copyWith(
          jumpChain: [const SshTarget(label: 'j', host: 'j', username: 'u').copyWith(proxy: () => tor)],
        ),
        'jump without proxy': base.copyWith(
          jumpChain: [const SshTarget(label: 'j', host: 'j', username: 'u')],
        ),
      };
      final prints = {for (final e in variants.entries) e.key: e.value.routeFingerprint};
      expect(prints.values.toSet(), hasLength(prints.length), reason: '$prints');
    });

    test('ignores what reaches the same place the same way', () {
      expect(base.copyWith(label: 'renamed').routeFingerprint, base.routeFingerprint);
      expect(
        const SshTarget(profileId: 'p', label: 'web', host: 'WEB.example.com', username: 'u').routeFingerprint,
        base.routeFingerprint,
      );
    });

    test('never contains a secret value', () {
      final t = base.copyWith(
        envVars: [
          SshEnvVar(
            const ConnectionEnvVar(id: 'a', name: 'TOKEN', value: 's3cret', secret: true),
            SecretScope.connection('p'),
          ),
        ],
      );
      expect(t.routeFingerprint, isNot(contains('s3cret')));
      // A plain value is hashed too, so the fingerprint names no value.
      final plain = base.copyWith(
        envVars: [
          SshEnvVar(const ConnectionEnvVar(id: 'a', name: 'LANG', value: 'en_GB'), SecretScope.connection('p')),
        ],
      );
      expect(plain.routeFingerprint, isNot(contains('en_GB')));
    });
  });
}
