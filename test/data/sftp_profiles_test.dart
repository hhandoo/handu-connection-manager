import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/settings/backup_service.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';

/// SFTP servers are records of their own: saving, changing or deleting one
/// never touches SSH connections, and the other way round.
void main() {
  late TestEnv env;
  final now = DateTime(2026, 3, 1, 12);

  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  SftpProfile sftp(String id, {String name = 'Files', String? jump, String? group}) => SftpProfile(
    id: id,
    name: name,
    host: 'files.example.com',
    port: 2222,
    username: 'deploy',
    tags: const ['backups'],
    authMethod: AuthMethod.publicKey,
    jumpHostId: jump,
    groupId: group,
    remotePath: '/srv/www',
    localPath: '/tmp/out',
    conflictPolicy: TransferConflictPolicy.rename,
    preserveTimestamps: false,
    showHiddenFiles: true,
    createdAt: now,
    updatedAt: now,
  );

  ConnectionProfile ssh(String id, {String name = 'Bastion'}) => ConnectionProfile(
    id: id,
    name: name,
    host: 'bastion.example.com',
    username: 'ops',
    createdAt: now,
    updatedAt: now,
  );

  BackupService backup() => BackupService(
    connections: env.connections,
    groups: env.groups,
    snippets: env.snippets,
    forwards: env.forwards,
    knownHosts: env.knownHosts,
    credentials: env.credentials,
    keys: env.keys,
    terminalProfiles: env.terminalProfiles,
    secrets: env.secrets,
    transaction: env.db.transaction,
    endpoints: env.endpoints,
    sftpProfiles: env.sftpProfiles,
  );

  test('saves and reads back every field, options included', () async {
    await env.sftpProfiles.upsert(sftp('s1'));
    final back = (await env.sftpProfiles.getById('s1'))!;
    expect(back.toJson(), sftp('s1').toJson());
  });

  test('saving an SFTP server creates no SSH connection, and the other way round', () async {
    await env.sftpProfiles.upsert(sftp('s1'));
    expect(await env.connections.getAll(), isEmpty);

    await env.connections.upsert(ssh('c1'));
    expect((await env.sftpProfiles.getAll()).map((s) => s.id), ['s1']);
  });

  test('deleting either kind leaves the other alone', () async {
    await env.connections.upsert(ssh('c1'));
    await env.sftpProfiles.upsert(sftp('s1', jump: 'c1'));

    await env.sftpProfiles.delete('s1');
    expect(await env.connections.getById('c1'), isNotNull);

    await env.sftpProfiles.upsert(sftp('s2', jump: 'c1'));
    await env.connections.delete('c1');
    final s2 = (await env.sftpProfiles.getById('s2'))!;
    expect(s2.jumpHostId, isNull, reason: 'only the reference goes');
  });

  test('favorites and "last opened" are kept on the SFTP record only', () async {
    await env.connections.upsert(ssh('c1'));
    await env.sftpProfiles.upsert(sftp('s1'));
    await env.sftpProfiles.setFavorite('s1', true);
    await env.sftpProfiles.recordConnected('s1', now);
    await env.sftpProfiles.recordConnected('s1', now);
    final s = (await env.sftpProfiles.getById('s1'))!;
    expect(s.favorite, isTrue);
    expect(s.connectCount, 2);
    expect(s.lastConnectedAt, now);
    final c = (await env.connections.getById('c1'))!;
    expect(c.connectCount, 0);
    expect(c.favorite, isFalse);
  });

  test('copying settings from an SSH connection makes a separate record', () async {
    final c = ssh('c1');
    final copy = SftpProfile.copiedFrom(c, id: 'new', now: now);
    expect(copy.id, isNot(c.id));
    expect((copy.host, copy.username, copy.port), (c.host, c.username, c.port));
    await env.sftpProfiles.upsert(copy);
    expect(await env.connections.getAll(), isEmpty, reason: 'nothing is written to the SSH side');
  });

  test('export and import carry SFTP servers; a missing jump host or key is dropped with a warning', () async {
    await env.connections.upsert(ssh('c1'));
    await env.sftpProfiles.upsert(sftp('s1', jump: 'c1'));
    final exported = jsonDecode(await backup().export(const ExportOptions())) as Map<String, Object?>;
    final data = exported['data']! as Map<String, Object?>;
    final entry = (data['sftpServers']! as List).single as Map<String, Object?>;
    expect(entry, containsPair('name', 'Files'));
    entry['keyId'] = 'gone'; // a key that is not in the file
    final file = jsonEncode(exported);

    final fresh = TestEnv();
    addTearDown(fresh.dispose);
    env = fresh;
    final summary = await backup().import(file);
    expect(summary.sftpServers, 1);
    final imported = (await fresh.sftpProfiles.getById('s1'))!;
    expect(imported.jumpHostId, 'c1', reason: 'the SSH connection came with the file');
    expect(imported.keyId, isNull);
    expect(summary.warnings.any((w) => w.contains('SFTP "Files"')), isTrue);
  });

  test('a file from before SFTP servers imports as before', () async {
    // Written by 0.3.1 or earlier, under the format name of that time.
    const old = '{"format":"handu-connection-manager-export","version":1,"data":{"connections":[],"groups":[]}}';
    final summary = await backup().import(old);
    expect(summary.sftpServers, 0);
  });

  test('an SFTP target names the SFTP record, never an SSH connection', () async {
    await env.connections.upsert(ssh('c1'));
    final resolver = SshTargetResolver(env.connections);
    final target = await resolver.resolveSftp(sftp('s1', jump: 'c1'), const AppSettings());
    expect(target.profileId, isNull, reason: 'SSH history and statistics are not touched');
    expect(target.sftpProfileId, 's1');
    expect(target.cacheKey, startsWith('sftp:s1|'));
    expect(target.isSaved, isTrue);
    expect(target.port, 2222);
    expect(target.jumpChain.single.host, 'bastion.example.com');

    final direct = await resolver.resolveSftp(sftp('s2'), const AppSettings());
    expect(direct.jumpChain, isEmpty);
  });
}
