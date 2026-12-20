import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/configuration/app_identity.dart';
import 'package:handu_link/data/migrations/data_folder_migration.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late Directory earlier;
  late Directory current;

  setUp(() {
    root = Directory.systemTemp.createTempSync('handu-data-');
    current = Directory(p.join(root.path, 'handuLINK'));
    earlier = earlierWindowsDataFolder(current);
  });
  tearDown(() => root.deleteSync(recursive: true));

  void write(Directory d, String name, String text) {
    File(p.join(d.path, name))
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  String read(Directory d, String name) => File(p.join(d.path, name)).readAsStringSync();

  test('the earlier folder sits next to the current one', () {
    expect(p.dirname(earlier.path), root.path);
    expect(p.equals(earlier.path, current.path), isFalse);
  });

  test('moves the earlier data, secrets and logs into an empty current folder', () async {
    write(earlier, AppIdentity.databaseFileName, 'old db');
    write(earlier, 'flutter_secure_storage.dat', 'secrets');
    write(earlier, p.join('logs', 'a.log'), 'log');

    expect(await moveEarlierDataFolder(earlier: earlier, current: current), isTrue);
    expect(read(current, AppIdentity.databaseFileName), 'old db');
    expect(read(current, 'flutter_secure_storage.dat'), 'secrets');
    expect(read(current, p.join('logs', 'a.log')), 'log');
    expect(earlier.existsSync(), isFalse);
  });

  test('sets aside, never deletes, a database the newer release already made', () async {
    write(earlier, AppIdentity.databaseFileName, 'old db');
    write(current, AppIdentity.databaseFileName, 'empty db');
    write(current, 'flutter_secure_storage.dat', 'new secrets');

    final now = DateTime.utc(2026, 12, 20, 8, 30, 15);
    expect(await moveEarlierDataFolder(earlier: earlier, current: current, now: now), isTrue);
    expect(read(current, AppIdentity.databaseFileName), 'old db');
    final aside = Directory(p.join(current.path, 'set-aside-20261220083015'));
    expect(read(aside, AppIdentity.databaseFileName), 'empty db');
    expect(read(aside, 'flutter_secure_storage.dat'), 'new secrets');
  });

  Map<String, String> contents(Directory d) => {
    if (d.existsSync())
      for (final f in d.listSync(recursive: true).whereType<File>())
        p.relative(f.path, from: d.path): f.readAsStringSync(),
  };

  void writeEarlierRelease() {
    write(earlier, AppIdentity.databaseFileName, 'old db');
    write(earlier, '${AppIdentity.databaseFileName}-wal', 'wal');
    write(earlier, '${AppIdentity.databaseFileName}-shm', 'shm');
    write(earlier, 'flutter_secure_storage.dat', 'secrets');
    write(earlier, p.join('logs', 'a.log'), 'log');
  }

  /// Renames as the real thing does, but fails on the [failAt]th call.
  Future<FileSystemEntity> Function(FileSystemEntity, String) failingRename(int failAt, List<String> calls) =>
      (entity, to) async {
        calls.add(p.basename(entity.path));
        if (calls.length == failAt) throw const FileSystemException('Locked by another program');
        return entity.rename(to);
      };

  test('the database moves last, so it marks the earlier folder until everything else has moved', () async {
    writeEarlierRelease();
    final calls = <String>[];
    expect(await moveEarlierDataFolder(earlier: earlier, current: current, rename: failingRename(0, calls)), isTrue);
    final db = AppIdentity.databaseFileName;
    expect(calls.last, db);
    expect(calls.sublist(calls.length - 3, calls.length - 1), unorderedEquals(['$db-wal', '$db-shm']));
  });

  for (final failAt in [1, 2, 3, 4, 5]) {
    test('a move that fails at entry $failAt puts everything back, and the next start finishes it', () async {
      writeEarlierRelease();
      final before = contents(earlier);
      await expectLater(
        moveEarlierDataFolder(earlier: earlier, current: current, rename: failingRename(failAt, [])),
        throwsA(isA<FileSystemException>()),
      );
      expect(contents(earlier), before, reason: 'nothing is left behind in the new folder');
      expect(contents(current), isEmpty);

      expect(await moveEarlierDataFolder(earlier: earlier, current: current), isTrue);
      expect(contents(current), before, reason: 'the secrets sit next to the database');
      expect(earlier.existsSync(), isFalse);
    });
  }

  test('a failed move puts aside files back too', () async {
    writeEarlierRelease();
    write(current, AppIdentity.databaseFileName, 'empty db');
    write(current, 'flutter_secure_storage.dat', 'new secrets');
    final earlierBefore = contents(earlier);
    final currentBefore = contents(current);
    await expectLater(
      // The two entries of the current folder are set aside first.
      moveEarlierDataFolder(earlier: earlier, current: current, rename: failingRename(4, [])),
      throwsA(isA<FileSystemException>()),
    );
    expect(contents(earlier), earlierBefore);
    expect(contents(current), currentBefore);
    expect(current.listSync().where((e) => p.basename(e.path).startsWith('set-aside-')), isEmpty);
  });

  test('does nothing without an earlier database, and only once', () async {
    expect(await moveEarlierDataFolder(earlier: earlier, current: current), isFalse);
    write(current, AppIdentity.databaseFileName, 'db');
    write(earlier, 'notes.txt', 'no database here');
    expect(await moveEarlierDataFolder(earlier: earlier, current: current), isFalse);
    expect(read(current, AppIdentity.databaseFileName), 'db');
    expect(earlier.existsSync(), isTrue, reason: 'left alone');
  });
}
