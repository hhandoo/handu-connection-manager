import 'package:collection/collection.dart';
import 'package:uuid/uuid.dart';

import 'connection_profile.dart';
import 'execution_policy.dart';

/// Whether the server may use the keys in this computer's SSH agent.
///
/// Ordered from the most to the least restrictive: an import or a group
/// default never moves a connection further down this list on its own.
enum AgentForwarding {
  off('Off'),
  ask('Ask before each use'),
  on('On');

  const AgentForwarding(this.label);
  final String label;

  /// Unknown values read as [off].
  static AgentForwarding parse(String? v) => values.firstWhereOrNull((e) => e.name == v) ?? AgentForwarding.off;

  /// Whether this lets the server use keys more freely than [other].
  bool allowsMoreThan(AgentForwarding other) => index > other.index;
}

/// An environment variable sent when a terminal opens on a server.
///
/// A secret variable's value lives in the OS credential store under a name
/// made from the owner's id and [id] (see `SecretScope`); [toJson] never
/// writes it, so it cannot reach the database, a log or a plain export.
class ConnectionEnvVar {
  const ConnectionEnvVar({required this.id, required this.name, this.value = '', this.secret = false});

  /// Stable id: the secret's name in the credential store is made from it,
  /// so renaming the variable keeps its secret.
  final String id;
  final String name;

  /// The value of a plain variable. For a secret one this is empty once
  /// saved, and holds the new value only while the editor has it.
  final String value;
  final bool secret;

  /// The most variables one connection or group may set.
  static const maxCount = 32;

  /// The longest value, in UTF-8 bytes.
  static const maxValueBytes = 4096;

  static final nameRule = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$');
  static final _idRule = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
  static final _secretName = RegExp('TOKEN|SECRET|PASS|KEY|AUTH|CRED|SESSION', caseSensitive: false);

  /// Whether a variable called [name] probably holds a secret, so the editor
  /// marks it secret when it is added.
  static bool looksSecret(String name) => _secretName.hasMatch(name);

  /// Whether [id] can be used in a credential-store name.
  static bool isValidId(String id) => _idRule.hasMatch(id);

  /// A new variable with a fresh id.
  static ConnectionEnvVar create(String name, {String value = '', bool? secret}) =>
      ConnectionEnvVar(id: const Uuid().v4(), name: name, value: value, secret: secret ?? looksSecret(name));

  /// What is wrong with this variable, or null.
  String? validate() {
    if (!nameRule.hasMatch(name)) {
      return '"$name" is not a valid variable name: use letters, digits and _, not starting with a digit, '
          'at most 64 characters.';
    }
    if (value.contains('\x00')) return '$name: the value cannot contain a NUL character.';
    if (_utf8Length(value) > maxValueBytes) return '$name: the value is longer than $maxValueBytes bytes.';
    return null;
  }

  /// Problems with a whole list: each variable, repeated names and the count.
  static List<String> validateAll(List<ConnectionEnvVar> vars) {
    final problems = [for (final v in vars) ?v.validate()];
    if (vars.length > maxCount) problems.add('At most $maxCount variables can be set.');
    final seen = <String>{};
    for (final v in vars) {
      if (!seen.add(v.name)) problems.add('${v.name}: set more than once.');
    }
    return problems;
  }

  ConnectionEnvVar copyWith({String? name, String? value, bool? secret}) =>
      ConnectionEnvVar(id: id, name: name ?? this.name, value: value ?? this.value, secret: secret ?? this.secret);

  /// A secret's value is never written.
  Map<String, Object?> toJson() => {'id': id, 'name': name, 'value': secret ? '' : value, 'secret': secret};

  /// Reads one variable; null when [raw] is not one.
  static ConnectionEnvVar? fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final name = raw['name'];
    if (name is! String) return null;
    final id = raw['id'];
    final secret = raw['secret'] == true;
    return ConnectionEnvVar(
      id: id is String && isValidId(id) ? id : const Uuid().v4(),
      name: name,
      // A secret's value in a file or column is never trusted as its value.
      value: secret ? '' : ((raw['value'] as String?) ?? ''),
      secret: secret,
    );
  }

  /// Reads a list stored as JSON; anything unreadable is left out.
  static List<ConnectionEnvVar> decodeList(Object? raw) =>
      raw is List<Object?> ? [for (final e in raw) ?fromJson(e)].take(maxCount).toList(growable: false) : const [];

  static List<Map<String, Object?>> encodeList(List<ConnectionEnvVar> vars) => [for (final v in vars) v.toJson()];

  @override
  bool operator ==(Object other) =>
      other is ConnectionEnvVar &&
      other.id == id &&
      other.name == name &&
      other.value == value &&
      other.secret == secret;

  @override
  int get hashCode => Object.hash(id, name, value, secret);

  @override
  String toString() => 'ConnectionEnvVar($name${secret ? ', secret' : ''})';

  static int _utf8Length(String s) {
    var n = 0;
    for (final rune in s.runes) {
      n += rune < 0x80
          ? 1
          : rune < 0x800
          ? 2
          : rune < 0x10000
          ? 3
          : 4;
    }
    return n;
  }
}

