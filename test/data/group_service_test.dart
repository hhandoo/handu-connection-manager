import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/connection_settings_resolver.dart';
import 'package:handu_link/features/connections/group_service.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:uuid/uuid.dart';

import '../support/test_env.dart';

/// Group settings: the impact check, jump loops, opting existing
/// connections in, and deleting a group without silently changing how its
/// connections behave.
void main() {
  late TestEnv env;
  late GroupService service;
  const app = AppSettings();
  final now = DateTime(2026);
  final top = const Uuid().v4();
  final team = const Uuid().v4();

  setUp(() async {
    env = TestEnv();
    service = GroupService(
      groups: env.groups,
      settings: env.groupSettings,
      connections: env.connections,
      vault: env.vault,
      activity: env.recorder,
    );
    await env.groups.upsert(ConnectionGroup(id: top, name: 'Top'));
    await env.groups.upsert(ConnectionGroup(id: team, name: 'Team', parentId: top));
  });
  tearDown(() => env.dispose());

  Future<ConnectionProfile> add(
    String name, {
    String? group,
    Set<InheritableField> inherits = const {},
    String username = 'own',
    String? jump,
    List<ConnectionEnvVar> envVars = const [],
  }) async {
    final p = ConnectionProfile(
      id: const Uuid().v4(),
      name: name,
      host: '$name.example.com',
      username: username,
      groupId: group,
      inheritedFields: inherits,
      jumpHostId: jump,
      envVars: envVars,
      createdAt: now,
      updatedAt: now,
    );
    await env.connections.upsert(p);
    return p;
  }

  Future<ConnectionProfile> effective(String id) async {
    final c = (await env.connections.getById(id))!;
    final groups = {for (final g in await env.groups.getAll()) g.id: g};
    final defaults = {for (final d in await env.groupSettings.getAll()) d.groupId: d};
    return const ConnectionSettingsResolver().resolve(c, groups: groups, defaults: defaults, appDefaults: app);
  }

  test('members are the connections of the group and its subgroups', () async {
    final a = await add('a', group: top);
    final b = await add('b', group: team);
    await add('c');
    expect((await service.members(top)).map((c) => c.id), unorderedEquals([a.id, b.id]));
    expect((await service.members(team)).map((c) => c.id), [b.id]);
  });

  test('the impact names only connections that take the risky field from the group', () async {
    await add('inherits', group: team, inherits: {InheritableField.agentForwarding, InheritableField.executionPolicy});
    await add('own-values', group: team);
    await add('elsewhere', inherits: {InheritableField.agentForwarding});
    await env.groupSettings.save(GroupDefaults(groupId: top, executionPolicy: ExecutionPolicy.readOnly));
    final impact = await service.previewImpact(
      await env.groupSettings.get(top),
      GroupDefaults(groupId: top, agentForwarding: AgentForwarding.on, executionPolicy: ExecutionPolicy.approval),
      app,
    );
    expect(
      impact.map((i) => i.field),
      unorderedEquals([InheritableField.agentForwarding, InheritableField.executionPolicy]),
    );
    for (final i in impact) {
      expect(i.connections, ['inherits']);
    }
    expect(impact.firstWhere((i) => i.field == InheritableField.agentForwarding).message, contains('SSH agent'));
  });

  test('a stricter policy or turning forwarding off is no impact', () async {
    await add('x', group: top, inherits: {InheritableField.agentForwarding, InheritableField.executionPolicy});
    await env.groupSettings.save(
      GroupDefaults(groupId: top, agentForwarding: AgentForwarding.on, executionPolicy: ExecutionPolicy.approval),
    );
    final before = await env.groupSettings.get(top);
    final impact = await service.previewImpact(
      before,
      GroupDefaults(groupId: top, agentForwarding: AgentForwarding.off, executionPolicy: ExecutionPolicy.off),
      app,
    );
    expect(impact, isEmpty);
  });

  test('a group jump host that makes a loop is refused', () async {
    final bastion = await add('bastion', group: top, inherits: {InheritableField.jump});
    final inner = await add('inner', jump: bastion.id);
    final loop = GroupDefaults(groupId: top, jumpHostId: inner.id);
    expect(await service.jumpLoop(loop, app), contains('loop'));
    await expectLater(
      service.save(loop, app),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('bastion'))),
    );
    expect(await env.groupSettings.get(top), isNull);
    // Without the loop it saves.
    final other = await add('other');
    expect(await service.jumpLoop(GroupDefaults(groupId: top, jumpHostId: other.id), app), isNull);
  });

  test('saving keeps secret group variables in the credential store only', () async {
    final saved = await service.save(
      GroupDefaults(
        groupId: top,
        username: 'deploy',
        envVars: [
          ConnectionEnvVar(id: const Uuid().v4(), name: 'REGION', value: 'eu'),
          ConnectionEnvVar(id: const Uuid().v4(), name: 'API_TOKEN', value: 'tok-123', secret: true),
        ],
      ),
      app,
    );
    final stored = (await env.groupSettings.get(top))!;
    expect(stored.envVars!.firstWhere((v) => v.secret).value, isEmpty);
    expect(stored.envVars!.firstWhere((v) => !v.secret).value, 'eu');
    final secretId = saved.envVars!.firstWhere((v) => v.secret).id;
    expect(env.secrets.debugValues[SecretScope.group(top).envRef(secretId)], 'tok-123');
    final events = await env.activity.query(const ActivityFilter());
    final event = events.firstWhere((e) => e.action == 'group_settings_updated');
    expect(event.details.toString(), isNot(contains('tok-123')));

    // Unsetting the variables forgets the secret.
    await service.save(
      GroupDefaults(groupId: top, username: 'deploy'),
      app,
      previous: stored,
    );
    expect(env.secrets.debugValues.values, isNot(contains('tok-123')));
  });

  test('applying settings to existing connections adds only the chosen fields', () async {
    final a = await add('a', group: team, inherits: {InheritableField.port});
    final b = await add('b', group: top);
    await env.groupSettings.save(GroupDefaults(groupId: top, username: 'group-user'));
    expect((await effective(b.id)).username, 'own');
    final n = await service.applyToExisting([a.id, b.id], {InheritableField.username});
    expect(n, 2);
    expect((await env.connections.getById(a.id))!.inheritedFields, {InheritableField.port, InheritableField.username});
    expect((await effective(b.id)).username, 'group-user');
    // Its own value stays stored.
    expect((await env.connections.getById(b.id))!.username, 'own');
    // Applying again changes nothing.
    expect(await service.applyToExisting([a.id, b.id], {InheritableField.username}), 0);
  });

  group('deleting a group', () {
    late ConnectionProfile member;
    late String secretId;

    setUp(() async {
      await env.groupSettings.save(GroupDefaults(groupId: top, username: 'top-user'));
      final saved = await service.save(
        GroupDefaults(
          groupId: team,
          username: 'team-user',
          executionPolicy: ExecutionPolicy.off,
          envVars: [ConnectionEnvVar(id: const Uuid().v4(), name: 'DB_PASSWORD', value: 'pw-9', secret: true)],
        ),
        app,
      );
      secretId = saved.envVars!.single.id;
      member = await add(
        'member',
        group: team,
        inherits: {InheritableField.username, InheritableField.executionPolicy, InheritableField.envVars},
        envVars: [const ConnectionEnvVar(id: 'a1b2c3d4-0000-4000-8000-000000000001', name: 'OWN', value: '1')],
      );
    });

    test('keeping values copies them into the connection, secrets included', () async {
      await service.deleteGroup(team, keepValues: true, app: app);
      expect(await env.groups.getAll(), hasLength(1));
      final c = (await env.connections.getById(member.id))!;
      expect(c.groupId, top);
      expect(c.username, 'team-user');
      expect(c.executionPolicy, ExecutionPolicy.off);
      expect(c.inheritedFields, isEmpty);
      expect(c.envVars.map((v) => v.name), ['OWN', 'DB_PASSWORD']);
      final copied = c.envVars.firstWhere((v) => v.name == 'DB_PASSWORD');
      expect(copied.value, isEmpty, reason: 'a secret value never goes into the database');
      expect(copied.secret, isTrue);
      expect(await env.vault.readEnvSecret(SecretScope.connection(c.id), copied.id), 'pw-9');
      // The group's own copy is gone.
      expect(env.secrets.debugValues.containsKey(SecretScope.group(team).envRef(secretId)), isFalse);
      expect((await effective(c.id)).username, 'team-user');
    });

    test("using the parent's settings switches to the parent group's values", () async {
      await service.deleteGroup(team, keepValues: false, app: app);
      final c = (await env.connections.getById(member.id))!;
      expect(c.groupId, top);
      expect(c.inheritedFields, member.inheritedFields);
      final e = await effective(c.id);
      expect(e.username, 'top-user');
      // Not set anywhere above: the app default, never something looser.
      expect(e.executionPolicy, ExecutionPolicy.standard);
      expect(env.secrets.debugValues.values, isNot(contains('pw-9')));
    });
  });
}
