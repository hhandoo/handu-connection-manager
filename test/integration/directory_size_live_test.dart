@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/sftp/directory_size.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Measures a real folder over SFTP from a real OpenSSH server, including a
/// link loop and a folder the server will not list.
void main() {
  if (!TestSshd.available) {
    test('directory size over SFTP', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late Directory tree;

  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() async => sshd.dispose());

  setUp(() async {
    env = TestEnv();
    tree = await Directory.systemTemp.createTemp('remote-size');
    await File(p.join(tree.path, 'one.bin')).writeAsBytes(List.filled(4096, 1));
    await Directory(p.join(tree.path, 'a', 'b')).create(recursive: true);
    await File(p.join(tree.path, 'a', 'two.txt')).writeAsString('héllo wörld');
    await File(p.join(tree.path, 'a', 'b', 'three.bin')).writeAsBytes(List.filled(10000, 2));
    await Link(p.join(tree.path, 'a', 'b', 'loop')).create(tree.path);
  });

  tearDown(() async {
    final locked = Directory(p.join(tree.path, 'locked'));
    if (locked.existsSync()) await Process.run('chmod', ['700', locked.path]);
    await tree.delete(recursive: true);
    await env.dispose();
  });

  Future<SftpSizeWalkSource> open() async {
    final pem = await sshd.createClientKey('size_${DateTime.now().microsecondsSinceEpoch}');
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
    return SftpSizeWalkSource(await conn.sftp());
  }

  test('adds up a remote tree and does not follow the link back to the top', () async {
    final source = await open();
    final r = await DirectorySizeCalculator(source: source).run(tree.path, name: 'tree');
    expect(r.status, DirectorySizeStatus.complete);
    expect(r.bytes, 4096 + 'héllo wörld'.codeUnits.length + 2 + 10000);
    expect(r.files, 3);
    expect(r.directories, 2);
    expect(r.symlinks, 1);
  });

  test('a folder the server cannot list makes the result incomplete', () async {
    // Root ignores permissions, so this case needs an ordinary user.
    if (sshd.user == 'root' || Platform.environment['USER'] == 'root') {
      markTestSkipped('running as root: permissions are not enforced');
      return;
    }
    final locked = Directory(p.join(tree.path, 'locked'));
    await locked.create();
    await File(p.join(locked.path, 'hidden.bin')).writeAsBytes(List.filled(999, 0));
    await Process.run('chmod', ['000', locked.path]);
    final source = await open();
    final r = await DirectorySizeCalculator(source: source).run(tree.path, name: 'tree');
    expect(r.status, DirectorySizeStatus.incomplete);
    expect(r.unreadable.single, endsWith('/locked'));
  });
}
