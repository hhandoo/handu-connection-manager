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
    expect(task.skipped.map((s) => p.basename(s.path)), unorderedEquals(['zero', 'pipe']));
    expect(task.skipped.map((s) => s.reason), everyElement(TransferTask.notRegularFile));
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

  group('a name this computer cannot take is skipped, not the whole folder', () {
    test('on any system', () async {
      // Shown as "notesexe.txt", but an .exe.
      const disguised = 'notes\u202Etxt.exe';
      Directory(r('tree/hidden\u202Edir')).createSync(recursive: true);
      File(r('tree/hidden\u202Edir/in.txt')).writeAsStringSync('inside');
      File(r('tree/ok.txt')).writeAsStringSync('fine');
      File(r('tree/$disguised')).writeAsStringSync('MZ');

      final task = await run(TransferDirection.download, r('tree'), l('tree'), isDirectory: true);
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(File(l('tree/ok.txt')).readAsStringSync(), 'fine');
      expect(Directory(l('tree')).listSync().map((e) => p.basename(e.path)), ['ok.txt']);
      expect(task.skipped.map((s) => p.basename(s.path)), unorderedEquals([disguised, 'hidden\u202Edir']));
      expect(task.skipped.map((s) => s.reason), everyElement(contains('text direction character')));
      expect(task.skippedNote, 'skipped 2 items');
      expect((task.filesTotal, task.filesDone), (1, 1));
    });

    test('with the rules of Windows', () async {
      Directory(r('tree')).createSync();
      for (final name in ['ok.txt', 'aux.c', 'con.txt', 'a:b', 'x.']) {
        File(r('tree/$name')).writeAsStringSync(name);
      }
      final queue = TransferQueue(localContext: p.windows);
      final task = await run(TransferDirection.download, r('tree'), l('tree'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(task.skipped.map((s) => p.basename(s.path)), unorderedEquals(['aux.c', 'con.txt', 'a:b', 'x.']));
      expect(task.skipped.firstWhere((s) => s.path.endsWith('aux.c')).reason, contains('reserved device name'));
      expect(task.skippedDetails(limit: 1), matches(RegExp(r'^\S+: .+\nand 3 more$')));
      // Joined the Windows way, which on this system is one odd name.
      expect(File(p.windows.join(l('tree'), 'ok.txt')).readAsStringSync(), 'ok.txt');
      expect(task.filesDone, 1);
    });
  });

  group('two server names this computer takes for one', () {
    void makeTree() {
      Directory(r('tree/Src')).createSync(recursive: true);
      File(r('tree/Makefile')).writeAsStringSync('upper');
      File(r('tree/makefile')).writeAsStringSync('lower');
      File(r('tree/Src/a.txt')).writeAsStringSync('in Src');
      File(r('tree/src')).writeAsStringSync('a file named like the folder');
    }

    test('are both saved where names are told apart by case', () async {
      makeTree();
      final task = await run(TransferDirection.download, r('tree'), l('tree'), isDirectory: true);
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(task.skipped, isEmpty);
      expect(File(l('tree/Makefile')).readAsStringSync(), 'upper');
      expect(File(l('tree/makefile')).readAsStringSync(), 'lower');
      expect(File(l('tree/src')).existsSync(), isTrue);
    });

    test('keep the first and skip the other where they are not', () async {
      makeTree();
      final task = await run(
        TransferDirection.download,
        r('tree'),
        l('tree'),
        isDirectory: true,
        queue: _CaseBlindQueue(),
      );
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(File(l('tree/Makefile')).readAsStringSync(), 'upper', reason: 'never replaced by the other one');
      expect(File(l('tree/makefile')).existsSync(), isFalse);
      expect(File(l('tree/src')).existsSync(), isFalse, reason: 'the folder Src is there');
      expect(File(l('tree/Src/a.txt')).readAsStringSync(), 'in Src');
      expect(task.skipped.map((s) => p.basename(s.path)), unorderedEquals(['makefile', 'src']));
      expect(task.skipped.first.reason, contains('same name'));
      expect((task.filesTotal, task.filesDone), (2, 2));
    });

    test('still replace a file that was there before', () async {
      makeTree();
      Directory(l('tree')).createSync();
      File(l('tree/Makefile')).writeAsStringSync('old');
      final task = await run(TransferDirection.download, r('tree'), l('tree'), isDirectory: true);
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(File(l('tree/Makefile')).readAsStringSync(), 'upper');
    });
  });

  group('a file only its owner may read stays so', () {
    late int usual;
    setUp(() {
      // What a new file gets here, and on the server, which runs as this
      // user with the same umask.
      final probe = File(l('probe'))..writeAsStringSync('');
      usual = probe.statSync().mode & 0x1FF;
      probe.deleteSync();
      expect(usual & 0x3F, isNot(0), reason: 'needs a umask that lets others read new files');
    });

    int mode(String path) => File(path).statSync().mode & 0x1FF;
    void chmod(String path, String mode) => expect(Process.runSync('chmod', [mode, path]).exitCode, 0);

    test('when downloaded', () async {
      File(r('id_ed25519')).writeAsStringSync('secret');
      chmod(r('id_ed25519'), '600');
      File(r('notes.txt')).writeAsStringSync('public');
      chmod(r('notes.txt'), '640');
      var task = await run(TransferDirection.download, r('id_ed25519'), l('id_ed25519'));
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(mode(l('id_ed25519')), int.parse('600', radix: 8));
      task = await run(TransferDirection.download, r('notes.txt'), l('notes.txt'));
      expect(mode(l('notes.txt')), usual, reason: 'readable by the group on the server: not made private');
    });

    test('when uploaded as a new file, and an existing file keeps its mode', () async {
      File(l('.env')).writeAsStringSync('TOKEN=x');
      chmod(l('.env'), '600');
      var task = await run(TransferDirection.upload, r('.env'), l('.env'));
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(mode(r('.env')), int.parse('600', radix: 8));

      File(r('shared.env')).writeAsStringSync('old');
      chmod(r('shared.env'), '644');
      task = await run(TransferDirection.upload, r('shared.env'), l('.env'));
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(File(r('shared.env')).readAsStringSync(), 'TOKEN=x');
      expect(mode(r('shared.env')), int.parse('644', radix: 8), reason: 'only a file the upload creates');
    });

    test('in a folder, with one chmod for many files', () async {
      Directory(r('home/.ssh')).createSync(recursive: true);
      chmod(r('home/.ssh'), '700');
      for (var i = 0; i < 20; i++) {
        File(r('home/.ssh/key$i')).writeAsStringSync('$i');
        chmod(r('home/.ssh/key$i'), '600');
      }
      File(r('home/.env')).writeAsStringSync('TOKEN=x');
      chmod(r('home/.env'), '600');
      File(r('home/readme')).writeAsStringSync('hello');
      chmod(r('home/readme'), '644');
      final queue = _CountingQueue();
      final task = await run(TransferDirection.download, r('home'), l('home'), isDirectory: true, queue: queue);
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(Directory(l('home/.ssh')).statSync().mode & 0x1FF, int.parse('700', radix: 8));
      for (var i = 0; i < 20; i++) {
        expect(mode(l('home/.ssh/key$i')), int.parse('600', radix: 8));
      }
      expect(mode(l('home/.env')), int.parse('600', radix: 8));
      expect(mode(l('home/readme')), usual);
      expect(queue.calls, lessThanOrEqualTo(3), reason: 'not one process per file');
    });

    test('and nothing is changed where modes mean nothing', () async {
      File(r('secret')).writeAsStringSync('s');
      chmod(r('secret'), '600');
      File(l('up')).writeAsStringSync('u');
      chmod(l('up'), '600');
      final queue = TransferQueue(keepPrivateModes: false);
      var task = await run(TransferDirection.download, r('secret'), l('secret'), queue: queue);
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(mode(l('secret')), usual);
      task = await run(TransferDirection.upload, r('up'), l('up'), queue: queue);
      expect(task.status, TransferStatus.completed, reason: task.error);
      expect(mode(r('up')), usual);
    });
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

/// Sees the local file system as one that ignores letter case, as Windows
/// and macOS do by default.
class _CaseBlindQueue extends TransferQueue {
  @override
  Future<bool> localExists(String path) async {
    final dir = Directory(p.dirname(path));
    if (!dir.existsSync()) return false;
    final name = p.basename(path).toLowerCase();
    return dir.listSync().any((e) => p.basename(e.path).toLowerCase() == name);
  }
}

/// Counts how often permissions are changed here.
class _CountingQueue extends TransferQueue {
  int calls = 0;

  @override
  Future<void> restrict(List<String> paths) {
    calls++;
    return super.restrict(paths);
  }
}

Future<void> _waitFor(bool Function() condition, {Duration timeout = const Duration(seconds: 30)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) throw TimeoutException('condition not met');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}
