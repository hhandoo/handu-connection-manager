@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/sftp/remote_fs.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Opening a saved SFTP server against a real sshd: it browses files, counts
/// on the SFTP record, and writes nothing to SSH history or SSH records.
void main() {
  if (!TestSshd.available) {
    test('sftp server records', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() => sshd.dispose());
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  test('connects through an SFTP record without touching SSH history', () async {
    final pem = await sshd.createClientKey('sftp_${DateTime.now().microsecondsSinceEpoch}');
    final keyId = (await env.vault.importKey(label: 'k', privatePem: pem)).id;
    final now = DateTime.now();
    final server = SftpProfile(
      id: 'srv',
      name: 'Live files',
      host: '127.0.0.1',
      port: sshd.port,
      username: sshd.user,
      authMethod: AuthMethod.publicKey,
      keyId: keyId,
      keepAliveSeconds: 0,
      createdAt: now,
      updatedAt: now,
    );
    await env.sftpProfiles.upsert(server);

    final target = await SshTargetResolver(env.connections).resolveSftp(server, const AppSettings());
    final conn = await env.connector.connect(target, ScriptedInteraction());
    final fs = RemoteFs(await conn.sftp());
    final home = await fs.canonical('.');
    expect(await fs.list(home), isA<List<Object?>>());
    await env.sftpProfiles.recordConnected(server.id, DateTime.now());
    await conn.close();

    expect(await env.history.watchRecent().first, isEmpty, reason: 'SSH history is for SSH connections');
    expect(await env.connections.getAll(), isEmpty);
    expect((await env.sftpProfiles.getById('srv'))!.connectCount, 1);
  });
}
