import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../database/app_database.dart';

List<String> _decodeList(String raw) {
  try {
    return (jsonDecode(raw) as List<Object?>).whereType<String>().toList();
  } on Object {
    return const [];
  }
}

Map<String, String> _decodeMap(String raw) {
  try {
    return (jsonDecode(raw) as Map<String, Object?>).map((k, v) => MapEntry(k, '$v'));
  } on Object {
    return const {};
  }
}

// ---------------------------------------------------------------- connections

class DriftConnectionRepository implements ConnectionRepository {
  DriftConnectionRepository(this._db);
  final AppDatabase _db;

  static ConnectionProfile _map(ConnectionRow r) => ConnectionProfile(
    id: r.id,
    name: r.name,
    host: r.host,
    port: r.port,
    username: r.username,
    description: r.description,
    groupId: r.groupId,
    tags: _decodeList(r.tags),
    authMethod: AuthMethod.parse(r.authMethod),
    credentialId: r.credentialId,
    keyId: r.keyId,
    terminalProfileId: r.terminalProfileId,
    startupCommand: r.startupCommand,
    connectTimeoutSeconds: r.connectTimeoutSeconds,
    keepAliveSeconds: r.keepAliveSeconds,
    compression: r.compression,
    jumpHostId: r.jumpHostId,
    proxyJump: r.proxyJump,
    environment: EnvironmentTag.parse(r.environment),
    metadata: _decodeMap(r.metadata),
    favorite: r.favorite,
    sortOrder: r.sortOrder,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    lastConnectedAt: r.lastConnectedAt,
    connectCount: r.connectCount,
  );

  static ConnectionsCompanion _companion(ConnectionProfile p) => ConnectionsCompanion(
    id: Value(p.id),
    name: Value(p.name),
    host: Value(p.host),
    port: Value(p.port),
    username: Value(p.username),
    description: Value(p.description),
    groupId: Value(p.groupId),
    tags: Value(jsonEncode(p.tags)),
    authMethod: Value(p.authMethod.name),
    credentialId: Value(p.credentialId),
    keyId: Value(p.keyId),
    terminalProfileId: Value(p.terminalProfileId),
    startupCommand: Value(p.startupCommand),
    connectTimeoutSeconds: Value(p.connectTimeoutSeconds),
    keepAliveSeconds: Value(p.keepAliveSeconds),
    compression: Value(p.compression),
    jumpHostId: Value(p.jumpHostId == p.id ? null : p.jumpHostId),
    proxyJump: Value(p.proxyJump),
    environment: Value(p.environment.name),
    metadata: Value(jsonEncode(p.metadata)),
    favorite: Value(p.favorite),
    sortOrder: Value(p.sortOrder),
    createdAt: Value(p.createdAt),
    updatedAt: Value(p.updatedAt),
    lastConnectedAt: Value(p.lastConnectedAt),
    connectCount: Value(p.connectCount),
  );

  SimpleSelectStatement<$ConnectionsTable, ConnectionRow> get _ordered =>
      _db.select(_db.connections)
        ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]);

  @override
  Stream<List<ConnectionProfile>> watchAll() => _ordered.watch().map((rows) => rows.map(_map).toList());

  @override
  Future<List<ConnectionProfile>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<ConnectionProfile?> getById(String id) async {
    final row = await (_db.select(_db.connections)..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _map(row);
  }

  @override
  Future<void> upsert(ConnectionProfile profile) =>
      _db.into(_db.connections).insertOnConflictUpdate(_companion(profile));

  @override
  Future<void> delete(String id) => (_db.delete(_db.connections)..where((t) => t.id.equals(id))).go();

  @override
  Future<void> setFavorite(String id, bool favorite) => (_db.update(
    _db.connections,
  )..where((t) => t.id.equals(id))).write(ConnectionsCompanion(favorite: Value(favorite)));

  @override
  Future<void> recordConnected(String id, DateTime at) async {
    await _db.customUpdate(
      'UPDATE connections SET last_connected_at = ?, connect_count = connect_count + 1 WHERE id = ?',
      variables: [Variable<DateTime>(at), Variable<String>(id)],
      updates: {_db.connections},
    );
  }
}

// --------------------------------------------------------------------- groups

class DriftGroupRepository implements GroupRepository {
  DriftGroupRepository(this._db);
  final AppDatabase _db;

  static ConnectionGroup _map(ConnectionGroupRow r) =>
      ConnectionGroup(id: r.id, name: r.name, parentId: r.parentId, sortOrder: r.sortOrder, color: r.color);

