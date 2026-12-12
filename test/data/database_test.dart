import 'dart:io';

import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:handu_connection_manager/app/configuration/app_identity.dart';
import 'package:handu_connection_manager/data/database/app_database.dart';
import 'package:handu_connection_manager/data/database/database_opener.dart';
import 'package:handu_connection_manager/data/migrations/migrations.dart';
import 'package:handu_connection_manager/data/repositories/drift_repositories.dart';

import 'generated/schema.dart';

void main() {
  late Directory dir;
  late File file;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('sw-dbt-');
    file = File(p.join(dir.path, AppIdentity.databaseFileName));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('migrations', () {
    test('a schema dump exists for the current version', () {
      expect(
        GeneratedHelper.versions,
        contains(AppMigrations.currentVersion),
        reason: 'run: dart run drift_dev schema dump / generate (DEVELOPMENT.md)',
      );
    });

    test('every released schema upgrades to the current one', () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      for (final from in GeneratedHelper.versions) {
        final connection = await verifier.startAt(from);
        final db = AppDatabase(connection);
        await verifier.migrateAndValidate(db, AppMigrations.currentVersion);
        await db.close();
      }
    });

    test('a database from a newer version is refused and left untouched', () async {
      final raw = sqlite3.open(file.path)..execute('CREATE TABLE connections (id TEXT); PRAGMA user_version = 99');
      raw.close();
      final db = AppDatabase(NativeDatabase(file));
      await expectLater(db.customSelect('SELECT 1').get(), throwsA(predicate((e) => '$e'.contains('newer'))));
      await db.close();
      final again = sqlite3.open(file.path);
      expect(again.select('PRAGMA user_version').first.values.first, 99);
      again.close();
    });
  });

  Future<void> writeSetting(DatabaseOpenResult r, String v) => DriftSettingsRepository(r.database).write('k', v);
  Future<String?> readSetting(DatabaseOpenResult r) => DriftSettingsRepository(r.database).read('k');

  test('data survives closing and reopening', () async {
    var r = await DatabaseOpener.open(dir);
    await writeSetting(r, 'v1');
    await r.database.close();
    r = await DatabaseOpener.open(dir);
    expect(r.recoveredFrom, isNull);
    expect(await readSetting(r), 'v1');
    expect(await r.database.integrityCheck(), isNull);
    await r.database.close();
  });

  test('a corrupt database is kept aside and replaced', () async {
    file.writeAsStringSync('this is not a database ' * 100);
    final r = await DatabaseOpener.open(dir);
    expect(r.recoveredFrom, isNotNull);
    expect(File(r.recoveredFrom!).readAsStringSync(), startsWith('this is not'));
    await writeSetting(r, 'ok');
    expect(await readSetting(r), 'ok');
    await r.database.close();
  });

  test('backup and restore; the replaced database is preserved', () async {
    var r = await DatabaseOpener.open(dir);
    await writeSetting(r, 'old');
    final backup = p.join(dir.path, "it's a backup.sqlite");
    await r.database.backupTo(backup);
    await writeSetting(r, 'new');
    await r.database.close();

    expect(DatabaseOpener.validateBackup(backup), isNull);
    File(backup).copySync(DatabaseOpener.pendingRestorePath(file.path));
    r = await DatabaseOpener.open(dir);
    expect(await readSetting(r), 'old');
    await r.database.close();
    expect(dir.listSync().where((f) => f.path.contains('.before-restore-')), isNotEmpty);
  });

  test('an invalid pending restore is ignored', () async {
    var r = await DatabaseOpener.open(dir);
    await writeSetting(r, 'keep');
    await r.database.close();
    File(DatabaseOpener.pendingRestorePath(file.path)).writeAsStringSync('junk' * 500);
    r = await DatabaseOpener.open(dir);
    expect(await readSetting(r), 'keep');
    await r.database.close();
    final foreign = p.join(dir.path, 'foreign.sqlite');
    sqlite3.open(foreign)
      ..execute('CREATE TABLE x (y)')
      ..close();
    expect(DatabaseOpener.validateBackup(foreign), isNotNull);
  });
}
