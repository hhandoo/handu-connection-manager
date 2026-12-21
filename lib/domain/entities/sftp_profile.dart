import 'package:collection/collection.dart';

import 'connection_profile.dart';

/// What happens when an uploaded or downloaded file already exists.
enum TransferConflictPolicy {
  ask('Ask each time'),
  overwrite('Overwrite'),
  skip('Skip'),
  rename('Keep both (rename)');

  const TransferConflictPolicy(this.label);
  final String label;

  static TransferConflictPolicy parse(String? v) =>
      values.firstWhereOrNull((e) => e.name == v) ?? TransferConflictPolicy.ask;
}

/// A saved SFTP server.
///
/// Independent of SSH connections: creating, editing or deleting one never
/// touches the other. It may name an SSH connection as a jump host (a
/// reference, not shared state). Contains no secrets: passwords and keys
/// are referenced by id and live in the OS credential store.
class SftpProfile {
  const SftpProfile({
    required this.id,
    required this.name,
    required this.host,
    this.port = 22,
    required this.username,
    this.description = '',
    this.groupId,
    this.tags = const [],
    this.authMethod = AuthMethod.password,
    this.credentialId,
    this.keyId,
    this.connectTimeoutSeconds = 15,
    this.keepAliveSeconds = 30,
    this.jumpHostId,
    this.remotePath = '',
    this.localPath = '',
    this.conflictPolicy = TransferConflictPolicy.ask,
    this.preserveTimestamps = true,
    this.showHiddenFiles = false,
    this.favorite = false,
    required this.createdAt,
    required this.updatedAt,
    this.lastConnectedAt,
    this.connectCount = 0,
    this.proxyId,
    this.agentKeyFingerprint,
  });

  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final String description;
  final String? groupId;
  final List<String> tags;
  final AuthMethod authMethod;
  final String? credentialId;
  final String? keyId;
  final int connectTimeoutSeconds;

  /// Zero turns keep-alive off.
  final int keepAliveSeconds;

  /// A saved SSH connection to reach this server through.
  final String? jumpHostId;

  /// Folder to open on the server; empty for the login folder.
  final String remotePath;

  /// Folder to open on this computer; empty for the home folder.
  final String localPath;
  final TransferConflictPolicy conflictPolicy;
  final bool preserveTimestamps;
  final bool showHiddenFiles;
  final bool favorite;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastConnectedAt;
  final int connectCount;

  /// A saved proxy to reach the server (or its jump host) through.
  final String? proxyId;

  /// With [AuthMethod.agent]: offer only the agent key with this
  /// fingerprint.
  final String? agentKeyFingerprint;

  String get address => port == 22 ? '$username@$host' : '$username@$host:$port';

  SftpProfile copyWith({
    String? name,
    String? host,
    int? port,
    String? username,
    String? description,
    String? Function()? groupId,
    List<String>? tags,
    AuthMethod? authMethod,
    String? Function()? credentialId,
    String? Function()? keyId,
    int? connectTimeoutSeconds,
    int? keepAliveSeconds,
    String? Function()? jumpHostId,
    String? remotePath,
    String? localPath,
    TransferConflictPolicy? conflictPolicy,
    bool? preserveTimestamps,
    bool? showHiddenFiles,
    bool? favorite,
    DateTime? updatedAt,
    DateTime? Function()? lastConnectedAt,
    int? connectCount,
    String? Function()? proxyId,
    String? Function()? agentKeyFingerprint,
  }) => SftpProfile(
    id: id,
    name: name ?? this.name,
    host: host ?? this.host,
    port: port ?? this.port,
    username: username ?? this.username,
    description: description ?? this.description,
    groupId: groupId != null ? groupId() : this.groupId,
    tags: tags ?? this.tags,
    authMethod: authMethod ?? this.authMethod,
    credentialId: credentialId != null ? credentialId() : this.credentialId,
    keyId: keyId != null ? keyId() : this.keyId,
    connectTimeoutSeconds: connectTimeoutSeconds ?? this.connectTimeoutSeconds,
    keepAliveSeconds: keepAliveSeconds ?? this.keepAliveSeconds,
    jumpHostId: jumpHostId != null ? jumpHostId() : this.jumpHostId,
    remotePath: remotePath ?? this.remotePath,
    localPath: localPath ?? this.localPath,
    conflictPolicy: conflictPolicy ?? this.conflictPolicy,
    preserveTimestamps: preserveTimestamps ?? this.preserveTimestamps,
    showHiddenFiles: showHiddenFiles ?? this.showHiddenFiles,
    favorite: favorite ?? this.favorite,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastConnectedAt: lastConnectedAt != null ? lastConnectedAt() : this.lastConnectedAt,
    connectCount: connectCount ?? this.connectCount,
    proxyId: proxyId != null ? proxyId() : this.proxyId,
    agentKeyFingerprint: agentKeyFingerprint != null ? agentKeyFingerprint() : this.agentKeyFingerprint,
  );

