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
  DatabaseOpenResult(this.database, this.file, {this.recoveredFrom});

  final AppDatabase database;
  final File file;

  /// When the previous database was unreadable it is moved aside and a new
  /// one is created; this is the path of the preserved corrupt file.
  final String? recoveredFrom;
}

/// Opens (and if necessary recovers) the SQLite database.
///
/// Recovery policy: a database that SQLite cannot open, or whose
/// `quick_check` fails, is renamed to `<name>.corrupt-<timestamp>` (never
/// deleted) and an empty database is created. The UI tells the user and
/// offers to restore a backup. A pending restore (written by the backup
/// screen) is swapped in before opening.
class DatabaseOpener {
  const DatabaseOpener._();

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

    final executor = NativeDatabase.createInBackground(
      file,
      setup: (db) {
        db.execute('PRAGMA journal_mode = WAL');
        db.execute('PRAGMA foreign_keys = ON');
        db.execute('PRAGMA busy_timeout = 5000');
      },
    );
    return DatabaseOpenResult(AppDatabase(executor), file, recoveredFrom: recoveredFrom);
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
