import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/settings/app_lock.dart';

import '../support/lock_fakes.dart';
import '../support/test_env.dart';

/// Secrets that belong to a record (secret environment variables) live in
/// the credential store under one dotted scheme keyed by stable ids, and go
/// when the record goes.
void main() {
  late TestEnv env;
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  final at = DateTime(2026, 1, 2);
  const conn = '6f1c2a9e-0000-4000-8000-000000000001';
  const other = '6f1c2a9e-0000-4000-8000-000000000002';
  const group = '6f1c2a9e-0000-4000-8000-0000000000aa';

  ConnectionProfile profile(String id, {List<ConnectionEnvVar> env = const [], String? groupId}) => ConnectionProfile(
    id: id,
    name: id,
    host: 'h',
    username: 'u',
    groupId: groupId,
    envVars: env,
    createdAt: at,
    updatedAt: at,
  );

  test('the names follow one scheme', () {
    expect(SecretScope.connection('c1').envRef('v1'), 'connection.c1.env.v1');
    expect(SecretScope.group('g1').envRef('v1'), 'group.g1.env.v1');
    expect(SecretScope.connection('c1').prefix, 'connection.c1.');
    expect(CredentialVault.commandHistoryKeyRef, 'command-history.key.v1');
    expect(CredentialVault.appLockBiometricRef, 'app.lock.biometric');
  });

  test('an id that could reach other secrets is refused', () {
    for (final bad in ['', 'a.b', '../x', 'a b', 'connection.']) {
      expect(() => SecretScope.connection(bad), throwsArgumentError, reason: bad);
    }
    expect(() => SecretScope.group('g').envRef('a.b'), throwsArgumentError);
  });

  test('saving keeps secret values in the store only, and a masked value keeps the saved one', () async {
    final scope = SecretScope.connection(conn);
    final saved = await env.vault.saveEnvVars(scope, const [
      ConnectionEnvVar(id: 'lang', name: 'LANG', value: 'C.UTF-8'),
      ConnectionEnvVar(id: 'tok', name: 'API_TOKEN', value: 'hunter2', secret: true),
    ]);
    expect(saved[1].value, '', reason: 'what goes to the database has no secret');
    expect(saved[0].value, 'C.UTF-8');
    expect(env.secrets.debugValues, containsPair('connection.$conn.env.tok', 'hunter2'));
    expect(env.secrets.debugValues.keys.where((k) => k.contains('lang')), isEmpty);

    // The editor sends a secret back empty when the user did not change it.
    final again = await env.vault.saveEnvVars(scope, saved, previous: saved);
    expect(await env.vault.readEnvSecret(scope, 'tok'), 'hunter2');
    expect(await env.vault.envValues(scope, again), {'LANG': 'C.UTF-8', 'API_TOKEN': 'hunter2'});

    // Renaming keeps the secret: it is stored by id, not by name.
    final renamed = await env.vault.saveEnvVars(scope, [
      saved[0],
      saved[1].copyWith(name: 'GITHUB_TOKEN'),
    ], previous: again);
    expect(await env.vault.envValues(scope, renamed), {'LANG': 'C.UTF-8', 'GITHUB_TOKEN': 'hunter2'});

    // A variable that is removed, or no longer secret, loses its secret.
    await env.vault.saveEnvVars(scope, [saved[0]], previous: renamed);
    expect(await env.vault.readEnvSecret(scope, 'tok'), isNull);
  });

  test('invalid variables are refused before anything is stored', () async {
    await expectLater(
      env.vault.saveEnvVars(SecretScope.connection(conn), const [
        ConnectionEnvVar(id: 'a', name: '1BAD', value: 'x', secret: true),
      ]),
      throwsA(isA<AppException>()),
    );
    expect(env.secrets.debugValues, isEmpty);
  });

  test('deleting a connection removes every secret under its prefix, and nothing else', () async {
    await AppLockVault(env.secrets).setPassphrase('open sesame');
    final lockSecrets = Map.of(env.secrets.debugValues);
    final vars = await env.vault.saveEnvVars(SecretScope.connection(conn), const [
      ConnectionEnvVar(id: 'a', name: 'A_TOKEN', value: '1', secret: true),
      ConnectionEnvVar(id: 'b', name: 'B_TOKEN', value: '2', secret: true),
    ]);
    await env.connections.upsert(profile(conn, env: vars));
    // One left behind by an earlier version of the variable list.
    await env.secrets.write('connection.$conn.env.orphan', 'old');
    final otherVars = await env.vault.saveEnvVars(SecretScope.connection(other), const [
      ConnectionEnvVar(id: 'a', name: 'A_TOKEN', value: 'keep me', secret: true),
    ]);
    await env.connections.upsert(profile(other, env: otherVars));

    await env.vault.deleteConnection(conn);

    expect(await env.connections.getById(conn), isNull);
    expect(env.secrets.debugValues.keys.where((k) => k.startsWith('connection.$conn.')), isEmpty);
    expect(env.secrets.debugValues['connection.$other.env.a'], 'keep me');
    for (final MapEntry(:key, :value) in lockSecrets.entries) {
      expect(env.secrets.debugValues[key], value, reason: 'the app lock is untouched');
    }
  });

  test('deleting a group removes every secret under its prefix and its settings', () async {
    await env.groups.upsert(const ConnectionGroup(id: group, name: 'Prod'));
    final vars = await env.vault.saveEnvVars(SecretScope.group(group), const [
      ConnectionEnvVar(id: 'v', name: 'DEPLOY_TOKEN', value: 'group secret', secret: true),
    ]);
    await env.groupSettings.save(GroupDefaults(groupId: group, envVars: vars));
    await env.connections.upsert(profile(conn, groupId: group));
    await env.secrets.write('connection.$conn.env.x', 'connection secret');

    await env.vault.deleteGroup(group);

    expect(await env.groups.getAll(), isEmpty);
    expect(await env.groupSettings.get(group), isNull);
    expect(env.secrets.debugValues.keys.where((k) => k.startsWith('group.$group.')), isEmpty);
    expect((await env.connections.getById(conn))!.groupId, isNull, reason: 'its connections move up');
    expect(env.secrets.debugValues['connection.$conn.env.x'], 'connection secret');
  });

  test('a locked store does not stop a delete; the record still goes', () async {
    final flaky = FlakySecretStore(env.secrets);
    final vault = CredentialVault(
      secrets: flaky,
      credentials: env.credentials,
      keys: env.keys,
      connections: env.connections,
      groups: env.groups,
    );
    await env.connections.upsert(profile(conn));
    flaky.failing = true;
    await vault.deleteConnection(conn);
    expect(await env.connections.getById(conn), isNull);
  });

  test('records with ids that cannot hold secrets still delete', () async {
    // Ids like these come from older or hand-made export files.
    await env.groups.upsert(const ConnectionGroup(id: 'team.prod', name: 'Prod'));
    await env.connections.upsert(
      profile(
        'web.prod',
        groupId: 'team.prod',
        env: const [ConnectionEnvVar(id: 'v', name: 'LANG', value: 'C')],
      ),
    );
    await env.secrets.write('connection.web.other', 'kept');
    expect(SecretScope.isUsableId('web.prod'), isFalse);
    expect(SecretScope.isUsableId(conn), isTrue);

    await env.vault.deleteConnection('web.prod');
    expect(await env.connections.getById('web.prod'), isNull);
    await env.vault.deleteGroup('team.prod');
    expect(await env.groups.getAll(), isEmpty);
    expect(await env.secrets.read('connection.web.other'), 'kept', reason: 'no prefix was widened');
  });

  test('the memory store deletes by prefix', () async {
    await env.secrets.write('group.g.env.a', '1');
    await env.secrets.write('group.g2.env.a', '2');
    expect(await env.secrets.deleteByPrefix('group.g.'), 1);
    expect(env.secrets.debugValues.keys, ['group.g2.env.a']);
  });
}
