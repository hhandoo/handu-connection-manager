import 'dart:io';

import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show Database, sqlite3;
import 'package:handu_link/app/configuration/app_identity.dart';
import 'package:handu_link/data/database/app_database.dart';
import 'package:handu_link/data/database/database_opener.dart';
import 'package:handu_link/data/migrations/migrations.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/data/repositories/drift_repositories.dart';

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

    test('upgrading from v1 keeps every row of every table', () async {
      final schema = await SchemaVerifier(GeneratedHelper()).schemaAt(1);
      _insertV1Rows(schema.rawDatabase);
      final db = AppDatabase(schema.newConnection());
      final connections = await DriftConnectionRepository(db).getAll();
      expect(connections.single.name, 'web-1');
      expect(connections.single.groupId, 'g1');
      expect(connections.single.credentialId, 'c1');
      expect(connections.single.tags, ['prod']);
      expect(connections.single.executionPolicy, ExecutionPolicy.approval);
      expect((await DriftGroupRepository(db).getAll()).single.name, 'Servers');
      expect((await DriftCredentialRepository(db).getAll()).single.label, 'deploy password');
      expect((await DriftSshKeyRepository(db).getAll()).single.fingerprint, 'SHA256:abc');
      expect((await DriftKnownHostRepository(db).getAll()).single.hostPattern, 'web-1.lan');
      expect((await DriftSessionHistoryRepository(db).forConnection('srv')).single.outcome.name, 'connected');
      expect((await DriftPortForwardRepository(db).getAll()).single.bindPort, 8080);
      expect((await DriftSnippetRepository(db).getAll()).single.command, 'uptime');
      expect((await DriftTerminalProfileRepository(db).getAll()).single.name, 'Mono');
      expect(await DriftSettingsRepository(db).read('k'), 'v');
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.data.values.single, AppMigrations.currentVersion);
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
      // The new tables work and link to the old rows.
      await DriftActivityRepository(db).add(
        ActivityEvent(
          at: DateTime(2026),
          category: ActivityCategory.connection,
          action: 'connect',
          outcome: ActivityOutcome.success,
          summary: 'ok',
          connectionId: 'srv',
        ),
      );
      expect(await DriftActivityRepository(db).count(), 1);
      // So does the new column: the policy is stored and read back.
      final repo = DriftConnectionRepository(db);
      await repo.upsert(connections.single.copyWith(executionPolicy: ExecutionPolicy.readOnly));
      expect((await repo.getById('srv'))?.executionPolicy, ExecutionPolicy.readOnly);
      await db.close();
    });

    test('an older database is copied before it is upgraded; three copies are kept', () async {
      final schema = await SchemaVerifier(GeneratedHelper()).schemaAt(1);
      _insertV1Rows(schema.rawDatabase);
      schema.rawDatabase.execute('VACUUM INTO ?', [file.path]);
      for (var i = 0; i < 3; i++) {
        File('${file.path}.pre-v2-old$i')
          ..writeAsStringSync('old copy $i')
          ..setLastModifiedSync(DateTime(2020, 1, 1 + i));
      }

      final r = await DatabaseOpener.open(dir);
      final copyPath = r.upgradeCopy;
      expect(copyPath, isNotNull);
      final copy = sqlite3.open(copyPath!);
      expect(copy.select('PRAGMA user_version').first.values.first, 1, reason: 'the copy is the old schema');
      expect(copy.select("SELECT value FROM app_settings WHERE key = 'k'").first['value'], 'v');
      copy.close();
      expect(DatabaseOpener.validateBackup(copyPath), isNull, reason: 'it can be restored from the backup screen');

      expect(await DriftSettingsRepository(r.database).read('k'), 'v', reason: 'the upgraded database keeps the data');
      await r.database.close();
      final copies = dir.listSync().map((f) => p.basename(f.path)).where((n) => n.contains('.pre-v')).toList();
      expect(copies, hasLength(DatabaseOpener.keptUpgradeCopies));
      expect(copies, contains(p.basename(copyPath)));
      expect(copies, isNot(contains('${AppIdentity.databaseFileName}.pre-v2-old0')), reason: 'the oldest went');

      final again = await DatabaseOpener.open(dir);
      expect(again.upgradeCopy, isNull, reason: 'no copy when nothing is upgraded');
      await again.database.close();
    });

    test('a new database is not copied', () async {
      final r = await DatabaseOpener.open(dir);
      expect(r.upgradeCopy, isNull);
      await r.database.close();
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

  group('a backup to restore', () {
    late String backup;
    setUp(() async {
      final r = await DatabaseOpener.open(dir);
      await writeSetting(r, 'old');
      backup = p.join(dir.path, 'backup.sqlite');
      await r.database.backupTo(backup);
      await r.database.close();
    });

    String? tampered(String sql) {
      final copy = p.join(dir.path, 'tampered-${sql.hashCode}.sqlite');
      File(backup).copySync(copy);
      sqlite3.open(copy)
        ..execute(sql)
        ..close();
      return DatabaseOpener.validateBackup(copy);
    }

    test('holds the app\'s own tables and indexes and nothing else', () {
      expect(DatabaseOpener.validateBackup(backup), isNull);
      // A trigger that would send the next generated key as a password.
      expect(
        tampered(
          'CREATE TRIGGER t AFTER INSERT ON ssh_keys BEGIN '
          'UPDATE credentials SET secret_ref = NEW.private_key_ref; END',
        ),
        contains('trigger "t"'),
      );
      expect(tampered('CREATE VIEW v AS SELECT * FROM credentials'), contains('view "v"'));
      expect(tampered('CREATE TABLE extra (x)'), contains('table "extra"'));
      expect(tampered('CREATE INDEX idx_extra ON connections (name)'), contains('index "idx_extra"'));
      expect(tampered('PRAGMA user_version = 0'), isNotNull);
      expect(tampered('ANALYZE'), isNull, reason: 'SQLite\'s own statistics are fine');
    });

    test('with a trigger is refused at start-up too', () async {
      File(backup).copySync(DatabaseOpener.pendingRestorePath(file.path));
      sqlite3.open(DatabaseOpener.pendingRestorePath(file.path))
        ..execute('CREATE TRIGGER t AFTER INSERT ON ssh_keys BEGIN SELECT 1; END')
        ..close();
      final r = await DatabaseOpener.open(dir);
      expect(File('${DatabaseOpener.pendingRestorePath(file.path)}.invalid').existsSync(), isTrue);
      await writeSetting(r, 'current');
      expect(await readSetting(r), 'current');
      await r.database.close();
    });
  });

  test('the allowed names are the schema\'s, and databases open with trusted_schema off', () async {
    final r = await DatabaseOpener.open(dir);
    final rows = await r.database.customSelect("SELECT name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%'").get();
    expect(rows.map((row) => row.read<String>('name')).toSet(), DatabaseOpener.schemaNames);
    final trusted = await r.database.customSelect('PRAGMA trusted_schema').getSingle();
    expect(trusted.data.values.single, 0);
    await r.database.close();
  });

  test('only the newest copies set aside are kept', () async {
    for (final marker in ['corrupt', 'before-restore']) {
      for (var i = 1; i <= 5; i++) {
        File('${file.path}.$marker-2026-0$i-01T00-00-00.000Z').writeAsStringSync('copy');
        File('${file.path}.$marker-2026-0$i-01T00-00-00.000Z-wal').writeAsStringSync('wal');
      }
    }
    final r = await DatabaseOpener.open(dir);
    await r.database.close();
    for (final marker in ['corrupt', 'before-restore']) {
      final left = dir.listSync().map((f) => p.basename(f.path)).where((n) => n.contains('.$marker-')).toList()..sort();
      expect(left, hasLength(DatabaseOpener.keptAsideCopies * 2), reason: marker);
      expect(left.first, contains('$marker-2026-03-01'), reason: 'the oldest two went, with their -wal files');
    }
  });

  test('with few or no copies set aside, opening warns of nothing', () async {
    File('${file.path}.corrupt-2026-01-01T00-00-00.000Z').writeAsStringSync('copy');
    final warnings = <LogRecord>[];
    final sub = Logger.root.onRecord.where((r) => r.level >= Level.WARNING).listen(warnings.add);
    addTearDown(sub.cancel);
    for (var i = 0; i < 2; i++) {
      final r = await DatabaseOpener.open(dir);
      await r.database.close();
    }
    expect(warnings.map((w) => w.message), isEmpty);
    expect(File('${file.path}.corrupt-2026-01-01T00-00-00.000Z').existsSync(), isTrue);
  });

  test('the data folder and its files are private to the user', () async {
    int mode(String path) => FileStat.statSync(path).mode & 0x1ff;
    Process.runSync('chmod', ['755', dir.path]);
    File(p.join(dir.path, 'left-by-an-older-version.log')).writeAsStringSync('x');
    Process.runSync('chmod', ['644', p.join(dir.path, 'left-by-an-older-version.log')]);
    final r = await DatabaseOpener.open(dir);
    await writeSetting(r, 'x');
    final backup = p.join(dir.path, 'backup.sqlite');
    await r.database.backupTo(backup);
    await r.database.close();
    expect(mode(dir.path), 0x1c0, reason: '0700');
    expect(mode(p.join(dir.path, 'left-by-an-older-version.log')), 0x180, reason: '0600');
    expect(mode(backup), 0x180, reason: '0600');
  }, skip: Platform.isLinux || Platform.isMacOS ? false : 'Only Linux and macOS change permissions');
}

/// One row in every v1 table, inserted the way version 1 wrote them.
void _insertV1Rows(Database db) {
  const t = 1767225600; // 2026-01-01, seconds as Drift stores them
  db.execute('''
    INSERT INTO connection_groups (id, name) VALUES ('g1', 'Servers');
    INSERT INTO credentials (id, label, username, secret_ref, created_at, updated_at)
      VALUES ('c1', 'deploy password', 'deploy', 'cred-ref-1', $t, $t);
    INSERT INTO ssh_keys (id, label, algorithm, public_key, fingerprint, encrypted, private_key_ref, created_at, updated_at)
      VALUES ('k1', 'laptop', 'ssh-ed25519', 'AAAA', 'SHA256:abc', 0, 'key-ref-1', $t, $t);
    INSERT INTO terminal_profiles (id, name, config) VALUES ('tp1', 'Mono', '{}');
    INSERT INTO connections (id, name, host, username, group_id, tags, auth_method, credential_id, created_at, updated_at)
      VALUES ('srv', 'web-1', 'web-1.lan', 'deploy', 'g1', '["prod"]', 'password', 'c1', $t, $t);
    INSERT INTO known_hosts (id, host_pattern, key_type, fingerprint, created_at)
      VALUES ('kh1', 'web-1.lan', 'ssh-ed25519', 'SHA256:host', $t);
    INSERT INTO session_history (id, connection_id, host, port, username, started_at, outcome)
      VALUES ('h1', 'srv', 'web-1.lan', 22, 'deploy', $t, 'connected');
    INSERT INTO port_forwards (id, connection_id, type, bind_host, bind_port, created_at)
      VALUES ('f1', 'srv', 'local', '127.0.0.1', 8080, $t);
    INSERT INTO snippets (id, name, command, created_at, updated_at) VALUES ('s1', 'Uptime', 'uptime', $t, $t);
    INSERT INTO app_settings (key, value) VALUES ('k', 'v');
  ''');
}
