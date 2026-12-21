import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/domain/entities/connection_group.dart';
import 'package:handu_link/domain/entities/connection_profile.dart';
import 'package:handu_link/domain/entities/connection_settings.dart';
import 'package:handu_link/domain/entities/execution_policy.dart';
import 'package:handu_link/domain/services/connection_settings_resolver.dart';

void main() {
  const resolver = ConnectionSettingsResolver();
  final now = DateTime(2026);

  // root > eu > web
  final groups = {
    'root': const ConnectionGroup(id: 'root', name: 'Prod'),
    'eu': const ConnectionGroup(id: 'eu', name: 'EU', parentId: 'root'),
    'web': const ConnectionGroup(id: 'web', name: 'Web', parentId: 'eu'),
  };

  ConnectionProfile profile({Set<InheritableField> inherits = const {}, String? groupId = 'web'}) => ConnectionProfile(
    id: 'c1',
    name: 'web-1',
    host: 'web-1.example.com',
    username: 'own-user',
    port: 2200,
    groupId: groupId,
    authMethod: AuthMethod.password,
    credentialId: 'own-pw',
    proxyJump: 'own-bastion',
    envVars: const [ConnectionEnvVar(id: 'v-own', name: 'SHARED', value: 'mine')],
    inheritedFields: inherits,
    createdAt: now,
    updatedAt: now,
  );

  final defaults = {
    'root': const GroupDefaults(
      groupId: 'root',
      username: 'root-user',
      port: 22,
      authMethod: AuthMethod.publicKey,
      keyId: 'root-key',
      agentForwarding: AgentForwarding.ask,
      executionPolicy: ExecutionPolicy.readOnly,
      envVars: [
        ConnectionEnvVar(id: 'v-root', name: 'ROOT_ONLY', value: 'r'),
        ConnectionEnvVar(id: 'v-root2', name: 'SHARED', value: 'root'),
        ConnectionEnvVar(id: 'v-root3', name: 'OVERRIDDEN', value: 'root'),
      ],
    ),
    'eu': const GroupDefaults(
      groupId: 'eu',
      username: 'eu-user',
      jumpHostId: 'bastion-eu',
      proxyId: 'tor',
      envVars: [ConnectionEnvVar(id: 'v-eu', name: 'OVERRIDDEN', value: 'eu', secret: true)],
    ),
  };

  test('a connection that inherits nothing comes back unchanged', () {
    final p = profile();
    expect(identical(resolver.resolve(p, groups: groups, defaults: defaults), p), isTrue);
    final ungrouped = profile(inherits: {InheritableField.username}, groupId: null);
    expect(identical(resolver.resolve(ungrouped, groups: groups, defaults: defaults), ungrouped), isTrue);
  });

  test('the nearest group that sets a field wins; unset fields keep their own value', () {
    final p = resolver.resolve(
      profile(inherits: {InheritableField.username, InheritableField.port, InheritableField.executionPolicy}),
      groups: groups,
      defaults: defaults,
    );
    expect(p.username, 'eu-user', reason: 'eu is nearer than root');
    expect(p.port, 22, reason: 'only root sets it');
    expect(p.executionPolicy, ExecutionPolicy.readOnly);
    expect(p.host, 'web-1.example.com', reason: 'not inheritable');

    final none = resolver.resolve(
      profile(inherits: {InheritableField.startupCommand}),
      groups: groups,
      defaults: defaults,
    );
    expect(none.startupCommand, '', reason: 'no group sets it');
  });

  test('login and jump come whole from one place', () {
    final p = resolver.resolve(
      profile(inherits: {InheritableField.login, InheritableField.jump, InheritableField.proxy}),
      groups: groups,
      defaults: defaults,
    );
    expect(p.authMethod, AuthMethod.publicKey);
    expect(p.keyId, 'root-key');
    expect(p.credentialId, isNull, reason: 'the own password does not mix with the group key');
    expect(p.jumpHostId, 'bastion-eu');
    expect(p.proxyJump, '', reason: 'the own ProxyJump does not mix with the group jump host');
    expect(p.proxyId, 'tor');
  });

  test('a group jump host that is the connection itself is dropped', () {
    final selfJump = {...defaults, 'web': const GroupDefaults(groupId: 'web', jumpHostId: 'c1')};
    final p = resolver.resolve(
      profile(inherits: {InheritableField.jump}),
      groups: groups,
      defaults: selfJump,
    );
    expect(p.jumpHostId, isNull);
    expect(p.proxyJump, '');
  });

  test('environment variables merge outermost first, the connection winning', () {
    final r = resolver.resolveDetailed(
      profile(inherits: {InheritableField.envVars}),
      groups: groups,
      defaults: defaults,
    );
    final byName = {for (final v in r.profile.envVars) v.name: v};
    expect(byName.keys, unorderedEquals(['ROOT_ONLY', 'SHARED', 'OVERRIDDEN']));
    expect(byName['SHARED']!.value, 'mine');
    expect(byName['OVERRIDDEN']!.secret, isTrue, reason: 'eu is nearer than root');
    expect(r.envVarGroups, {'v-root': 'root', 'v-eu': 'eu'});
  });

  test('agent forwarding comes from the group when inherited', () {
    final p = resolver.resolve(
      profile(inherits: {InheritableField.agentForwarding}),
      groups: groups,
      defaults: defaults,
    );
    expect(p.agentForwarding, AgentForwarding.ask);
  });

  test('a loop in the group tree ends the walk', () {
    final looped = {
      'a': const ConnectionGroup(id: 'a', name: 'A', parentId: 'b'),
      'b': const ConnectionGroup(id: 'b', name: 'B', parentId: 'a'),
    };
    expect(ConnectionSettingsResolver.ancestry('a', looped), ['a', 'b']);
    expect(ConnectionSettingsResolver.ancestry('missing', looped), isEmpty);
    final p = resolver.resolve(
      profile(inherits: {InheritableField.username}, groupId: 'a'),
      groups: looped,
      defaults: {'b': const GroupDefaults(groupId: 'b', username: 'from-b')},
    );
    expect(p.username, 'from-b');
  });

  test('resolving twice gives the same result', () {
    final all = InheritableField.values.toSet();
    final once = resolver.resolve(
      profile(inherits: all),
      groups: groups,
      defaults: defaults,
    );
    final twice = resolver.resolve(once, groups: groups, defaults: defaults);
    expect(twice.toJson(), once.toJson());
  });

  group('with the app defaults', () {
    const app = AppSettings(defaultUsername: 'app-user', defaultPort: 2022, connectTimeoutSeconds: 33);

    test('an inherited field no group sets takes the app default, not the stored value', () {
      final p = resolver.resolve(
        profile(
          inherits: {
            InheritableField.startupCommand,
            InheritableField.connectTimeout,
            InheritableField.agentForwarding,
            InheritableField.username,
          },
        ),
        groups: groups,
        defaults: {'web': const GroupDefaults(groupId: 'web')},
        appDefaults: app,
      );
      expect(p.connectTimeoutSeconds, 33);
      expect(p.username, 'app-user');
      expect(p.agentForwarding, AgentForwarding.off);
    });

    test('a group value still wins over the app default', () {
      final p = resolver.resolve(
        profile(inherits: {InheritableField.username, InheritableField.port}),
        groups: groups,
        defaults: defaults,
        appDefaults: app,
      );
      expect(p.username, 'eu-user');
      expect(p.port, 22);
    });

    test('an ungrouped connection that inherits takes the app defaults', () {
      final p = resolver.resolve(
        profile(inherits: {InheritableField.port, InheritableField.login}, groupId: null),
        groups: groups,
        defaults: defaults,
        appDefaults: app,
      );
      expect(p.port, 2022);
      expect(p.authMethod, AuthMethod.password);
      expect(p.credentialId, isNull);
    });

    test('a deleted key or jump host is "not set" at its group and never falls through', () {
      final withDeleted = {
        ...defaults,
        // The key was deleted (set null); the method stays.
        'web': const GroupDefaults(groupId: 'web', authMethod: AuthMethod.publicKey, jumpHostId: null, proxyJump: ''),
      };
      final p = resolver.resolve(
        profile(inherits: {InheritableField.login, InheritableField.jump}),
        groups: groups,
        defaults: withDeleted,
        appDefaults: app,
      );
      expect(p.authMethod, AuthMethod.publicKey);
      expect(p.keyId, isNull, reason: "not root's key");
      expect(p.jumpHostId, isNull, reason: "not eu's bastion");
      expect(p.proxyJump, '');
    });
  });
}
