import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/data/database/app_database.dart';
import 'package:handu_link/data/repositories/drift_repositories.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/core/errors/app_exception.dart';

import '../support/test_env.dart';
import 'generated/schema.dart';

/// Schema v4: the upgrade from every released version keeps rows as they
/// were with defaults that change nothing, the new tables and columns are
/// read and written by the repositories, and their foreign keys hold.
void main() {
  final at = DateTime(2026, 1, 2);
  const t = 1767225600; // 2026-01-01, seconds as Drift stores them

  ConnectionProfile profile(String id, {String? groupId}) => ConnectionProfile(
    id: id,
    name: id,
    host: '$id.example',
    username: 'u',
    groupId: groupId,
    createdAt: at,
    updatedAt: at,
  );

  NetworkProxy proxy(String id, {String? cred}) => NetworkProxy(
    id: id,
    name: 'proxy $id',
    host: '127.0.0.1',
    port: 1080,
    credentialId: cred,
    createdAt: at,
    updatedAt: at,
  );

  group('upgrade to v4', () {
    for (final from in [1, 2, 3]) {
      test('from v$from keeps every connection, SFTP server and key, with the new settings off', () async {
        final schema = await SchemaVerifier(GeneratedHelper()).schemaAt(from);
        schema.rawDatabase.execute('''
          INSERT INTO connection_groups (id, name) VALUES ('g1', 'Servers');
          INSERT INTO ssh_keys (id, label, algorithm, public_key, fingerprint, encrypted, private_key_ref, created_at, updated_at)
            VALUES ('k1', 'laptop', 'ssh-ed25519', 'AAAA', 'SHA256:abc', 0, 'key.k1.private', $t, $t);
          INSERT INTO connections (id, name, host, username, group_id, auth_method, key_id, created_at, updated_at)
            VALUES ('srv', 'web-1', 'web-1.lan', 'deploy', 'g1', 'publicKey', 'k1', $t, $t);
        ''');
        if (from >= 3) {
          schema.rawDatabase.execute('''
            INSERT INTO sftp_connections (id, name, host, username, auth_method, created_at, updated_at)
              VALUES ('f1', 'files', 'files.lan', 'deploy', 'password', $t, $t);
          ''');
        }
        final db = AppDatabase(schema.newConnection());
        addTearDown(db.close);

        final c = (await DriftConnectionRepository(db).getById('srv'))!;
        expect((c.name, c.host, c.username, c.groupId, c.keyId), ('web-1', 'web-1.lan', 'deploy', 'g1', 'k1'));
        expect(c.authMethod, AuthMethod.publicKey);
        expect(c.agentForwarding, AgentForwarding.off);
        expect(c.proxyId, isNull);
        expect(c.envVars, isEmpty);
        expect(c.agentKeyFingerprint, isNull);
        expect(c.inheritedFields, isEmpty, reason: 'an existing connection never starts inheriting');
        final raw = await db
            .customSelect('SELECT agent_forwarding, env_vars, inherited_fields FROM connections')
            .getSingle();
        expect(raw.data, {'agent_forwarding': 'off', 'env_vars': '[]', 'inherited_fields': '[]'});

        final key = (await DriftSshKeyRepository(db).getById('k1'))!;
        expect((key.certificate, key.certificatePath, key.source), (null, null, SshKeySource.imported));
        if (from >= 3) {
          final f = (await DriftSftpProfileRepository(db).getById('f1'))!;
          expect((f.host, f.proxyId, f.agentKeyFingerprint), ('files.lan', null, null));
        }
        expect(await DriftNetworkProxyRepository(db).getAll(), isEmpty);
        expect(await DriftGroupSettingsRepository(db).getAll(), isEmpty);
        expect(await DriftCommandHistoryStore(db).count(), 0);
        expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
        // The upgraded database takes the new data, foreign keys included.
        await _checkForeignKeys(TestEnv(db: db), at);
      });
    }
  });

  group('a new v4 database', () {
    late TestEnv env;
    setUp(() => env = TestEnv());
    tearDown(() => env.dispose());

    test('foreign keys cascade or clear as designed', () => _checkForeignKeys(env, at));

    test('proxies are saved, listed by name and say who uses them', () async {
      await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Prod'));
      await env.proxies.upsert(proxy('b').copyWith(name: 'beta'));
      await env.proxies.upsert(proxy('a').copyWith(name: 'Alpha', type: ProxyType.http, remoteDns: false));
      expect((await env.proxies.getAll()).map((p) => p.name), ['Alpha', 'beta']);
      final a = (await env.proxies.getById('a'))!;
      expect((a.type, a.remoteDns, a.port), (ProxyType.http, false, 1080));
      expect((await env.proxies.usage('a')).isEmpty, isTrue);

      await env.connections.upsert(profile('web').copyWith(proxyId: () => 'a'));
      await env.sftpProfiles.upsert(
        SftpProfile(id: 's', name: 'files', host: 'h', username: 'u', proxyId: 'a', createdAt: at, updatedAt: at),
      );
      await env.groupSettings.save(const GroupDefaults(groupId: 'g', proxyId: 'a'));
      final usage = await env.proxies.usage('a');
      expect(usage.connections, ['web']);
      expect(usage.sftpServers, ['files']);
      expect(usage.groups, ['Prod']);
      expect(usage.total, 3);
    });

    test('group settings: saved, read back, and removed when they set nothing', () async {
      await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Prod'));
      const d = GroupDefaults(
        groupId: 'g',
        username: 'deploy',
        port: 2222,
        authMethod: AuthMethod.agent,
        proxyJump: 'bastion@b.example',
        compression: false,
        executionPolicy: ExecutionPolicy.readOnly,
        environment: EnvironmentTag.production,
        agentForwarding: AgentForwarding.ask,
        envVars: [ConnectionEnvVar(id: 'v', name: 'TOKEN', value: 'must-not-be-stored', secret: true)],
      );
      await env.groupSettings.save(d);
      final back = (await env.groupSettings.get('g'))!;
      expect(back.toJson(), {
        ...d.toJson(),
        'envVars': [
          {'id': 'v', 'name': 'TOKEN', 'value': '', 'secret': true},
        ],
      });
      final raw = await env.db.customSelect('SELECT env_vars FROM connection_group_settings').getSingle();
      expect(raw.data['env_vars'], isNot(contains('must-not-be-stored')));
      expect(await env.groupSettings.getAll(), hasLength(1));

      await env.groupSettings.save(const GroupDefaults(groupId: 'g'));
      expect(await env.groupSettings.get('g'), isNull, reason: 'settings that set nothing are not kept');
    });

    test('connections store the new fields, never a secret value', () async {
      await env.proxies.upsert(proxy('px'));
      final p = profile('web').copyWith(
        agentForwarding: AgentForwarding.on,
        proxyId: () => 'px',
        envVars: const [
          ConnectionEnvVar(id: 'a', name: 'LANG', value: 'C.UTF-8'),
          ConnectionEnvVar(id: 'b', name: 'API_TOKEN', value: 'hunter2', secret: true),
        ],
        agentKeyFingerprint: () => 'SHA256:k',
        inheritedFields: const {InheritableField.port, InheritableField.envVars},
      );
      await env.connections.upsert(p);
      final back = (await env.connections.getById('web'))!;
      expect(back.agentForwarding, AgentForwarding.on);
      expect(back.proxyId, 'px');
      expect(back.envVars, const [
        ConnectionEnvVar(id: 'a', name: 'LANG', value: 'C.UTF-8'),
        ConnectionEnvVar(id: 'b', name: 'API_TOKEN', secret: true),
      ]);
      expect(back.agentKeyFingerprint, 'SHA256:k');
      expect(back.inheritedFields, {InheritableField.port, InheritableField.envVars});
      final raw = await env.db.customSelect("SELECT * FROM connections WHERE id = 'web'").getSingle();
      expect(raw.data.values.join(' '), isNot(contains('hunter2')));
    });

    test('SFTP servers store a proxy and agent key; SSH keys a certificate and the security-key source', () async {
      await env.proxies.upsert(proxy('px'));
      await env.sftpProfiles.upsert(
        SftpProfile(
          id: 's',
          name: 'files',
          host: 'h',
          username: 'u',
          proxyId: 'px',
          agentKeyFingerprint: 'SHA256:k',
          createdAt: at,
          updatedAt: at,
        ),
      );
      final s = (await env.sftpProfiles.getById('s'))!;
      expect((s.proxyId, s.agentKeyFingerprint), ('px', 'SHA256:k'));

      await env.keys.upsert(
        SshKeyMetadata(
          id: 'k',
          label: 'yubikey',
          algorithm: 'sk-ssh-ed25519@openssh.com',
          publicKey: 'sk-ssh-ed25519@openssh.com AAAA',
          fingerprint: 'SHA256:k',
          encrypted: false,
          privateKeyRef: 'key.k.private',
          source: SshKeySource.securityKey,
          certificate: 'sk-ssh-ed25519-cert-v01@openssh.com AAAA',
          certificatePath: '/home/u/.ssh/id_sk-cert.pub',
          createdAt: at,
          updatedAt: at,
        ),
      );
      final k = (await env.keys.getById('k'))!;
      expect(k.source, SshKeySource.securityKey);
      expect(k.certificate, 'sk-ssh-ed25519-cert-v01@openssh.com AAAA');
      expect(k.certificatePath, '/home/u/.ssh/id_sk-cert.pub');
      final raw = await env.db.customSelect("SELECT source FROM ssh_keys WHERE id = 'k'").getSingle();
      expect(raw.data['source'], 'security_key');
    });

    test('command history: one row per command, newest first, trimmed and pruned', () async {
      await env.connections.upsert(profile('web'));
      await env.connections.upsert(profile('db'));
      final store = env.commandHistory;
      await store.record('web', 'd1', [1, 2, 3], at);
      await store.record('web', 'd2', [4], at.add(const Duration(minutes: 1)));
      await store.record('web', 'd1', [9, 9], at.add(const Duration(minutes: 2)));
      await store.record('db', 'd1', [7], at);

      final web = await store.recent('web');
      expect(web.map((c) => c.digest), ['d1', 'd2']);
      expect(web.first.useCount, 2);
      expect(web.first.sealed, [9, 9], reason: 'the newest sealed text replaces the old one');
      expect(web.first.firstUsedAt, at);
      expect(web.first.lastUsedAt, at.add(const Duration(minutes: 2)));
      expect(await store.count(), 3);
      expect(await store.count(connectionId: 'web'), 2);
      expect(await store.recent('web', limit: 1), hasLength(1));

      expect(await store.trimTo('web', 1), 1);
      expect((await store.recent('web')).single.digest, 'd1');
      expect(await store.deleteBefore(at.add(const Duration(seconds: 1))), 1, reason: 'the db command');
      expect(await store.count(connectionId: 'db'), 0);
      await store.record('db', 'd3', [1], at);
      expect(await store.deleteForConnection('web'), 1);
      expect(await store.deleteAll(), 1);
      expect(await store.count(), 0);
    });
  });
}

