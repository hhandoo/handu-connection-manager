import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// Schema migration steps.
///
/// Version history:
///   1 — initial schema (connections, groups, credentials, keys, known hosts,
///       history, forwards, snippets, terminal profiles, settings).
///   2 — activity history, jobs and job logs, monitoring samples, saved
///       non-SSH endpoints; `connections.execution_policy` (what the app
///       may run on a server without a terminal), 'approval' for existing
///       rows. Adds tables and that one column; no v1 row is rewritten.
///   3 — saved SFTP servers in a table of their own, independent of SSH
///       connections. Adds one table and its index; no row is rewritten.
///
/// Rules: steps only add tables, columns and indexes; a version that has
/// been merged is never edited, a change gets a new version. Before an
/// upgrade `DatabaseOpener` keeps a copy of the old database.
///
/// To add version N+1: change the tables, bump [currentVersion], add a
/// `case N:` block below that migrates from N to N+1, regenerate the code,
/// dump the schema and regenerate the test helpers (DEVELOPMENT.md →
/// Database migrations). test/data/database_test.dart then checks that
/// every released schema upgrades to the new one.
class AppMigrations {
  const AppMigrations._();

  static const currentVersion = 3;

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
      case 1:
        for (final table in <TableInfo<Table, Object?>>[
          db.activityEvents,
          db.jobs,
          db.jobLogs,
          db.metricSamples,
          db.endpoints,
        ]) {
          await m.createTable(table);
        }
        for (final index in [
          db.idxActivityAt,
          db.idxActivityCategory,
          db.idxActivityConnection,
          db.idxJobsState,
          db.idxJobsCreated,
          db.idxJobLogsJob,
          db.idxJobLogsAt,
          db.idxMetricsConnection,
          db.idxMetricsAt,
          db.idxEndpointsGroup,
        ]) {
          await m.createIndex(index);
        }
        await m.addColumn(db.connections, db.connections.executionPolicy);
      case 2:
        await m.createTable(db.sftpConnections);
        await m.createIndex(db.idxSftpConnectionsGroup);
      default:
        throw StateError('No migration path from schema v$version');
    }
  }
}
