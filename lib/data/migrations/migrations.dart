import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Schema migration steps.
///
/// Version history:
///   1 — initial schema (connections, groups, credentials, keys, known hosts,
///       history, forwards, snippets, terminal profiles, settings).
///
/// To add version N+1: change the tables, bump [currentVersion], add a
/// `case N:` block below that migrates from N to N+1, run
/// `dart run drift_dev make-migrations` to dump the schema and regenerate
/// the migration test helpers, then extend test/data/migration_test.dart.
class AppMigrations {
  const AppMigrations._();

  static const currentVersion = 1;

  static Future<void> run(AppDatabase db, Migrator m, int from, int to) async {
    if (from > to) {
      throw StateError(
        'Database schema v$from is newer than this build supports (v$to). '
        'Update the application or restore a backup.',
      );
    }
    // Each step runs inside the migration transaction drift opens.
    for (var version = from; version < to; version++) {
      await _step(db, m, version);
    }
  }

  /// Migrates from [version] to version + 1.
  static Future<void> _step(AppDatabase db, Migrator m, int version) async {
    switch (version) {
      // case 1: await m.addColumn(db.connections, db.connections.newColumn);
      default:
        throw StateError('No migration path from schema v$version');
    }
  }
}