/// A connection setting a group can give its connections. A connection
/// lists the ones it takes from its group in
/// [ConnectionProfile.inheritedFields]; an empty list means it uses its own
/// values only, as every connection did before group settings existed.
///
/// [login] and [jump] are bundles: the method with its password or key,
/// and the jump host with its ProxyJump text, always come from one place.
enum InheritableField {
  username('Username'),
  port('Port'),
  login('Login method and secret'),
  jump('Jump host'),
  proxy('Proxy'),
  connectTimeout('Connect timeout'),
  keepAlive('Keep-alive'),
  compression('Compression'),
  terminalProfile('Terminal profile'),
  startupCommand('Startup command'),
  envVars('Environment variables'),
  agentForwarding('Agent forwarding'),
  executionPolicy('Commands from the app'),
  environment('Environment badge');

  const InheritableField(this.label);
  final String label;

  /// Reads a stored list of names; unknown names are ignored.
  static Set<InheritableField> decode(Object? raw) =>
      raw is List<Object?> ? {for (final name in raw) ?values.firstWhereOrNull((e) => e.name == name)} : const {};

  /// Names in declaration order, so equal sets store the same text.
  static List<String> encode(Set<InheritableField> fields) => [
    for (final f in values)
      if (fields.contains(f)) f.name,
  ];
}

/// Settings a group gives the connections inside it (and in its subgroups)
/// that inherit them. Every slot is optional: null means the group sets
/// nothing there and the next group up, or the app default, applies.
///
/// Holds no secrets: passwords and keys are referenced by id, and secret
/// environment values live in the credential store.
class GroupDefaults {
  const GroupDefaults({
    required this.groupId,
    this.username,
    this.port,
    this.authMethod,
    this.credentialId,
    this.keyId,
    this.jumpHostId,
    this.proxyJump,
    this.proxyId,
    this.connectTimeoutSeconds,
    this.keepAliveSeconds,
    this.compression,
    this.terminalProfileId,
    this.startupCommand,
    this.executionPolicy,
    this.environment,
    this.agentForwarding,
    this.envVars,
  });

  final String groupId;
  final String? username;
  final int? port;

  /// The login bundle: the method, with the password or key it uses.
  final AuthMethod? authMethod;
  final String? credentialId;
  final String? keyId;

  /// The jump bundle: a saved jump host, or ProxyJump text.
  final String? jumpHostId;
  final String? proxyJump;
  final String? proxyId;
  final int? connectTimeoutSeconds;
  final int? keepAliveSeconds;
  final bool? compression;
  final String? terminalProfileId;
  final String? startupCommand;
  final ExecutionPolicy? executionPolicy;
  final EnvironmentTag? environment;
  final AgentForwarding? agentForwarding;

  /// Merged with the connection's own: a connection's variable of the same
  /// name wins.
  final List<ConnectionEnvVar>? envVars;

  /// Whether the group sets nothing at all.
  bool get isEmpty => InheritableField.values.every((f) => !sets(f));

  /// Whether the group gives a value for [field].
  bool sets(InheritableField field) => switch (field) {
    InheritableField.username => username != null,
    InheritableField.port => port != null,
    InheritableField.login => authMethod != null,
    InheritableField.jump => jumpHostId != null || proxyJump != null,
    InheritableField.proxy => proxyId != null,
    InheritableField.connectTimeout => connectTimeoutSeconds != null,
    InheritableField.keepAlive => keepAliveSeconds != null,
    InheritableField.compression => compression != null,
    InheritableField.terminalProfile => terminalProfileId != null,
    InheritableField.startupCommand => startupCommand != null,
    InheritableField.envVars => envVars != null,
    InheritableField.agentForwarding => agentForwarding != null,
    InheritableField.executionPolicy => executionPolicy != null,
    InheritableField.environment => environment != null,
  };

