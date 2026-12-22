import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utilities/format.dart';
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

Object? _decodeJson(String? raw) {
  if (raw == null) return null;
  try {
    return jsonDecode(raw);
  } on Object {
    return null;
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
    executionPolicy: ExecutionPolicy.parse(r.executionPolicy),
    metadata: _decodeMap(r.metadata),
    favorite: r.favorite,
    sortOrder: r.sortOrder,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    lastConnectedAt: r.lastConnectedAt,
    connectCount: r.connectCount,
    agentForwarding: AgentForwarding.parse(r.agentForwarding),
    proxyId: r.proxyId,
    envVars: ConnectionEnvVar.decodeList(_decodeJson(r.envVars)),
    agentKeyFingerprint: r.agentKeyFingerprint,
    inheritedFields: InheritableField.decode(_decodeJson(r.inheritedFields)),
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
    executionPolicy: Value(p.executionPolicy.name),
    metadata: Value(jsonEncode(p.metadata)),
    favorite: Value(p.favorite),
    sortOrder: Value(p.sortOrder),
    createdAt: Value(p.createdAt),
    updatedAt: Value(p.updatedAt),
    lastConnectedAt: Value(p.lastConnectedAt),
    connectCount: Value(p.connectCount),
    agentForwarding: Value(p.agentForwarding.name),
    proxyId: Value(p.proxyId),
    // toJson leaves secret values out.
    envVars: Value(jsonEncode(ConnectionEnvVar.encodeList(p.envVars))),
    agentKeyFingerprint: Value(p.agentKeyFingerprint),
    inheritedFields: Value(jsonEncode(InheritableField.encode(p.inheritedFields))),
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
    certificate: r.certificate,
    certificatePath: r.certificatePath,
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
          source: Value(k.source.value),
          createdAt: Value(k.createdAt),
          updatedAt: Value(k.updatedAt),
          lastUsedAt: Value(k.lastUsedAt),
          certificate: Value(k.certificate),
          certificatePath: Value(k.certificatePath),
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
  Future<int> deleteBefore(DateTime cutoff) =>
      (_db.delete(_db.sessionHistory)..where((t) => t.startedAt.isSmallerThanValue(cutoff))).go();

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

// ------------------------------------------------------------------ endpoints

class DriftEndpointRepository implements EndpointRepository {
  DriftEndpointRepository(this._db);
  final AppDatabase _db;

  static Map<String, Object?> _decodeOptions(String raw) {
    try {
      return Map<String, Object?>.of(jsonDecode(raw) as Map<String, Object?>);
    } on Object {
      return const {};
    }
  }

  static Endpoint _map(EndpointRow r) => Endpoint(
    id: r.id,
    name: r.name,
    protocol: r.protocol,
    host: r.host,
    port: r.port,
    username: r.username,
    credentialId: r.credentialId,
    viaConnectionId: r.viaConnectionId,
    groupId: r.groupId,
    tags: _decodeList(r.tags),
    options: _decodeOptions(r.options),
    description: r.description,
    favorite: r.favorite,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    lastUsedAt: r.lastUsedAt,
  );

  SimpleSelectStatement<$EndpointsTable, EndpointRow> get _ordered =>
      _db.select(_db.endpoints)..orderBy([(t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]);

  @override
  Stream<List<Endpoint>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<Endpoint>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<Endpoint?> getById(String id) async {
    final row = await (_db.select(_db.endpoints)..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _map(row);
  }

  @override
  Future<void> upsert(Endpoint e) => _db
      .into(_db.endpoints)
      .insertOnConflictUpdate(
        EndpointsCompanion(
          id: Value(e.id),
          name: Value(e.name),
          protocol: Value(e.protocol),
          host: Value(e.host),
          port: Value(e.port),
          username: Value(e.username),
          credentialId: Value(e.credentialId),
          viaConnectionId: Value(e.viaConnectionId),
          groupId: Value(e.groupId),
          tags: Value(jsonEncode(e.tags)),
          options: Value(jsonEncode(e.options)),
          description: Value(e.description),
          favorite: Value(e.favorite),
          createdAt: Value(e.createdAt),
          updatedAt: Value(e.updatedAt),
          lastUsedAt: Value(e.lastUsedAt),
        ),
      );

  @override
  Future<void> delete(String id) => (_db.delete(_db.endpoints)..where((t) => t.id.equals(id))).go();

  @override
  Future<void> markUsed(String id, DateTime at) =>
      (_db.update(_db.endpoints)..where((t) => t.id.equals(id))).write(EndpointsCompanion(lastUsedAt: Value(at)));
}

// ----------------------------------------------------------------------- sftp

class DriftSftpProfileRepository implements SftpProfileRepository {
  DriftSftpProfileRepository(this._db);
  final AppDatabase _db;

  static SftpProfile _map(SftpConnectionRow r) {
    Map<String, Object?> options;
    try {
      options = Map<String, Object?>.of(jsonDecode(r.options) as Map<String, Object?>);
    } on Object {
      options = const {};
    }
    return SftpProfile.fromJson({
      ...options,
      'id': r.id,
      'name': r.name,
      'host': r.host,
      'port': r.port,
      'username': r.username,
      'description': r.description,
      'groupId': r.groupId,
      'tags': _decodeList(r.tags),
      'authMethod': r.authMethod,
      'credentialId': r.credentialId,
      'keyId': r.keyId,
      'connectTimeoutSeconds': r.connectTimeoutSeconds,
      'keepAliveSeconds': r.keepAliveSeconds,
      'jumpHostId': r.jumpHostId,
      'favorite': r.favorite,
      'createdAt': r.createdAt.toUtc().toIso8601String(),
      'updatedAt': r.updatedAt.toUtc().toIso8601String(),
      'lastConnectedAt': r.lastConnectedAt?.toUtc().toIso8601String(),
      'connectCount': r.connectCount,
      'proxyId': r.proxyId,
      'agentKeyFingerprint': r.agentKeyFingerprint,
    });
  }

  SimpleSelectStatement<$SftpConnectionsTable, SftpConnectionRow> get _ordered =>
      _db.select(_db.sftpConnections)..orderBy([(t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]);

  @override
  Stream<List<SftpProfile>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<SftpProfile>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<SftpProfile?> getById(String id) async {
    final row = await (_db.select(_db.sftpConnections)..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _map(row);
  }

  @override
  Future<void> upsert(SftpProfile p) => _db
      .into(_db.sftpConnections)
      .insertOnConflictUpdate(
        SftpConnectionsCompanion(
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
          connectTimeoutSeconds: Value(p.connectTimeoutSeconds),
          keepAliveSeconds: Value(p.keepAliveSeconds),
          jumpHostId: Value(p.jumpHostId),
          options: Value(jsonEncode(p.options)),
          favorite: Value(p.favorite),
          createdAt: Value(p.createdAt),
          updatedAt: Value(p.updatedAt),
          lastConnectedAt: Value(p.lastConnectedAt),
          connectCount: Value(p.connectCount),
          proxyId: Value(p.proxyId),
          agentKeyFingerprint: Value(p.agentKeyFingerprint),
        ),
      );

  @override
  Future<void> delete(String id) => (_db.delete(_db.sftpConnections)..where((t) => t.id.equals(id))).go();

  @override
  Future<void> setFavorite(String id, bool favorite) => (_db.update(
    _db.sftpConnections,
  )..where((t) => t.id.equals(id))).write(SftpConnectionsCompanion(favorite: Value(favorite)));

  @override
  Future<void> recordConnected(String id, DateTime at) => _db.customUpdate(
    'UPDATE sftp_connections SET last_connected_at = ?, connect_count = connect_count + 1 WHERE id = ?',
    variables: [Variable<DateTime>(at), Variable<String>(id)],
    updates: {_db.sftpConnections},
  );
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

// ------------------------------------------------------------------- activity

class DriftActivityRepository implements ActivityRepository {
  DriftActivityRepository(this._db);
  final AppDatabase _db;

  static ActivityEvent _map(ActivityEventRow r) => ActivityEvent(
    id: r.id,
    at: r.at,
    category: ActivityCategory.parse(r.category),
    action: r.action,
    outcome: ActivityOutcome.parse(r.outcome),
    summary: r.summary,
    connectionId: r.connectionId,
    target: r.target,
    details: _decodeMap(r.details),
    duration: r.durationMs == null ? null : Duration(milliseconds: r.durationMs!),
    jobId: r.jobId,
  );

  @override
  Future<int> add(ActivityEvent e) => _db
      .into(_db.activityEvents)
      .insert(
        ActivityEventsCompanion.insert(
          at: e.at,
          category: e.category.name,
          action: e.action,
          outcome: e.outcome.name,
          summary: e.summary,
          connectionId: Value(e.connectionId),
          target: Value(e.target),
          details: Value(jsonEncode(e.details)),
          durationMs: Value(e.duration?.inMilliseconds),
          jobId: Value(e.jobId),
        ),
      );

  SimpleSelectStatement<$ActivityEventsTable, ActivityEventRow> _select(ActivityFilter f) {
    final q = _db.select(_db.activityEvents);
    final text = f.text.trim().toLowerCase();
    q.where((t) {
      final conditions = <Expression<bool>>[
        if (f.categories.isNotEmpty) t.category.isIn(f.categories.map((c) => c.name)),
        if (f.outcomes.isNotEmpty) t.outcome.isIn(f.outcomes.map((o) => o.name)),
        if (f.connectionId != null) t.connectionId.equals(f.connectionId!),
        if (f.from != null) t.at.isBiggerOrEqualValue(f.from!),
        if (f.to != null) t.at.isSmallerThanValue(f.to!),
        if (text.isNotEmpty)
          t.summary.lower().contains(text) | t.target.lower().contains(text) | t.action.lower().contains(text),
      ];
      return conditions.isEmpty ? const Constant(true) : Expression.and(conditions);
    });
    q
      ..orderBy([(t) => OrderingTerm.desc(t.at), (t) => OrderingTerm.desc(t.id)])
      ..limit(f.limit);
    return q;
  }

  @override
  Stream<List<ActivityEvent>> watch(ActivityFilter filter) => _select(filter).watch().map((r) => r.map(_map).toList());

  @override
  Future<List<ActivityEvent>> query(ActivityFilter filter) async => (await _select(filter).get()).map(_map).toList();

  @override
  Future<int> count() async {
    final c = _db.activityEvents.id.count();
    return (await (_db.selectOnly(_db.activityEvents)..addColumns([c])).getSingle()).read(c) ?? 0;
  }

  @override
  Future<int> deleteBefore(DateTime cutoff) =>
      (_db.delete(_db.activityEvents)..where((t) => t.at.isSmallerThanValue(cutoff))).go();

  @override
  Future<void> clear() => _db.delete(_db.activityEvents).go();
}

// ----------------------------------------------------------------------- jobs

Map<String, Object?> _decodeObject(String? raw) {
  if (raw == null) return const {};
  try {
    return (jsonDecode(raw) as Map<String, Object?>);
  } on Object {
    return const {};
  }
}

class DriftJobRepository implements JobRepository {
  DriftJobRepository(this._db);
  final AppDatabase _db;

  @override
  Future<int> deleteFinishedBefore(DateTime cutoff) =>
      (_db.delete(_db.jobs)..where(
            (t) =>
                t.state.isIn(JobState.values.where((s) => s.isFinished).map((s) => s.name)) &
                t.updatedAt.isSmallerThanValue(cutoff),
          ))
          .go();
}

// -------------------------------------------------------------------- metrics

class DriftMetricRepository implements MetricRepository {
  DriftMetricRepository(this._db);
  final AppDatabase _db;

  @override
  Future<void> add(MetricSample s) => _db
      .into(_db.metricSamples)
      .insert(
        MetricSamplesCompanion.insert(
          connectionId: s.connectionId,
          at: s.at,
          cpuPercent: Value(s.cpuPercent),
          memoryUsed: Value(s.memoryUsed),
          memoryTotal: Value(s.memoryTotal),
          swapUsed: Value(s.swapUsed),
          swapTotal: Value(s.swapTotal),
          load1: Value(s.load1),
          load5: Value(s.load5),
          load15: Value(s.load15),
          networkRx: Value(s.networkRx),
          networkTx: Value(s.networkTx),
          extra: Value(jsonEncode(s.extra)),
        ),
      );

  @override
  Future<List<MetricSample>> range(String connectionId, DateTime from, DateTime to) async {
    final rows =
        await (_db.select(_db.metricSamples)
              ..where((t) => t.connectionId.equals(connectionId) & t.at.isBetweenValues(from, to))
              ..orderBy([(t) => OrderingTerm.asc(t.at), (t) => OrderingTerm.asc(t.id)]))
            .get();
    return [
      for (final r in rows)
        MetricSample(
          connectionId: r.connectionId,
          at: r.at,
          cpuPercent: r.cpuPercent,
          memoryUsed: r.memoryUsed,
          memoryTotal: r.memoryTotal,
          swapUsed: r.swapUsed,
          swapTotal: r.swapTotal,
          load1: r.load1,
          load5: r.load5,
          load15: r.load15,
          networkRx: r.networkRx,
          networkTx: r.networkTx,
          extra: _decodeObject(r.extra),
        ),
    ];
  }

  @override
  Future<int> deleteBefore(DateTime cutoff) =>
      (_db.delete(_db.metricSamples)..where((t) => t.at.isSmallerThanValue(cutoff))).go();
}

// -------------------------------------------------------------------- proxies

class DriftNetworkProxyRepository implements NetworkProxyRepository {
  DriftNetworkProxyRepository(this._db);
  final AppDatabase _db;

  static NetworkProxy _map(NetworkProxyRow r) => NetworkProxy(
    id: r.id,
    name: r.name,
    type: ProxyType.parse(r.type),
    host: r.host,
    port: r.port,
    username: r.username,
    credentialId: r.credentialId,
    remoteDns: r.remoteDns,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
  );

  SimpleSelectStatement<$NetworkProxiesTable, NetworkProxyRow> get _ordered =>
      _db.select(_db.networkProxies)..orderBy([(t) => OrderingTerm.asc(t.name.collate(Collate.noCase))]);

  @override
  Stream<List<NetworkProxy>> watchAll() => _ordered.watch().map((r) => r.map(_map).toList());

  @override
  Future<List<NetworkProxy>> getAll() async => (await _ordered.get()).map(_map).toList();

  @override
  Future<NetworkProxy?> getById(String id) async {
    final r = await (_db.select(_db.networkProxies)..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _map(r);
  }

  @override
  Future<void> upsert(NetworkProxy p) => _db
      .into(_db.networkProxies)
      .insertOnConflictUpdate(
        NetworkProxiesCompanion(
          id: Value(p.id),
          name: Value(p.name),
          type: Value(p.type.name),
          host: Value(p.host),
          port: Value(p.port),
          username: Value(p.username),
          credentialId: Value(p.credentialId),
          remoteDns: Value(p.remoteDns),
          createdAt: Value(p.createdAt),
          updatedAt: Value(p.updatedAt),
        ),
      );

  @override
  Future<void> delete(String id) async {
    final usage = await this.usage(id);
    if (!usage.isEmpty) {
      throw AppException(
        FailureKind.validation,
        'The proxy is still used by ${plural(usage.total, 'saved record')}.',
        hint: 'Choose another proxy for them, or to connect them directly, when deleting it.',
      );
    }
    await (_db.delete(_db.networkProxies)..where((t) => t.id.equals(id))).go();
  }

  @override
  Future<void> deleteReassigning(String id, {required String? replacementId}) async {
    if (replacementId == id) throw ArgumentError.value(replacementId, 'replacementId', 'is the proxy being deleted');
    await _db.transaction(() async {
      if (replacementId != null && await getById(replacementId) == null) {
        throw AppException(FailureKind.notFound, 'The replacement proxy no longer exists.');
      }
      final now = DateTime.now();
      await (_db.update(_db.connections)..where((t) => t.proxyId.equals(id))).write(
        ConnectionsCompanion(proxyId: Value(replacementId), updatedAt: Value(now)),
      );
      await (_db.update(_db.sftpConnections)..where((t) => t.proxyId.equals(id))).write(
        SftpConnectionsCompanion(proxyId: Value(replacementId), updatedAt: Value(now)),
      );
      await (_db.update(
        _db.connectionGroupSettings,
      )..where((t) => t.proxyId.equals(id))).write(ConnectionGroupSettingsCompanion(proxyId: Value(replacementId)));
      await (_db.delete(_db.networkProxies)..where((t) => t.id.equals(id))).go();
    });
  }

  @override
  Future<ProxyUsage> usage(String id) async {
    final connections = await (_db.select(_db.connections)..where((t) => t.proxyId.equals(id))).get();
    final sftp = await (_db.select(_db.sftpConnections)..where((t) => t.proxyId.equals(id))).get();
    final settings = await (_db.select(_db.connectionGroupSettings)..where((t) => t.proxyId.equals(id))).get();
    final groupIds = {for (final s in settings) s.groupId};
    final groups = groupIds.isEmpty
        ? const <ConnectionGroupRow>[]
        : await (_db.select(_db.connectionGroups)..where((t) => t.id.isIn(groupIds))).get();
    List<String> sorted(Iterable<String> names) =>
        names.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return ProxyUsage(
      connections: sorted(connections.map((r) => r.name)),
      sftpServers: sorted(sftp.map((r) => r.name)),
      groups: sorted(groups.map((r) => r.name)),
    );
  }
}

// -------------------------------------------------------------- group settings

class DriftGroupSettingsRepository implements GroupSettingsRepository {
  DriftGroupSettingsRepository(this._db);
  final AppDatabase _db;

  static GroupDefaults _map(GroupSettingsRow r) => GroupDefaults(
    groupId: r.groupId,
    username: r.username,
    port: r.port,
    authMethod: r.authMethod == null ? null : AuthMethod.parse(r.authMethod),
    credentialId: r.credentialId,
    keyId: r.keyId,
    jumpHostId: r.jumpHostId,
    proxyJump: r.proxyJump,
    proxyId: r.proxyId,
    connectTimeoutSeconds: r.connectTimeoutSeconds,
    keepAliveSeconds: r.keepAliveSeconds,
    compression: r.compression,
    terminalProfileId: r.terminalProfileId,
    startupCommand: r.startupCommand,
    executionPolicy: r.executionPolicy == null ? null : ExecutionPolicy.parse(r.executionPolicy),
    environment: r.environment == null ? null : EnvironmentTag.parse(r.environment),
    agentForwarding: r.agentForwarding == null ? null : AgentForwarding.parse(r.agentForwarding),
    envVars: r.envVars == null ? null : ConnectionEnvVar.decodeList(_decodeJson(r.envVars)),
  );

  static ConnectionGroupSettingsCompanion _companion(GroupDefaults d) => ConnectionGroupSettingsCompanion(
    groupId: Value(d.groupId),
    username: Value(d.username),
    port: Value(d.port),
    authMethod: Value(d.authMethod?.name),
    credentialId: Value(d.credentialId),
    keyId: Value(d.keyId),
    jumpHostId: Value(d.jumpHostId),
    // With a saved jump host the text is stored empty, not null: if that
    // host is deleted the group still sets "no jump host", and a parent
    // group's jump host does not take its place.
    proxyJump: Value(d.jumpHostId != null ? '' : d.proxyJump),
    proxyId: Value(d.proxyId),
    connectTimeoutSeconds: Value(d.connectTimeoutSeconds),
    keepAliveSeconds: Value(d.keepAliveSeconds),
    compression: Value(d.compression),
    terminalProfileId: Value(d.terminalProfileId),
    startupCommand: Value(d.startupCommand),
    executionPolicy: Value(d.executionPolicy?.name),
    environment: Value(d.environment?.name),
    agentForwarding: Value(d.agentForwarding?.name),
    // toJson leaves secret values out.
    envVars: Value(d.envVars == null ? null : jsonEncode(ConnectionEnvVar.encodeList(d.envVars!))),
  );

  @override
  Stream<List<GroupDefaults>> watchAll() =>
      _db.select(_db.connectionGroupSettings).watch().map((r) => r.map(_map).toList());

  @override
  Future<List<GroupDefaults>> getAll() async =>
      (await _db.select(_db.connectionGroupSettings).get()).map(_map).toList();

  @override
  Future<GroupDefaults?> get(String groupId) async {
    final r = await (_db.select(
      _db.connectionGroupSettings,
    )..where((t) => t.groupId.equals(groupId))).getSingleOrNull();
    return r == null ? null : _map(r);
  }

  @override
  Future<void> save(GroupDefaults defaults) => defaults.isEmpty
      ? delete(defaults.groupId)
      : _db.into(_db.connectionGroupSettings).insertOnConflictUpdate(_companion(defaults));

  @override
  Future<void> delete(String groupId) =>
      (_db.delete(_db.connectionGroupSettings)..where((t) => t.groupId.equals(groupId))).go();
}

// ------------------------------------------------------------ command history

class DriftCommandHistoryStore implements CommandHistoryStore {
  DriftCommandHistoryStore(this._db);
  final AppDatabase _db;

  static SealedCommand _map(CommandHistoryRow r) => SealedCommand(
    id: r.id,
    connectionId: r.connectionId,
    digest: r.digest,
    sealed: r.sealed,
    useCount: r.useCount,
    firstUsedAt: r.firstUsedAt,
    lastUsedAt: r.lastUsedAt,
  );

  @override
  Future<void> record(String connectionId, String digest, List<int> sealed, DateTime at) async {
    final bytes = Uint8List.fromList(sealed);
    await _db
        .into(_db.commandHistory)
        .insert(
          CommandHistoryCompanion.insert(
            connectionId: connectionId,
            digest: digest,
            sealed: bytes,
            firstUsedAt: at,
            lastUsedAt: at,
          ),
          onConflict: DoUpdate(
            (old) => CommandHistoryCompanion.custom(
              useCount: old.useCount + const Constant(1),
              lastUsedAt: Variable(at),
              sealed: Variable(bytes),
            ),
            target: [_db.commandHistory.connectionId, _db.commandHistory.digest],
          ),
        );
  }

  @override
  Future<List<SealedCommand>> recent(String connectionId, {int limit = 1000}) async {
    final rows =
        await (_db.select(_db.commandHistory)
              ..where((t) => t.connectionId.equals(connectionId))
              ..orderBy([(t) => OrderingTerm.desc(t.lastUsedAt), (t) => OrderingTerm.desc(t.id)])
              ..limit(limit))
            .get();
    return rows.map(_map).toList();
  }

  @override
  Future<int> count({String? connectionId}) async {
    final n = _db.commandHistory.id.count();
    final query = _db.selectOnly(_db.commandHistory)..addColumns([n]);
    if (connectionId != null) query.where(_db.commandHistory.connectionId.equals(connectionId));
    return (await query.getSingle()).read(n) ?? 0;
  }

  @override
  Future<Map<String, int>> countsByConnection() async {
    final n = _db.commandHistory.id.count();
    final id = _db.commandHistory.connectionId;
    final query = _db.selectOnly(_db.commandHistory)
      ..addColumns([id, n])
      ..groupBy([id]);
    return {for (final row in await query.get()) ?row.read(id): row.read(n) ?? 0};
  }

  /// Runs [delete] with SQLite's secure_delete on, so the deleted rows'
  /// bytes are overwritten with zeros in the database file rather than left
  /// in free pages, then checkpoints the write-ahead log so the old pages do
  /// not linger there either. This cannot reach copies outside SQLite's
  /// control (file system snapshots, flash wear levelling, backups made
  /// before), which is why "Clear all" also deletes the key.
  Future<int> _secure(Future<int> Function() delete) async {
    final before = await _db.customSelect('PRAGMA secure_delete').getSingleOrNull();
    final previous = (before?.data.values.firstOrNull as int?) ?? 0;
    await _db.customSelect('PRAGMA secure_delete = 1').get();
    try {
      final n = await delete();
      if (n > 0) await _db.customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();
      return n;
    } finally {
      if (previous != 1) await _db.customSelect('PRAGMA secure_delete = $previous').get();
    }
  }

  @override
  Future<int> trimTo(String connectionId, int keep) => _secure(
    () => _db.customUpdate(
      'DELETE FROM command_history WHERE connection_id = ?1 AND id NOT IN '
      '(SELECT id FROM command_history WHERE connection_id = ?1 ORDER BY last_used_at DESC, id DESC LIMIT ?2)',
      variables: [Variable<String>(connectionId), Variable<int>(keep < 0 ? 0 : keep)],
      updates: {_db.commandHistory},
      updateKind: UpdateKind.delete,
    ),
  );

  @override
  Future<int> deleteBefore(DateTime cutoff) =>
      _secure(() => (_db.delete(_db.commandHistory)..where((t) => t.lastUsedAt.isSmallerThanValue(cutoff))).go());

  @override
  Future<int> deleteForConnection(String connectionId) =>
      _secure(() => (_db.delete(_db.commandHistory)..where((t) => t.connectionId.equals(connectionId))).go());

  @override
  Future<int> deleteAll() => _secure(() => _db.delete(_db.commandHistory).go());
}
