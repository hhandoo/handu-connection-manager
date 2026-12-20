import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../app/configuration/app_identity.dart';
import '../../core/logging/app_logger.dart';
import '../../core/security/private_files.dart';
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
/// means restoring that copy. Of the `.corrupt-` and `.before-restore-`
/// copies, the [keptAsideCopies] newest of each are kept.
///
/// A backup is restored only if it holds the app's own tables and indexes and
/// nothing else (no triggers or views, which would run inside the app), and
/// databases are opened with `trusted_schema` off.
///
/// On Linux and macOS the data folder and its files are made readable by the
/// user alone each time it is opened.
class DatabaseOpener {
  const DatabaseOpener._();

  static const keptUpgradeCopies = 3;
  static const keptAsideCopies = 3;

  static String pendingRestorePath(String dbPath) => '$dbPath.restore-pending';

  static Future<DatabaseOpenResult> open(Directory dataDirectory) async {
    await dataDirectory.create(recursive: true);
    await PrivateFiles.restrict([dataDirectory.path], recursive: true);
    final file = File(p.join(dataDirectory.path, AppIdentity.databaseFileName));

    await _applyPendingRestore(file);

    String? recoveredFrom;
    if (await file.exists()) {
      // On another isolate: checking a large database takes a while, and the
      // splash screen keeps animating meanwhile.
      final path = file.path;
      final problem = await Isolate.run(() => _check(path), debugName: 'Checking the database');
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
    for (final marker in ['.corrupt-', '.before-restore-']) {
      await _pruneAsideCopies(file, marker);
    }
    final upgradeCopy = recoveredFrom == null ? await _copyBeforeUpgrade(file) : null;

    final executor = NativeDatabase.createInBackground(
      file,
      setup: (db) {
        // Code in the schema (defaults, CHECK constraints, indexes) may only
        // call functions without side effects.
        db.execute('PRAGMA trusted_schema = OFF');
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
      final path = file.path;
      final copied = await Isolate.run(() => _copyIfOlder(path), debugName: 'Copying the database');
      if (copied == null) return null;
      final (:copy, :from) = copied;
      _log.event('Copied the database before upgrading it', {'from': from, 'to': AppMigrations.currentVersion});
      await PrivateFiles.restrict([copy]);
      await _pruneUpgradeCopies(file);
      return copy;
    } on Object catch (e) {
      _log.warn('Could not copy the database before upgrading it', error: e);
      return null;
    }
  }

  /// Copies the database at [path] when its schema is older than this
  /// build's. Synchronous SQLite: runs on another isolate.
  static ({String copy, int from})? _copyIfOlder(String path) {
    final db = _openReadOnly(path);
    try {
      final version = db.select('PRAGMA user_version').first.values.first as int;
      if (version == 0 || version >= AppMigrations.currentVersion) return null;
      final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
      final copy = '$path.pre-v${AppMigrations.currentVersion}-$stamp';
      db.execute('VACUUM INTO ?', [copy]);
      return (copy: copy, from: version);
    } finally {
      db.close();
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

  /// Removes all but the newest [keptAsideCopies] copies named
  /// `<database><marker><time>`, with their `-wal` and `-shm` files. The time
  /// is UTC in ISO form, so names sort by age.
  static Future<void> _pruneAsideCopies(File file, String marker) async {
    try {
      final prefix = '${p.basename(file.path)}$marker';
      final byCopy = <String, List<File>>{};
      await for (final entry in file.parent.list(followLinks: false)) {
        final name = p.basename(entry.path);
        if (entry is! File || !name.startsWith(prefix)) continue;
        final base = name.endsWith('-wal') || name.endsWith('-shm') ? name.substring(0, name.length - 4) : name;
        byCopy.putIfAbsent(base, () => []).add(entry);
      }
      if (byCopy.length <= keptAsideCopies) return;
      final names = byCopy.keys.toList()..sort();
      for (final old in names.take(names.length - keptAsideCopies)) {
        for (final f in byCopy[old]!) {
          await f.delete();
        }
      }
    } on Object catch (e) {
      _log.warn('Could not remove old copies of the database', error: e);
    }
  }

  static Future<void> _applyPendingRestore(File file) async {
    final pending = File(pendingRestorePath(file.path));
    if (!await pending.exists()) return;
    final problem = validateBackup(pending.path);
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

  static Database _openReadOnly(String path) {
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      db.execute('PRAGMA trusted_schema = OFF');
    } on Object {
      db.close();
      rethrow;
    }
    return db;
  }

  /// Returns null when the file is a healthy SQLite database.
  static String? _check(String path) {
    try {
      final db = _openReadOnly(path);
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

  /// The tables and indexes this version's schema creates, by name. Every
  /// earlier schema has a subset of them.
  static final Set<String> schemaNames = () {
    // A throwaway instance, never opened, only to list the schema. Drift
    // would warn about a second instance of the database class.
    final quiet = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(NativeDatabase.memory());
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = quiet;
    try {
      return {for (final entity in db.allSchemaEntities) entity.entityName};
    } finally {
      unawaited(db.close());
    }
  }();

  /// Tables SQLite itself may add (AUTOINCREMENT, ANALYZE / PRAGMA optimize).
  static final _sqliteTable = RegExp(r'^sqlite_(sequence|stat[1-4])$');

  /// Validates a backup file before it is scheduled for restore, and again
  /// before it replaces the database. Returns the problem, or null.
  static String? validateBackup(String path) {
    final problem = _check(path);
    if (problem != null) return problem;
    try {
      final db = _openReadOnly(path);
      try {
        final version = db.select('PRAGMA user_version').first.values.first as int;
        final entries = db.select('SELECT type, name, tbl_name FROM sqlite_master');
        final tables = {
          for (final r in entries)
            if (r['type'] == 'table') r['name'] as String,
        };
        if (version < 1 || !tables.contains('connections') || !tables.contains('known_hosts')) {
          return 'Not a ${AppIdentity.name} database';
        }
        if (version > AppMigrations.currentVersion) {
          return 'Backup was made by a newer version (schema v$version)';
        }
        for (final r in entries) {
          final type = r['type'] as String?;
          final name = r['name'] as String? ?? '';
          final table = r['tbl_name'] as String? ?? '';
          final known = switch (type) {
            'table' => schemaNames.contains(name) || _sqliteTable.hasMatch(name),
            // Indexes SQLite makes for UNIQUE and PRIMARY KEY constraints.
            'index' =>
              schemaNames.contains(name) ||
                  (schemaNames.contains(table) && name.startsWith('sqlite_autoindex_${table}_')),
            _ => false, // triggers and views
          };
          if (!known) return 'The backup contains a $type "$name" that ${AppIdentity.name} does not create';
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