  GroupDefaults copyWith({
    String? Function()? username,
    int? Function()? port,
    AuthMethod? Function()? authMethod,
    String? Function()? credentialId,
    String? Function()? keyId,
    String? Function()? jumpHostId,
    String? Function()? proxyJump,
    String? Function()? proxyId,
    int? Function()? connectTimeoutSeconds,
    int? Function()? keepAliveSeconds,
    bool? Function()? compression,
    String? Function()? terminalProfileId,
    String? Function()? startupCommand,
    ExecutionPolicy? Function()? executionPolicy,
    EnvironmentTag? Function()? environment,
    AgentForwarding? Function()? agentForwarding,
    List<ConnectionEnvVar>? Function()? envVars,
  }) => GroupDefaults(
    groupId: groupId,
    username: username != null ? username() : this.username,
    port: port != null ? port() : this.port,
    authMethod: authMethod != null ? authMethod() : this.authMethod,
    credentialId: credentialId != null ? credentialId() : this.credentialId,
    keyId: keyId != null ? keyId() : this.keyId,
    jumpHostId: jumpHostId != null ? jumpHostId() : this.jumpHostId,
    proxyJump: proxyJump != null ? proxyJump() : this.proxyJump,
    proxyId: proxyId != null ? proxyId() : this.proxyId,
    connectTimeoutSeconds: connectTimeoutSeconds != null ? connectTimeoutSeconds() : this.connectTimeoutSeconds,
    keepAliveSeconds: keepAliveSeconds != null ? keepAliveSeconds() : this.keepAliveSeconds,
    compression: compression != null ? compression() : this.compression,
    terminalProfileId: terminalProfileId != null ? terminalProfileId() : this.terminalProfileId,
    startupCommand: startupCommand != null ? startupCommand() : this.startupCommand,
    executionPolicy: executionPolicy != null ? executionPolicy() : this.executionPolicy,
    environment: environment != null ? environment() : this.environment,
    agentForwarding: agentForwarding != null ? agentForwarding() : this.agentForwarding,
    envVars: envVars != null ? envVars() : this.envVars,
  );

  /// Unset slots are left out.
  Map<String, Object?> toJson() => {
    'groupId': groupId,
    'username': ?username,
    'port': ?port,
    'authMethod': ?authMethod?.name,
    'credentialId': ?credentialId,
    'keyId': ?keyId,
    'jumpHostId': ?jumpHostId,
    'proxyJump': ?proxyJump,
    'proxyId': ?proxyId,
    'connectTimeoutSeconds': ?connectTimeoutSeconds,
    'keepAliveSeconds': ?keepAliveSeconds,
    'compression': ?compression,
    'terminalProfileId': ?terminalProfileId,
    'startupCommand': ?startupCommand,
    'executionPolicy': ?executionPolicy?.name,
    'environment': ?environment?.name,
    'agentForwarding': ?agentForwarding?.name,
    if (envVars case final vars?) 'envVars': ConnectionEnvVar.encodeList(vars),
  };

  static GroupDefaults fromJson(Map<String, Object?> j) {
    int? number(String k, int min, int max) => (j[k] as num?)?.toInt().clamp(min, max);
    T? named<T extends Enum>(List<T> values, String k) => values.firstWhereOrNull((e) => e.name == j[k]);
    return GroupDefaults(
      groupId: j['groupId']! as String,
      username: j['username'] as String?,
      port: number('port', 1, 65535),
      authMethod: named(AuthMethod.values, 'authMethod'),
      credentialId: j['credentialId'] as String?,
      keyId: j['keyId'] as String?,
      jumpHostId: j['jumpHostId'] as String?,
      proxyJump: j['proxyJump'] as String?,
      proxyId: j['proxyId'] as String?,
      connectTimeoutSeconds: number('connectTimeoutSeconds', 1, 600),
      keepAliveSeconds: number('keepAliveSeconds', 0, 3600),
      compression: j['compression'] as bool?,
      terminalProfileId: j['terminalProfileId'] as String?,
      startupCommand: j['startupCommand'] as String?,
      // An unknown policy name is read as the strictest one, as for a
      // connection.
      executionPolicy: j['executionPolicy'] == null ? null : ExecutionPolicy.parse('${j['executionPolicy']}'),
      environment: named(EnvironmentTag.values, 'environment'),
      agentForwarding: named(AgentForwarding.values, 'agentForwarding'),
      envVars: j['envVars'] == null ? null : ConnectionEnvVar.decodeList(j['envVars']),
    );
  }
}
