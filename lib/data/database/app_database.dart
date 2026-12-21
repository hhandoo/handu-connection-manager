import 'package:drift/drift.dart';

import '../../core/security/private_files.dart';
import '../migrations/migrations.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    ConnectionGroups,
    Credentials,
    SshKeys,
    TerminalProfiles,
    Connections,
    KnownHosts,
    SessionHistory,
    PortForwards,
    Snippets,
    AppSettingsTable,
    // v2
    ActivityEvents,
    Jobs,
    JobLogs,
    MetricSamples,
    Endpoints,
    // v3
    SftpConnections,
    // v4
    NetworkProxies,
    ConnectionGroupSettings,
    CommandHistory,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Bump together with a new step in `migrations.dart` and a schema dump in
  /// `drift_schemas/` (see DEVELOPMENT.md → Database migrations).
  @override
  int get schemaVersion => AppMigrations.currentVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      await AppMigrations.run(this, m, from, to);
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      if (details.hadUpgrade || details.wasCreated) {
        await customStatement('PRAGMA optimize');
      }
    },
  );

  /// Runs SQLite's integrity check. Returns null when healthy, otherwise
  /// the first problem reported.
  Future<String?> integrityCheck() async {
    final rows = await customSelect('PRAGMA quick_check').get();
    final first = rows.isEmpty ? 'no result' : rows.first.data.values.first.toString();
    return first == 'ok' ? null : first;
  }

  /// Writes a consistent copy of the database to [path] (SQLite VACUUM INTO),
  /// readable by the user alone on Linux and macOS.
  Future<void> backupTo(String path) async {
    await customStatement('VACUUM INTO ?', [path]);
    await PrivateFiles.restrict([path]);
  }
}