  SimpleSelectStatement<$ConnectionGroupsTable, ConnectionGroupRow> get _ordered =>
      _db.select(_db.connectionGroups)
        ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]);

  @override
  Stream<List<ConnectionGroup>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<ConnectionGroup>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<void> upsert(ConnectionGroup g) => _db
      .into(_db.connectionGroups)
      .insertOnConflictUpdate(
        ConnectionGroupsCompanion(
          id: Value(g.id),
          name: Value(g.name),
          parentId: Value(g.parentId == g.id ? null : g.parentId),
          sortOrder: Value(g.sortOrder),
          color: Value(g.color),
        ),
      );

  @override
  Future<void> delete(String id) => _db.transaction(() async {
    final group = await (_db.select(_db.connectionGroups)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (group == null) return;
    await (_db.update(
      _db.connectionGroups,
    )..where((t) => t.parentId.equals(id))).write(ConnectionGroupsCompanion(parentId: Value(group.parentId)));
    await (_db.update(
      _db.connections,
    )..where((t) => t.groupId.equals(id))).write(ConnectionsCompanion(groupId: Value(group.parentId)));
    await (_db.delete(_db.connectionGroups)..where((t) => t.id.equals(id))).go();
  });
}

// ---------------------------------------------------------------- credentials

class DriftCredentialRepository implements CredentialRepository {
  DriftCredentialRepository(this._db);
  final AppDatabase _db;

  static CredentialMetadata _map(CredentialRow r) => CredentialMetadata(
    id: r.id,
    label: r.label,
    username: r.username,
    secretRef: r.secretRef,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    lastUsedAt: r.lastUsedAt,
  );

  SimpleSelectStatement<$CredentialsTable, CredentialRow> get _ordered =>
      _db.select(_db.credentials)..orderBy([(t) => OrderingTerm.asc(t.label.collate(Collate.noCase))]);

  @override
  Stream<List<CredentialMetadata>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<CredentialMetadata>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<CredentialMetadata?> getById(String id) async {
    final r = await (_db.select(_db.credentials)..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _map(r);
  }

  @override
  Future<void> upsert(CredentialMetadata c) => _db
      .into(_db.credentials)
      .insertOnConflictUpdate(
        CredentialsCompanion(
          id: Value(c.id),
          label: Value(c.label),
          username: Value(c.username),
          secretRef: Value(c.secretRef),
          createdAt: Value(c.createdAt),
          updatedAt: Value(c.updatedAt),
          lastUsedAt: Value(c.lastUsedAt),
        ),
      );

  @override
  Future<void> delete(String id) => (_db.delete(_db.credentials)..where((t) => t.id.equals(id))).go();

  @override
  Future<void> markUsed(String id, DateTime at) =>
      (_db.update(_db.credentials)..where((t) => t.id.equals(id))).write(CredentialsCompanion(lastUsedAt: Value(at)));
}

// ------------------------------------------------------------------- ssh keys

class DriftSshKeyRepository implements SshKeyRepository {
  DriftSshKeyRepository(this._db);
  final AppDatabase _db;

  static SshKeyMetadata _map(SshKeyRow r) => SshKeyMetadata(
    id: r.id,
    label: r.label,
    algorithm: r.algorithm,
    publicKey: r.publicKey,
    fingerprint: r.fingerprint,
    comment: r.comment,
    encrypted: r.encrypted,
    privateKeyRef: r.privateKeyRef,
    passphraseRef: r.passphraseRef,
    source: SshKeySource.parse(r.source),
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    lastUsedAt: r.lastUsedAt,
  );

  SimpleSelectStatement<$SshKeysTable, SshKeyRow> get _ordered =>
      _db.select(_db.sshKeys)..orderBy([(t) => OrderingTerm.asc(t.label.collate(Collate.noCase))]);

  @override
  Stream<List<SshKeyMetadata>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<SshKeyMetadata>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<SshKeyMetadata?> getById(String id) async {
    final r = await (_db.select(_db.sshKeys)..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _map(r);
  }

  @override
  Future<void> upsert(SshKeyMetadata k) => _db
      .into(_db.sshKeys)
      .insertOnConflictUpdate(
        SshKeysCompanion(
          id: Value(k.id),
          label: Value(k.label),
          algorithm: Value(k.algorithm),
          publicKey: Value(k.publicKey),
          fingerprint: Value(k.fingerprint),
          comment: Value(k.comment),
          encrypted: Value(k.encrypted),
          privateKeyRef: Value(k.privateKeyRef),
          passphraseRef: Value(k.passphraseRef),
          source: Value(k.source.name),
          createdAt: Value(k.createdAt),
          updatedAt: Value(k.updatedAt),
          lastUsedAt: Value(k.lastUsedAt),
        ),
      );

  @override
  Future<void> delete(String id) => (_db.delete(_db.sshKeys)..where((t) => t.id.equals(id))).go();

  @override
  Future<void> markUsed(String id, DateTime at) =>
      (_db.update(_db.sshKeys)..where((t) => t.id.equals(id))).write(SshKeysCompanion(lastUsedAt: Value(at)));
}

// ---------------------------------------------------------------- known hosts

class DriftKnownHostRepository implements KnownHostRepository {
  DriftKnownHostRepository(this._db);
  final AppDatabase _db;

