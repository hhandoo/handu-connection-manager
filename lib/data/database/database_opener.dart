import 'dart:io';

import 'package:drift/native.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../app/configuration/app_identity.dart';
import '../../core/logging/app_logger.dart';
import '../migrations/migrations.dart';
import 'app_database.dart';

final _log = Logger('database');

/// Result of opening the application database.
class DatabaseOpenResult {
  DatabaseOpenResult(this.database, this.file, {this.recoveredFrom, this.upgradeCopy});

  final AppDatabase database;
  final File file;

  /// When the previous database was unreadable it is moved aside and a new
  /// one is created; this is the path of the preserved corrupt file.
  final String? recoveredFrom;

  /// When the schema is about to be upgraded, the copy of the database taken
  /// first. It can be restored from the backup screen.
  final String? upgradeCopy;
}

/// Opens (and if necessary recovers) the SQLite database.
///
/// Recovery policy: a database that SQLite cannot open, or whose
/// `quick_check` fails, is renamed to `<name>.corrupt-<timestamp>` (never
/// deleted) and an empty database is created. The UI tells the user and
/// offers to restore a backup. A pending restore (written by the backup
/// screen) is swapped in before opening.
///
/// Upgrade policy: before a database of an older schema is opened (and so
/// migrated), a consistent copy is written next to it as
/// `<name>.pre-v<new version>-<timestamp>`; the [keptUpgradeCopies] newest
/// are kept. Migrations are forward-only, so going back to an older release
/// means restoring that copy.
class DatabaseOpener {
  const DatabaseOpener._();

  static const keptUpgradeCopies = 3;

  static String pendingRestorePath(String dbPath) => '$dbPath.restore-pending';

  static Future<DatabaseOpenResult> open(Directory dataDirectory) async {
    await dataDirectory.create(recursive: true);
    final file = File(p.join(dataDirectory.path, AppIdentity.databaseFileName));

    await _applyPendingRestore(file);

    String? recoveredFrom;
    if (await file.exists()) {
      final problem = _check(file.path);
      if (problem != null) {
        final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
        final aside = '${file.path}.corrupt-$stamp';
        _log.failure('Database failed integrity check; moving aside', context: {'problem': problem, 'movedTo': aside});
        await file.rename(aside);
        for (final suffix in ['-wal', '-shm']) {
          final f = File('${file.path}$suffix');
          if (await f.exists()) await f.rename('$aside$suffix');
        }
        recoveredFrom = aside;
      }
    }
    final upgradeCopy = recoveredFrom == null ? await _copyBeforeUpgrade(file) : null;

    final executor = NativeDatabase.createInBackground(
      file,
      setup: (db) {
        db.execute('PRAGMA journal_mode = WAL');
        db.execute('PRAGMA foreign_keys = ON');
        db.execute('PRAGMA busy_timeout = 5000');
      },
    );
    return DatabaseOpenResult(AppDatabase(executor), file, recoveredFrom: recoveredFrom, upgradeCopy: upgradeCopy);
  }

  /// Writes a copy of [file] when its schema is older than this build's, and
  /// removes all but the newest [keptUpgradeCopies] such copies. A failure is
  /// logged and does not stop the upgrade: migrations only add tables and run
  /// in a transaction.
  static Future<String?> _copyBeforeUpgrade(File file) async {
    if (!await file.exists()) return null;
    try {
      final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
      String? copy;
      try {
        final version = db.select('PRAGMA user_version').first.values.first as int;
        if (version == 0 || version >= AppMigrations.currentVersion) return null;
        final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
        copy = '${file.path}.pre-v${AppMigrations.currentVersion}-$stamp';
        db.execute('VACUUM INTO ?', [copy]);
        _log.event('Copied the database before upgrading it', {'from': version, 'to': AppMigrations.currentVersion});
      } finally {
        db.close();
      }
      await _pruneUpgradeCopies(file);
      return copy;
    } on Object catch (e) {
      _log.warn('Could not copy the database before upgrading it', error: e);
      return null;
    }
  }

  static Future<void> _pruneUpgradeCopies(File file) async {
    final prefix = '${p.basename(file.path)}.pre-v';
    final copies = <File>[];
    await for (final entry in file.parent.list()) {
      if (entry is File && p.basename(entry.path).startsWith(prefix)) copies.add(entry);
    }
    if (copies.length <= keptUpgradeCopies) return;
    final dated = [for (final f in copies) (f, await f.lastModified())]..sort((a, b) => a.$2.compareTo(b.$2));
    for (final (old, _) in dated.take(dated.length - keptUpgradeCopies)) {
      await old.delete();
    }
  }

  static Future<void> _applyPendingRestore(File file) async {
    final pending = File(pendingRestorePath(file.path));
    if (!await pending.exists()) return;
    final problem = _check(pending.path);
    if (problem != null) {
      _log.warn('Pending restore file is not a valid database; ignoring', context: {'problem': problem});
      await pending.rename('${pending.path}.invalid');
      return;
    }
    // Keep the current database with its WAL/SHM so un-checkpointed writes
    // are preserved in the aside copy.
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
    final aside = '${file.path}.before-restore-$stamp';
    if (await file.exists()) await file.rename(aside);
    for (final suffix in ['-wal', '-shm']) {
      final f = File('${file.path}$suffix');
      if (await f.exists()) await f.rename('$aside$suffix');
    }
    await pending.rename(file.path);
    _log.event('Restored database from backup');
  }

  /// Returns null when the file is a healthy SQLite database.
  static String? _check(String path) {
    try {
      final db = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        final result = db.select('PRAGMA quick_check');
        final value = result.isEmpty ? 'no result' : result.first.values.first.toString();
        return value == 'ok' ? null : value;
      } finally {
        db.close();
      }
    } on Object catch (e) {
      return e.toString();
    }
  }

  /// Validates a backup file before it is scheduled for restore.
  static String? validateBackup(String path) {
    final problem = _check(path);
    if (problem != null) return problem;
    try {
      final db = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        final version = db.select('PRAGMA user_version').first.values.first as int;
        final tables = db
            .select("SELECT name FROM sqlite_master WHERE type = 'table'")
            .map((r) => r['name'] as String)
            .toSet();
        if (!tables.contains('connections') || !tables.contains('known_hosts')) {
          return 'Not a Handu Connection Manager database';
        }
        if (version > AppMigrations.currentVersion) {
          return 'Backup was made by a newer version (schema v$version)';
        }
        return null;
      } finally {
        db.close();
      }
    } on Object catch (e) {
      return e.toString();
    }
  }
}
