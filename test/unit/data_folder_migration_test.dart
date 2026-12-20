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

  test('does nothing without an earlier database, and only once', () async {
    expect(await moveEarlierDataFolder(earlier: earlier, current: current), isFalse);
    write(current, AppIdentity.databaseFileName, 'db');
    write(earlier, 'notes.txt', 'no database here');
    expect(await moveEarlierDataFolder(earlier: earlier, current: current), isFalse);
    expect(read(current, AppIdentity.databaseFileName), 'db');
    expect(earlier.existsSync(), isTrue, reason: 'left alone');
  });
}