  static KnownHost _map(KnownHostRow r) => KnownHost(
    id: r.id,
    hostPattern: r.hostPattern,
    keyType: r.keyType,
    fingerprint: r.fingerprint,
    publicKeyBase64: r.publicKeyBase64,
    comment: r.comment,
    source: KnownHostSource.parse(r.source),
    revoked: r.revoked,
    createdAt: r.createdAt,
    lastSeenAt: r.lastSeenAt,
  );

  static KnownHostsCompanion _companion(KnownHost h) => KnownHostsCompanion(
    id: Value(h.id),
    hostPattern: Value(h.hostPattern),
    keyType: Value(h.keyType),
    fingerprint: Value(h.fingerprint),
    publicKeyBase64: Value(h.publicKeyBase64),
    comment: Value(h.comment),
    source: Value(h.source.name),
    revoked: Value(h.revoked),
    createdAt: Value(h.createdAt),
    lastSeenAt: Value(h.lastSeenAt),
  );

  SimpleSelectStatement<$KnownHostsTable, KnownHostRow> get _ordered =>
      _db.select(_db.knownHosts)..orderBy([(t) => OrderingTerm.asc(t.hostPattern)]);

  @override
  Stream<List<KnownHost>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<KnownHost>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<void> add(KnownHost host) => _db.into(_db.knownHosts).insertOnConflictUpdate(_companion(host));

  @override
  Future<void> addAll(List<KnownHost> hosts) => _db.batch((b) {
    b.insertAllOnConflictUpdate(_db.knownHosts, hosts.map(_companion).toList());
  });

  @override
  Future<void> delete(String id) => (_db.delete(_db.knownHosts)..where((t) => t.id.equals(id))).go();

  @override
  Future<void> touch(String id, DateTime at) =>
      (_db.update(_db.knownHosts)..where((t) => t.id.equals(id))).write(KnownHostsCompanion(lastSeenAt: Value(at)));
}

// -------------------------------------------------------------------- history

class DriftSessionHistoryRepository implements SessionHistoryRepository {
  DriftSessionHistoryRepository(this._db);
  final AppDatabase _db;

  static SessionHistoryEntry _map(SessionHistoryRow r) => SessionHistoryEntry(
    id: r.id,
    connectionId: r.connectionId,
    host: r.host,
    port: r.port,
    username: r.username,
    startedAt: r.startedAt,
    endedAt: r.endedAt,
    outcome: SessionOutcome.parse(r.outcome),
    errorMessage: r.errorMessage,
    latencyMs: r.latencyMs,
  );

  @override
  Future<void> add(SessionHistoryEntry e) => _db
      .into(_db.sessionHistory)
      .insertOnConflictUpdate(
        SessionHistoryCompanion(
          id: Value(e.id),
          connectionId: Value(e.connectionId),
          host: Value(e.host),
          port: Value(e.port),
          username: Value(e.username),
          startedAt: Value(e.startedAt),
          endedAt: Value(e.endedAt),
          outcome: Value(e.outcome.name),
          errorMessage: Value(e.errorMessage),
          latencyMs: Value(e.latencyMs),
        ),
      );

  @override
  Future<void> finish(String id, DateTime endedAt) => (_db.update(
    _db.sessionHistory,
  )..where((t) => t.id.equals(id))).write(SessionHistoryCompanion(endedAt: Value(endedAt)));

  @override
  Stream<List<SessionHistoryEntry>> watchRecent({int limit = 50}) =>
      (_db.select(_db.sessionHistory)
            ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
            ..limit(limit))
          .watch()
          .map((r) => r.map(_map).toList());

  @override
  Future<List<SessionHistoryEntry>> forConnection(String connectionId, {int limit = 50}) async =>
      (await (_db.select(_db.sessionHistory)
                ..where((t) => t.connectionId.equals(connectionId))
                ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
                ..limit(limit))
              .get())
          .map(_map)
          .toList();

  @override
  Future<void> clear() => _db.delete(_db.sessionHistory).go();
}

// ------------------------------------------------------------------- forwards

class DriftPortForwardRepository implements PortForwardRepository {
  DriftPortForwardRepository(this._db);
  final AppDatabase _db;

