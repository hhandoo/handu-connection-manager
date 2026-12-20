@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/sftp/remote_fs.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// A folder full of links, as /usr/lib often is: each link's target is
/// looked up, and every entry still comes back right and in order.
void main() {
  if (!TestSshd.available) {
    test('remote listing', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late Directory remote;

  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() async => sshd.dispose());

  setUp(() async {
    env = TestEnv();
    remote = await Directory.systemTemp.createTemp('sftp-links-');
  });

  tearDown(() async {
    await remote.delete(recursive: true);
    await env.dispose();
  });

  test('a folder with hundreds of links lists each as what it points to', () async {
    String r(String name) => p.join(remote.path, name);
    Directory(r('real-dir')).createSync();
    File(r('real.txt')).writeAsStringSync('x');
    for (var i = 0; i < 150; i++) {
      Link(r('file-link-$i')).createSync(r('real.txt'));
      Link(r('dir-link-$i')).createSync(r('real-dir'));
    }
    for (var i = 0; i < 40; i++) {
      Link(r('dangling-$i')).createSync(r('missing-$i'));
    }

    final pem = await sshd.createClientKey('links_${DateTime.now().microsecondsSinceEpoch}');
    final key = await env.vault.importKey(label: 'k', privatePem: pem);
    final conn = await env.connector.connect(
      SshTarget(
        label: 'test',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: key.id,
        keepAlive: null,
      ),
      ScriptedInteraction(),
    );
    addTearDown(conn.close);
    final entries = await RemoteFs(await conn.sftp()).list(remote.path);

    expect(entries, hasLength(2 + 150 + 150 + 40));
    final byName = {for (final e in entries) e.name: e};
    for (var i = 0; i < 150; i++) {
      expect(byName['file-link-$i']!.isDirectory, isFalse);
      expect(byName['file-link-$i']!.isSymlink, isTrue);
      expect(byName['dir-link-$i']!.isDirectory, isTrue, reason: 'dir-link-$i');
      expect(byName['dir-link-$i']!.isSymlink, isTrue);
    }
    for (var i = 0; i < 40; i++) {
      expect(byName['dangling-$i']!.isDirectory, isFalse, reason: 'a dangling link is shown as a file');
    }
    expect(byName['real-dir']!.isDirectory, isTrue);
    expect(byName['real-dir']!.isSymlink, isFalse);
    // Folders first, then files, each by name.
    final folders = entries.takeWhile((e) => e.isDirectory).toList();
    expect(folders, hasLength(151));
    expect(entries.skip(151).every((e) => !e.isDirectory), isTrue);
    final names = folders.map((e) => e.name.toLowerCase()).toList();
    expect(names, [...names]..sort());
  });
}
