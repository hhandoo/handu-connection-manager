@Tags(['integration'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/sftp/transfer_queue.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Downloads and uploads against a real OpenSSH server where the "remote"
/// side holds what a hostile or careless server could offer: devices,
/// pipes, links and very deep or very large folders.
void main() {
  if (!TestSshd.available) {
    test('SFTP transfer safety', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late Directory remote;
  late Directory local;
  late SshConnection conn;

  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() async => sshd.dispose());

  setUp(() async {
    env = TestEnv();
    remote = await Directory.systemTemp.createTemp('sftp-remote-');
    local = await Directory.systemTemp.createTemp('sftp-local-');
    final pem = await sshd.createClientKey('safety_${DateTime.now().microsecondsSinceEpoch}');
    final key = await env.vault.importKey(label: 'k', privatePem: pem);
    conn = await env.connector.connect(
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
    conn.retain();
  });

  tearDown(() async {
    await conn.release();
    await remote.delete(recursive: true);
    await local.delete(recursive: true);
    await env.dispose();
  });

  Future<TransferTask> run(
    TransferDirection direction,
    String remotePath,
    String localPath, {
    bool isDirectory = false,
    TransferQueue? queue,
  }) async {
    final task = (queue ?? TransferQueue()).enqueue(
      direction: direction,
      localPath: localPath,
      remotePath: remotePath,
      isDirectory: isDirectory,
      connection: conn,
    );
    await _waitFor(() => !task.isActive);
    return task;
  }

  String r(String name) => p.join(remote.path, name);
  String l(String name) => p.join(local.path, name);

  test('a folder download skips devices and pipes and says so', () async {
    Directory(r('tree/sub')).createSync(recursive: true);
    File(r('tree/a.txt')).writeAsStringSync('alpha');
    File(r('tree/sub/b.txt')).writeAsStringSync('beta');
    Link(r('tree/to-a.txt')).createSync(r('tree/a.txt'));
    Link(r('tree/zero')).createSync('/dev/zero');
    expect(Process.runSync('mkfifo', [r('tree/pipe')]).exitCode, 0);

    final task = await run(TransferDirection.download, r('tree'), l('tree'), isDirectory: true);
    expect(task.status, TransferStatus.completed, reason: task.error);
    expect(task.skipped.map(p.basename), unorderedEquals(['zero', 'pipe']));
    expect(task.skippedNote, 'skipped 2 special files');
    expect(task.filesTotal, 3);
    expect(task.filesDone, 3);
    expect(task.totalBytes, 'alpha'.length * 2 + 'beta'.length, reason: 'a link counts with its target size');
    expect(File(l('tree/to-a.txt')).readAsStringSync(), 'alpha');
    expect(File(l('tree/sub/b.txt')).readAsStringSync(), 'beta');
    for (final name in ['zero', 'pipe', 'zero.part', 'pipe.part']) {
      expect(FileSystemEntity.typeSync(l('tree/$name'), followLinks: false), FileSystemEntityType.notFound);
    }
  });

  test('a single device is not downloaded', () async {
    Link(r('zero')).createSync('/dev/zero');
    final task = await run(TransferDirection.download, r('zero'), l('zero'));
    expect(task.status, TransferStatus.failed);
    expect(task.error, 'Not downloaded: zero is not a regular file.');
    expect(local.listSync(), isEmpty);
  });

  test('reading stops at the size the server gave', () async {
    // A regular file that reports a size of 0 but has content without end
    // of file in sight for a reader that trusted the stream instead.
    final task = await run(TransferDirection.download, '/proc/version', l('version'));
    expect(task.status, TransferStatus.completed, reason: task.error);
    expect(File(l('version')).lengthSync(), 0);
  }, skip: Platform.isLinux ? null : '/proc is Linux only');

  group('local links are never written through', () {
    late File victim;
    setUp(() {
      File(r('data.txt')).writeAsStringSync('from the server');
      victim = File(p.join(remote.path, 'victim.txt'))..writeAsStringSync('keep me');
    });

    test('at the partial file', () async {
      Link(l('data.txt.part')).createSync(victim.path);
      final task = await run(TransferDirection.download, r('data.txt'), l('data.txt'));
      expect(task.status, TransferStatus.failed);
      expect(task.error, 'Not written: data.txt.part is a link.');
      expect(victim.readAsStringSync(), 'keep me');
      expect(File(l('data.txt')).existsSync(), isFalse);
    });

    test('at the file itself', () async {
      Link(l('data.txt')).createSync(victim.path);
      final task = await run(TransferDirection.download, r('data.txt'), l('data.txt'));
      expect(task.status, TransferStatus.failed);
      expect(task.error, 'Not written: data.txt is a link.');
      expect(victim.readAsStringSync(), 'keep me');
      expect(FileSystemEntity.typeSync(l('data.txt'), followLinks: false), FileSystemEntityType.link);
    });

    test('at a folder', () async {
      Directory(r('tree')).createSync();
      File(r('tree/a.txt')).writeAsStringSync('alpha');
      final elsewhere = Directory(l('elsewhere'))..createSync();
      Link(l('tree')).createSync(elsewhere.path);
      final task = await run(TransferDirection.download, r('tree'), l('tree'), isDirectory: true);
      expect(task.status, TransferStatus.failed);
      expect(task.error, 'Not written: tree is a link.');
      expect(elsewhere.listSync(), isEmpty);
    });

    test('a partial file left by an earlier download is replaced', () async {
      File(l('data.txt.part')).writeAsStringSync('stale stale stale stale');
      final task = await run(TransferDirection.download, r('data.txt'), l('data.txt'));
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(File(l('data.txt')).readAsStringSync(), 'from the server');
      expect(File(l('data.txt.part')).existsSync(), isFalse);
    });
  });

  test('the server file mode is not copied', () async {
    File(r('tool')).writeAsStringSync('#!/bin/sh\n');
    // setuid, setgid, sticky, and writable by everyone.
    expect(Process.runSync('chmod', ['7777', r('tool')]).exitCode, 0);
    final task = await run(TransferDirection.download, r('tool'), l('tool'));
    expect(task.status, TransferStatus.completed, reason: task.error);
    final mode = File(l('tool')).statSync().mode;
    expect(mode & int.parse('7000', radix: 8), 0, reason: 'no setuid, setgid or sticky bit');
    expect(mode & int.parse('111', radix: 8), 0, reason: 'new files get the umask default, not the server mode');
  });

  group('folder transfers have limits', () {
    void nest(String root, int depth) {
      final dir = p.joinAll([root, for (var i = 1; i <= depth; i++) 'd$i']);
      Directory(dir).createSync(recursive: true);
      File(p.join(dir, 'f.txt')).writeAsStringSync('deep');
    }

    test('on depth, both ways', () async {
      final queue = TransferQueue(maxDepth: 3);
      nest(r('ok'), 3);
      nest(r('deep'), 4);
      nest(l('ok-up'), 3);
      nest(l('deep-up'), 4);

      var task = await run(TransferDirection.download, r('ok'), l('ok'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.completed, reason: task.error);
      task = await run(TransferDirection.download, r('deep'), l('deep'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.failed);
      expect(task.error, 'Stopped: folders are nested more than 3 levels deep.');

      task = await run(TransferDirection.upload, r('ok-up'), l('ok-up'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.completed, reason: task.error);
      task = await run(TransferDirection.upload, r('deep-up'), l('deep-up'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.failed);
      expect(task.error, 'Stopped: folders are nested more than 3 levels deep.');
      expect(File(r('deep-up/d1/d2/d3/d4/f.txt')).existsSync(), isFalse);
    });

    test('on the number of items, both ways', () async {
      final queue = TransferQueue(maxEntries: 5);
      for (final dir in [r('few'), r('many'), l('few-up'), l('many-up')]) {
        Directory(dir).createSync();
        final count = dir.contains('many') ? 6 : 5;
        for (var i = 0; i < count; i++) {
          File(p.join(dir, '$i.txt')).writeAsStringSync('$i');
        }
      }

      var task = await run(TransferDirection.download, r('few'), l('few'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.completed, reason: task.error);
      task = await run(TransferDirection.download, r('many'), l('many'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.failed);
      expect(task.error, 'Stopped: the folder holds more than 5 items.');
      expect(Directory(l('many')).listSync(), isEmpty);

      task = await run(TransferDirection.upload, r('few-up'), l('few-up'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.completed, reason: task.error);
      task = await run(TransferDirection.upload, r('many-up'), l('many-up'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.failed);
      expect(task.error, 'Stopped: the folder holds more than 5 items.');
      expect(Directory(r('many-up')).existsSync(), isFalse);
    });
  });
}

Future<void> _waitFor(bool Function() condition, {Duration timeout = const Duration(seconds: 30)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) throw TimeoutException('condition not met');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}
