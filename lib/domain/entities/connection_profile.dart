import 'package:collection/collection.dart';

import 'connection_settings.dart';
import 'execution_policy.dart';

/// How the client authenticates to the server.
enum AuthMethod {
  password('Password'),
  publicKey('Private key'),
  agent('SSH agent'),
  keyboardInteractive('Keyboard-interactive');

  const AuthMethod(this.label);
  final String label;

  /// The methods to offer in a form.
  static List<AuthMethod> available({required bool includeAgent}) => [
    for (final m in values)
      if (m != agent || includeAgent) m,
  ];

  static AuthMethod parse(String? v) => AuthMethod.values.firstWhereOrNull((e) => e.name == v) ?? AuthMethod.password;
}

/// Free-form environment classification shown as a coloured badge.
enum EnvironmentTag {
  none(''),
  production('Production'),
  staging('Staging'),
  development('Development'),
  testing('Testing');

  const EnvironmentTag(this.label);
  final String label;

  static EnvironmentTag parse(String? v) =>
      EnvironmentTag.values.firstWhereOrNull((e) => e.name == v) ?? EnvironmentTag.none;

  /// How careful one should be typing into it: production first, then
  /// staging, testing, development, none.
  int get severity => switch (this) {
    production => 4,
    staging => 3,
    testing => 2,
    development => 1,
    none => 0,
  };

  /// The most severe of [tags], for something that holds several servers
  /// (a terminal tab split into panes); none when [tags] is empty.
  static EnvironmentTag mostSevere(Iterable<EnvironmentTag> tags) =>
      tags.fold(none, (worst, t) => t.severity > worst.severity ? t : worst);
}

