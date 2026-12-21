@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// A connection that stores neither a username nor a key logs in to a real
/// OpenSSH server with the ones its group gives it.
void main() {
  if (!TestSshd.available) {
    test('group settings login', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() => sshd.dispose());
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  final now = DateTime(2026);

  Future<SshTarget> resolve(String id) async => SshTargetResolver(
    env.connections,
    groups: env.groups,
    groupSettings: env.groupSettings,
    proxies: env.proxies,
  ).resolve((await env.connections.getById(id))!, const AppSettings());

  test('username and key come from the group only', () async {
    final pem = await sshd.createClientKey('group_key');
    final key = await env.vault.importKey(label: 'team key', privatePem: pem);
    await env.groups.upsert(const ConnectionGroup(id: 'team', name: 'Team'));
    await env.groupSettings.save(
      GroupDefaults(groupId: 'team', username: sshd.user, authMethod: AuthMethod.publicKey, keyId: key.id),
    );
    await env.connections.upsert(
      ConnectionProfile(
        id: 'web',
        name: 'web',
        host: '127.0.0.1',
        port: sshd.port,
        username: 'nobody-here',
        authMethod: AuthMethod.password,
        groupId: 'team',
        inheritedFields: const {InheritableField.username, InheritableField.login},
        createdAt: now,
        updatedAt: now,
      ),
    );
    final target = await resolve('web');
    expect(target.username, sshd.user);
    expect(target.keyId, key.id);
    final conn = await env.connector.connect(target, ScriptedInteraction());
    final out = await conn.client.run('echo group-login-ok');
    expect(String.fromCharCodes(out).trim(), 'group-login-ok');
    await conn.close();

    // Without the group's login it would offer the stored password login,
    // which the script cannot answer: the group value is what logged in.
    await env.connections.upsert(
      (await env.connections.getById('web'))!.copyWith(inheritedFields: const {InheritableField.username}),
    );
    expect((await resolve('web')).authMethod, AuthMethod.password);
  });
}