/// Deletes each referenced record and checks what happens to the rows that
/// point at it.
Future<void> _checkForeignKeys(TestEnv env, DateTime at) async {
  final vault = env.vault;
  final cred = await vault.savePassword(label: 'proxy login', password: 'P4ssword-for-proxy');
  final groupCred = await vault.savePassword(label: 'group login', password: 'P4ssword-for-group');
  await env.groups.upsert(const ConnectionGroup(id: 'fk-g', name: 'FK'));
  await env.terminalProfiles.upsert(const TerminalProfile(id: 'fk-tp', name: 'Mono'));
  await env.keys.upsert(
    SshKeyMetadata(
      id: 'fk-k',
      label: 'k',
      algorithm: 'ssh-ed25519',
      publicKey: 'ssh-ed25519 AAAA',
      fingerprint: 'SHA256:fk',
      encrypted: false,
      privateKeyRef: 'key.fk-k.private',
      createdAt: at,
      updatedAt: at,
    ),
  );
  await env.proxies.upsert(
    NetworkProxy(id: 'fk-p', name: 'p', host: 'h', port: 1080, credentialId: cred.id, createdAt: at, updatedAt: at),
  );
  ConnectionProfile c(String id) => ConnectionProfile(
    id: id,
    name: id,
    host: 'h',
    username: 'u',
    groupId: 'fk-g',
    proxyId: 'fk-p',
    createdAt: at,
    updatedAt: at,
  );
  await env.connections.upsert(c('fk-jump'));
  await env.connections.upsert(c('fk-web'));
  await env.sftpProfiles.upsert(
    SftpProfile(id: 'fk-s', name: 's', host: 'h', username: 'u', proxyId: 'fk-p', createdAt: at, updatedAt: at),
  );
  await env.groupSettings.save(
    GroupDefaults(
      groupId: 'fk-g',
      username: 'deploy',
      credentialId: groupCred.id,
      keyId: 'fk-k',
      jumpHostId: 'fk-jump',
      proxyId: 'fk-p',
      terminalProfileId: 'fk-tp',
    ),
  );
  await env.commandHistory.record('fk-web', 'd', [1], at);
  await env.commandHistory.record('fk-jump', 'd', [1], at);

  // Deleting the proxy's password keeps the proxy, without a password.
  await vault.deleteCredential(cred.id);
  expect((await env.proxies.getById('fk-p'))!.credentialId, isNull);

  // A proxy in use cannot be deleted: nothing may go direct because its
  // proxy disappeared, not even through a raw delete.
  await expectLater(env.proxies.delete('fk-p'), throwsA(isA<AppException>()));
  await expectLater(
    env.db.customStatement("DELETE FROM network_proxies WHERE id = 'fk-p'"),
    throwsA(anything),
    reason: 'ON DELETE RESTRICT',
  );
  expect((await env.connections.getById('fk-web'))!.proxyId, 'fk-p');

  // Moving its users to another proxy, then deleting it.
  await env.proxies.upsert(NetworkProxy(id: 'fk-p2', name: 'p2', host: 'h2', port: 1080, createdAt: at, updatedAt: at));
  await env.proxies.deleteReassigning('fk-p', replacementId: 'fk-p2');
  expect(await env.proxies.getById('fk-p'), isNull);
  expect((await env.connections.getById('fk-web'))!.proxyId, 'fk-p2');
  expect((await env.sftpProfiles.getById('fk-s'))!.proxyId, 'fk-p2');
  expect((await env.groupSettings.get('fk-g'))!.proxyId, 'fk-p2');

  // Connecting directly only when chosen explicitly.
  await env.proxies.deleteReassigning('fk-p2', replacementId: null);
  expect((await env.connections.getById('fk-web'))!.proxyId, isNull);
  expect((await env.sftpProfiles.getById('fk-s'))!.proxyId, isNull);
  expect((await env.groupSettings.get('fk-g'))!.proxyId, isNull);

  // The group's references clear one by one.
  await vault.deleteCredential(groupCred.id);
  await env.keys.delete('fk-k');
  await env.terminalProfiles.delete('fk-tp');
  await env.connections.delete('fk-jump');
  final d = (await env.groupSettings.get('fk-g'))!;
  expect((d.credentialId, d.keyId, d.terminalProfileId, d.jumpHostId, d.username), (null, null, null, null, 'deploy'));

  // History goes with its connection.
  expect(await env.commandHistory.count(connectionId: 'fk-jump'), 0);
  expect(await env.commandHistory.count(connectionId: 'fk-web'), 1);
  await env.connections.delete('fk-web');
  expect(await env.commandHistory.count(), 0);

  // Settings go with their group.
  await env.groups.delete('fk-g');
  expect(await env.groupSettings.get('fk-g'), isNull);
  expect(await env.db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
}