  /// Options stored as JSON in one column, so adding one needs no migration.
  Map<String, Object?> get options => {
    'remotePath': remotePath,
    'localPath': localPath,
    'conflictPolicy': conflictPolicy.name,
    'preserveTimestamps': preserveTimestamps,
    'showHiddenFiles': showHiddenFiles,
  };

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'host': host,
    'port': port,
    'username': username,
    'description': description,
    'groupId': groupId,
    'tags': tags,
    'authMethod': authMethod.name,
    'credentialId': credentialId,
    'keyId': keyId,
    'connectTimeoutSeconds': connectTimeoutSeconds,
    'keepAliveSeconds': keepAliveSeconds,
    'jumpHostId': jumpHostId,
    ...options,
    'favorite': favorite,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'lastConnectedAt': lastConnectedAt?.toUtc().toIso8601String(),
    'connectCount': connectCount,
    'proxyId': proxyId,
    'agentKeyFingerprint': agentKeyFingerprint,
  };

  static SftpProfile fromJson(Map<String, Object?> j) {
    DateTime date(String k) => DateTime.tryParse((j[k] as String?) ?? '')?.toLocal() ?? DateTime.now();
    final last = j['lastConnectedAt'] as String?;
    return SftpProfile(
      id: j['id']! as String,
      name: (j['name'] as String?) ?? 'SFTP server',
      host: (j['host'] as String?) ?? '',
      port: ((j['port'] as num?)?.toInt() ?? 22).clamp(1, 65535),
      username: (j['username'] as String?) ?? '',
      description: (j['description'] as String?) ?? '',
      groupId: j['groupId'] as String?,
      tags: ((j['tags'] as List<Object?>?) ?? const []).whereType<String>().toList(),
      authMethod: AuthMethod.parse(j['authMethod'] as String?),
      credentialId: j['credentialId'] as String?,
      keyId: j['keyId'] as String?,
      connectTimeoutSeconds: ((j['connectTimeoutSeconds'] as num?)?.toInt() ?? 15).clamp(1, 600),
      keepAliveSeconds: ((j['keepAliveSeconds'] as num?)?.toInt() ?? 30).clamp(0, 3600),
      jumpHostId: j['jumpHostId'] as String?,
      remotePath: (j['remotePath'] as String?) ?? '',
      localPath: (j['localPath'] as String?) ?? '',
      conflictPolicy: TransferConflictPolicy.parse(j['conflictPolicy'] as String?),
      preserveTimestamps: (j['preserveTimestamps'] as bool?) ?? true,
      showHiddenFiles: (j['showHiddenFiles'] as bool?) ?? false,
      favorite: (j['favorite'] as bool?) ?? false,
      createdAt: date('createdAt'),
      updatedAt: date('updatedAt'),
      lastConnectedAt: last == null ? null : DateTime.tryParse(last)?.toLocal(),
      connectCount: (j['connectCount'] as num?)?.toInt() ?? 0,
      proxyId: j['proxyId'] as String?,
      agentKeyFingerprint: j['agentKeyFingerprint'] as String?,
    );
  }

  /// A new, independent record with the server settings of an SSH
  /// connection. Nothing links the two afterwards.
  static SftpProfile copiedFrom(ConnectionProfile c, {required String id, required DateTime now}) => SftpProfile(
    id: id,
    name: c.name,
    host: c.host,
    port: c.port,
    username: c.username,
    description: c.description,
    groupId: c.groupId,
    tags: c.tags,
    authMethod: c.authMethod,
    credentialId: c.credentialId,
    keyId: c.keyId,
    connectTimeoutSeconds: c.connectTimeoutSeconds,
    keepAliveSeconds: c.keepAliveSeconds,
    jumpHostId: c.jumpHostId,
    proxyId: c.proxyId,
    agentKeyFingerprint: c.agentKeyFingerprint,
    createdAt: now,
    updatedAt: now,
  );
}