  static PortForwardRule _map(PortForwardRow r) => PortForwardRule(
    id: r.id,
    connectionId: r.connectionId,
    name: r.name,
    type: ForwardType.parse(r.type),
    bindHost: r.bindHost,
    bindPort: r.bindPort,
    targetHost: r.targetHost,
    targetPort: r.targetPort,
    autoStart: r.autoStart,
    createdAt: r.createdAt,
  );

  SimpleSelectStatement<$PortForwardsTable, PortForwardRow> get _ordered =>
      _db.select(_db.portForwards)..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);

  @override
  Stream<List<PortForwardRule>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<PortForwardRule>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<void> upsert(PortForwardRule r) => _db
      .into(_db.portForwards)
      .insertOnConflictUpdate(
        PortForwardsCompanion(
          id: Value(r.id),
          connectionId: Value(r.connectionId),
          name: Value(r.name),
          type: Value(r.type.name),
          bindHost: Value(r.bindHost),
          bindPort: Value(r.bindPort),
          targetHost: Value(r.targetHost),
          targetPort: Value(r.targetPort),
          autoStart: Value(r.autoStart),
          createdAt: Value(r.createdAt),
        ),
      );

  @override
  Future<void> delete(String id) => (_db.delete(_db.portForwards)..where((t) => t.id.equals(id))).go();
}

// ------------------------------------------------------------------- snippets

class DriftSnippetRepository implements SnippetRepository {
  DriftSnippetRepository(this._db);
  final AppDatabase _db;

  static CommandSnippet _map(SnippetRow r) => CommandSnippet(
    id: r.id,
    name: r.name,
    command: r.command,
    description: r.description,
    folder: r.folder,
    tags: _decodeList(r.tags),
    alwaysConfirm: r.alwaysConfirm,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    useCount: r.useCount,
  );

  SimpleSelectStatement<$SnippetsTable, SnippetRow> get _ordered =>
      _db.select(_db.snippets)
        ..orderBy([(t) => OrderingTerm.asc(t.folder), (t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]);

  @override
  Stream<List<CommandSnippet>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<CommandSnippet>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<void> upsert(CommandSnippet s) => _db
      .into(_db.snippets)
      .insertOnConflictUpdate(
        SnippetsCompanion(
          id: Value(s.id),
          name: Value(s.name),
          command: Value(s.command),
          description: Value(s.description),
          folder: Value(s.folder),
          tags: Value(jsonEncode(s.tags)),
          alwaysConfirm: Value(s.alwaysConfirm),
          createdAt: Value(s.createdAt),
          updatedAt: Value(s.updatedAt),
          useCount: Value(s.useCount),
        ),
      );

  @override
  Future<void> delete(String id) => (_db.delete(_db.snippets)..where((t) => t.id.equals(id))).go();

  @override
  Future<void> incrementUse(String id) => _db.customUpdate(
    'UPDATE snippets SET use_count = use_count + 1 WHERE id = ?',
    variables: [Variable<String>(id)],
    updates: {_db.snippets},
  );
}

// ---------------------------------------------------------- terminal profiles

class DriftTerminalProfileRepository implements TerminalProfileRepository {
  DriftTerminalProfileRepository(this._db);
  final AppDatabase _db;

  static TerminalProfile _map(TerminalProfileRow r) {
    try {
      return TerminalProfile.fromJson({...jsonDecode(r.config) as Map<String, Object?>, 'id': r.id, 'name': r.name});
    } on Object {
      return TerminalProfile(id: r.id, name: r.name);
    }
  }

  SimpleSelectStatement<$TerminalProfilesTable, TerminalProfileRow> get _ordered =>
      _db.select(_db.terminalProfiles)..orderBy([(t) => OrderingTerm.asc(t.name)]);

  @override
  Stream<List<TerminalProfile>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<TerminalProfile>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<void> upsert(TerminalProfile p) => _db
      .into(_db.terminalProfiles)
      .insertOnConflictUpdate(
        TerminalProfilesCompanion(id: Value(p.id), name: Value(p.name), config: Value(jsonEncode(p.toJson()))),
      );

  @override
  Future<void> delete(String id) => (_db.delete(_db.terminalProfiles)..where((t) => t.id.equals(id))).go();
}

// ------------------------------------------------------------------- settings

class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository(this._db);
  final AppDatabase _db;

  @override
  Future<String?> read(String key) async =>
      (await (_db.select(_db.appSettingsTable)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  @override
  Future<void> write(String key, String value) => _db
      .into(_db.appSettingsTable)
      .insertOnConflictUpdate(AppSettingsTableCompanion(key: Value(key), value: Value(value)));

  @override
  Future<void> remove(String key) => (_db.delete(_db.appSettingsTable)..where((t) => t.key.equals(key))).go();
}
