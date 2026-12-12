import 'package:drift/drift.dart';

/// Drift table definitions.
///
/// Security rule: no column in this file may hold a password, passphrase or
/// private key. Secret material lives in the OS credential store and tables
/// only keep opaque references (`*_ref` columns).

@DataClassName('ConnectionGroupRow')
@TableIndex(name: 'idx_groups_parent', columns: {#parentId})
class ConnectionGroups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get parentId => text().nullable().references(ConnectionGroups, #id, onDelete: KeyAction.setNull)();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get color => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('CredentialRow')
class Credentials extends Table {
  TextColumn get id => text()();
  TextColumn get label => text().withLength(min: 1, max: 200)();
  TextColumn get username => text().withDefault(const Constant(''))();
  TextColumn get secretRef => text().unique()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get lastUsedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SshKeyRow')
class SshKeys extends Table {
  TextColumn get id => text()();
  TextColumn get label => text().withLength(min: 1, max: 200)();
  TextColumn get algorithm => text()();
  TextColumn get publicKey => text()();
  TextColumn get fingerprint => text()();
  TextColumn get comment => text().withDefault(const Constant(''))();
  BoolColumn get encrypted => boolean()();
  TextColumn get privateKeyRef => text().unique()();
  TextColumn get passphraseRef => text().nullable()();
  TextColumn get source => text().withDefault(const Constant('imported'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get lastUsedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TerminalProfileRow')
class TerminalProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// JSON-encoded profile options.
  TextColumn get config => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ConnectionRow')
@TableIndex(name: 'idx_connections_group', columns: {#groupId})
@TableIndex(name: 'idx_connections_favorite', columns: {#favorite})
@TableIndex(name: 'idx_connections_last_connected', columns: {#lastConnectedAt})
class Connections extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get host => text().withLength(min: 1, max: 255)();
  IntColumn get port => integer().withDefault(const Constant(22))();
  TextColumn get username => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get groupId => text().nullable().references(ConnectionGroups, #id, onDelete: KeyAction.setNull)();

  /// JSON array of strings.
  TextColumn get tags => text().withDefault(const Constant('[]'))();
  TextColumn get authMethod => text()();
  TextColumn get credentialId => text().nullable().references(Credentials, #id, onDelete: KeyAction.setNull)();
  TextColumn get keyId => text().nullable().references(SshKeys, #id, onDelete: KeyAction.setNull)();
  TextColumn get terminalProfileId =>
      text().nullable().references(TerminalProfiles, #id, onDelete: KeyAction.setNull)();
  TextColumn get startupCommand => text().withDefault(const Constant(''))();
  IntColumn get connectTimeoutSeconds => integer().withDefault(const Constant(15))();
  IntColumn get keepAliveSeconds => integer().withDefault(const Constant(30))();
  BoolColumn get compression => boolean().withDefault(const Constant(false))();
  TextColumn get jumpHostId => text().nullable().references(Connections, #id, onDelete: KeyAction.setNull)();
  TextColumn get proxyJump => text().withDefault(const Constant(''))();
  TextColumn get environment => text().withDefault(const Constant('none'))();

  /// JSON object of string → string.
  TextColumn get metadata => text().withDefault(const Constant('{}'))();
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get lastConnectedAt => dateTime().nullable()();
  IntColumn get connectCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('KnownHostRow')
@TableIndex(name: 'idx_known_hosts_pattern', columns: {#hostPattern})
class KnownHosts extends Table {
  TextColumn get id => text()();
  TextColumn get hostPattern => text()();
  TextColumn get keyType => text()();
  TextColumn get fingerprint => text()();
  TextColumn get publicKeyBase64 => text().nullable()();
  TextColumn get comment => text().withDefault(const Constant(''))();
  TextColumn get source => text().withDefault(const Constant('user'))();
  BoolColumn get revoked => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get lastSeenAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SessionHistoryRow')
@TableIndex(name: 'idx_history_connection', columns: {#connectionId, #startedAt})
@TableIndex(name: 'idx_history_started', columns: {#startedAt})
class SessionHistory extends Table {
  TextColumn get id => text()();
  TextColumn get connectionId => text().nullable().references(Connections, #id, onDelete: KeyAction.setNull)();
  TextColumn get host => text()();
  IntColumn get port => integer()();
  TextColumn get username => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  TextColumn get outcome => text()();
  TextColumn get errorMessage => text().nullable()();
  IntColumn get latencyMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('PortForwardRow')
@TableIndex(name: 'idx_forwards_connection', columns: {#connectionId})
class PortForwards extends Table {
  TextColumn get id => text()();
  TextColumn get connectionId => text().references(Connections, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text().withDefault(const Constant(''))();
  TextColumn get type => text()();
  TextColumn get bindHost => text()();
  IntColumn get bindPort => integer()();
  TextColumn get targetHost => text().withDefault(const Constant(''))();
  IntColumn get targetPort => integer().withDefault(const Constant(0))();
  BoolColumn get autoStart => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SnippetRow')
@TableIndex(name: 'idx_snippets_folder', columns: {#folder})
class Snippets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get command => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get folder => text().withDefault(const Constant(''))();
  TextColumn get tags => text().withDefault(const Constant('[]'))();
  BoolColumn get alwaysConfirm => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get useCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SettingRow')
class AppSettingsTable extends Table {
  @override
  String get tableName => 'app_settings';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