/// A saved server. Contains no secrets: credentials are referenced by id and
/// their secret material lives in the OS credential store.
class ConnectionProfile {
  const ConnectionProfile({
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
    this.terminalProfileId,
    this.startupCommand = '',
    this.connectTimeoutSeconds = 15,
    this.keepAliveSeconds = 30,
    this.compression = false,
    this.jumpHostId,
    this.proxyJump = '',
    this.environment = EnvironmentTag.none,
    this.executionPolicy = ExecutionPolicy.standard,
    this.metadata = const {},
    this.favorite = false,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
    this.lastConnectedAt,
    this.connectCount = 0,
    this.agentForwarding = AgentForwarding.off,
    this.proxyId,
    this.envVars = const [],
    this.agentKeyFingerprint,
    this.inheritedFields = const {},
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

  /// Reference to a saved password credential.
  final String? credentialId;

  /// Reference to a saved SSH key.
  final String? keyId;
  final String? terminalProfileId;
  final String startupCommand;
  final int connectTimeoutSeconds;
  final int keepAliveSeconds;

  /// Stored preference. The SSH engine (dartssh2) does not implement zlib
  /// compression, so this is advisory; see DEVELOPMENT_STATUS.md.
  final bool compression;

  /// Another saved profile used as a jump host (preferred over [proxyJump]).
  final String? jumpHostId;

  /// OpenSSH-style `ProxyJump` spec (`user@host:port[,next]`) used when no
  /// saved jump profile is selected, e.g. after importing ~/.ssh/config.
  final String proxyJump;
  final EnvironmentTag environment;

  /// What the app may run here without a terminal.
  final ExecutionPolicy executionPolicy;

  /// Arbitrary key/value notes (location, owner, ticket...). Never secrets.
  final Map<String, String> metadata;
  final bool favorite;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastConnectedAt;
  final int connectCount;

  /// Whether the server may use the keys in this computer's SSH agent.
  final AgentForwarding agentForwarding;

  /// A saved [NetworkProxy] to reach the server (or its first jump host)
  /// through; null to connect directly.
  final String? proxyId;

  /// Variables sent when a terminal opens. Secret values are not here: they
  /// live in the credential store (`SecretScope.connection`).
  final List<ConnectionEnvVar> envVars;

  /// With [AuthMethod.agent]: offer only the agent key with this `SHA256:`
  /// fingerprint (and its certificate), not every key the agent holds.
  final String? agentKeyFingerprint;

  /// Settings taken from the group rather than from this record. Empty, as
  /// for every connection saved before group settings, means none.
  final Set<InheritableField> inheritedFields;

  String get displayAddress => port == 22 ? '$username@$host' : '$username@$host:$port';

  ConnectionProfile copyWith({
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
    String? Function()? terminalProfileId,
    String? startupCommand,
    int? connectTimeoutSeconds,
    int? keepAliveSeconds,
    bool? compression,
    String? Function()? jumpHostId,
    String? proxyJump,
    EnvironmentTag? environment,
    ExecutionPolicy? executionPolicy,
    Map<String, String>? metadata,
    bool? favorite,
    int? sortOrder,
    DateTime? updatedAt,
    DateTime? Function()? lastConnectedAt,
    int? connectCount,
    String? id,
    DateTime? createdAt,
    AgentForwarding? agentForwarding,
    String? Function()? proxyId,
    List<ConnectionEnvVar>? envVars,
    String? Function()? agentKeyFingerprint,
    Set<InheritableField>? inheritedFields,
  }) {
    return ConnectionProfile(
      id: id ?? this.id,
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
      terminalProfileId: terminalProfileId != null ? terminalProfileId() : this.terminalProfileId,
      startupCommand: startupCommand ?? this.startupCommand,
      connectTimeoutSeconds: connectTimeoutSeconds ?? this.connectTimeoutSeconds,
      keepAliveSeconds: keepAliveSeconds ?? this.keepAliveSeconds,
      compression: compression ?? this.compression,
      jumpHostId: jumpHostId != null ? jumpHostId() : this.jumpHostId,
      proxyJump: proxyJump ?? this.proxyJump,
      environment: environment ?? this.environment,
      executionPolicy: executionPolicy ?? this.executionPolicy,
      metadata: metadata ?? this.metadata,
      favorite: favorite ?? this.favorite,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastConnectedAt: lastConnectedAt != null ? lastConnectedAt() : this.lastConnectedAt,
      connectCount: connectCount ?? this.connectCount,
      agentForwarding: agentForwarding ?? this.agentForwarding,
      proxyId: proxyId != null ? proxyId() : this.proxyId,
      envVars: envVars ?? this.envVars,
      agentKeyFingerprint: agentKeyFingerprint != null ? agentKeyFingerprint() : this.agentKeyFingerprint,
      inheritedFields: inheritedFields ?? this.inheritedFields,
    );
  }

  /// Portable representation used for export. Contains references only;
  /// secret environment values are written empty.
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
    'terminalProfileId': terminalProfileId,
    'startupCommand': startupCommand,
    'connectTimeoutSeconds': connectTimeoutSeconds,
    'keepAliveSeconds': keepAliveSeconds,
    'compression': compression,
    'jumpHostId': jumpHostId,
    'proxyJump': proxyJump,
    'environment': environment.name,
    'executionPolicy': executionPolicy.name,
    'metadata': metadata,
    'favorite': favorite,
    'sortOrder': sortOrder,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'agentForwarding': agentForwarding.name,
    'proxyId': proxyId,
    'envVars': ConnectionEnvVar.encodeList(envVars),
    'agentKeyFingerprint': agentKeyFingerprint,
    'inheritedFields': InheritableField.encode(inheritedFields),
  };

  /// Reads [toJson]. Keys missing from older files give today's behaviour:
  /// no forwarding, no proxy, no variables, nothing inherited.
  static ConnectionProfile fromJson(Map<String, Object?> j) {
    DateTime date(Object? v) => v is String ? DateTime.parse(v) : DateTime.now();
    return ConnectionProfile(
      id: j['id']! as String,
      name: (j['name'] as String?) ?? (j['host']! as String),
      host: j['host']! as String,
      port: (j['port'] as num?)?.toInt() ?? 22,
      username: (j['username'] as String?) ?? '',
      description: (j['description'] as String?) ?? '',
      groupId: j['groupId'] as String?,
      tags: ((j['tags'] as List<Object?>?) ?? const []).whereType<String>().toList(),
      authMethod: AuthMethod.parse(j['authMethod'] as String?),
      credentialId: j['credentialId'] as String?,
      keyId: j['keyId'] as String?,
      terminalProfileId: j['terminalProfileId'] as String?,
      startupCommand: (j['startupCommand'] as String?) ?? '',
      connectTimeoutSeconds: (j['connectTimeoutSeconds'] as num?)?.toInt() ?? 15,
      keepAliveSeconds: (j['keepAliveSeconds'] as num?)?.toInt() ?? 30,
      compression: (j['compression'] as bool?) ?? false,
      jumpHostId: j['jumpHostId'] as String?,
      proxyJump: (j['proxyJump'] as String?) ?? '',
      environment: EnvironmentTag.parse(j['environment'] as String?),
      executionPolicy: ExecutionPolicy.parse(switch (j['executionPolicy']) {
        final String name => name,
        null => null,
        // Present but not a name: read as unknown, which is the safe "off".
        final other => '$other',
      }),
      metadata: ((j['metadata'] as Map<String, Object?>?) ?? const {}).map((k, v) => MapEntry(k, v.toString())),
      favorite: (j['favorite'] as bool?) ?? false,
      sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
      createdAt: date(j['createdAt']),
      updatedAt: date(j['updatedAt']),
      agentForwarding: AgentForwarding.parse(j['agentForwarding'] as String?),
      proxyId: j['proxyId'] as String?,
      envVars: ConnectionEnvVar.decodeList(j['envVars']),
      agentKeyFingerprint: j['agentKeyFingerprint'] as String?,
      inheritedFields: InheritableField.decode(j['inheritedFields']),
    );
  }
}
