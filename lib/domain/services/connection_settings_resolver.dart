import '../entities/connection_group.dart';
import '../entities/connection_profile.dart';
import '../entities/connection_settings.dart';

/// A connection with its group settings applied.
class ResolvedConnection {
  const ResolvedConnection(this.profile, {this.envVarGroups = const {}});

  /// The connection as it is used: every inherited field holds the group's
  /// value.
  final ConnectionProfile profile;

  /// For environment variables that came from a group: variable id to the
  /// id of that group, whose credential store scope holds a secret value.
  /// Variables not listed are the connection's own.
  final Map<String, String> envVarGroups;
}

/// Turns a saved connection into the one that is used, by applying the
/// settings of the groups it sits in to the fields it inherits
/// ([ConnectionProfile.inheritedFields]).
///
/// Pure: callers load the group tree and the group settings once and pass
/// them in. A connection that inherits nothing (every connection saved
/// before group settings existed) comes back unchanged, the same object.
///
/// Rules:
/// * An inherited field takes the value of the nearest group up the chain
///   that sets it. If none does, the connection keeps its own stored value.
/// * The login (method with its password or key) and the jump (saved jump
///   host or ProxyJump text) are bundles: each comes whole from one place.
///   A group's jump that names the connection itself is dropped.
/// * Environment variables merge from the outermost group in, and the
///   connection's own variables win over a group's of the same name.
/// * SFTP records are never resolved against groups.
class ConnectionSettingsResolver {
  const ConnectionSettingsResolver();

  /// The effective profile for [profile]. [groups] is every group by id,
  /// [defaults] every group's settings by group id.
  ConnectionProfile resolve(
    ConnectionProfile profile, {
    required Map<String, ConnectionGroup> groups,
    required Map<String, GroupDefaults> defaults,
  }) => resolveDetailed(profile, groups: groups, defaults: defaults).profile;

  /// [resolve], also saying which group each inherited variable came from.
  ResolvedConnection resolveDetailed(
    ConnectionProfile profile, {
    required Map<String, ConnectionGroup> groups,
    required Map<String, GroupDefaults> defaults,
  }) {
    final fields = profile.inheritedFields;
    if (fields.isEmpty || profile.groupId == null) return ResolvedConnection(profile);
    final chain = [for (final id in ancestry(profile.groupId!, groups)) ?defaults[id]];
    if (chain.isEmpty) return ResolvedConnection(profile);

    GroupDefaults? nearest(InheritableField f) => chain.where((d) => d.sets(f)).firstOrNull;
    var p = profile;
    var envGroups = const <String, String>{};
    for (final field in InheritableField.values) {
      if (!fields.contains(field)) continue;
      if (field == InheritableField.envVars) {
        final merged = _mergeEnv(profile.envVars, chain);
        p = p.copyWith(envVars: merged.$1);
        envGroups = merged.$2;
        continue;
      }
      final d = nearest(field);
      if (d == null) continue;
      p = switch (field) {
        InheritableField.username => p.copyWith(username: d.username),
        InheritableField.port => p.copyWith(port: d.port),
        InheritableField.login => p.copyWith(
          authMethod: d.authMethod,
          credentialId: () => d.credentialId,
          keyId: () => d.keyId,
        ),
        InheritableField.jump =>
          d.jumpHostId == profile.id
              ? p.copyWith(jumpHostId: () => null, proxyJump: '')
              : p.copyWith(jumpHostId: () => d.jumpHostId, proxyJump: d.jumpHostId != null ? '' : (d.proxyJump ?? '')),
        InheritableField.proxy => p.copyWith(proxyId: () => d.proxyId),
        InheritableField.connectTimeout => p.copyWith(connectTimeoutSeconds: d.connectTimeoutSeconds),
        InheritableField.keepAlive => p.copyWith(keepAliveSeconds: d.keepAliveSeconds),
        InheritableField.compression => p.copyWith(compression: d.compression),
        InheritableField.terminalProfile => p.copyWith(terminalProfileId: () => d.terminalProfileId),
        InheritableField.startupCommand => p.copyWith(startupCommand: d.startupCommand),
        InheritableField.agentForwarding => p.copyWith(agentForwarding: d.agentForwarding),
        InheritableField.executionPolicy => p.copyWith(executionPolicy: d.executionPolicy),
        InheritableField.environment => p.copyWith(environment: d.environment),
        InheritableField.envVars => p,
      };
    }
    return ResolvedConnection(p, envVarGroups: envGroups);
  }

  /// [groupId] and its ancestors, nearest first. Stops at a missing parent
  /// or a loop, so a damaged tree cannot hang the caller.
  static List<String> ancestry(String groupId, Map<String, ConnectionGroup> groups) {
    final out = <String>[];
    final seen = <String>{};
    String? id = groupId;
    while (id != null && seen.add(id)) {
      final group = groups[id];
      if (group == null) break;
      out.add(id);
      id = group.parentId;
    }
    return out;
  }

  /// Outermost group first, the connection last: later names win.
  static (List<ConnectionEnvVar>, Map<String, String>) _mergeEnv(
    List<ConnectionEnvVar> own,
    List<GroupDefaults> nearestFirst,
  ) {
    final byName = <String, (ConnectionEnvVar, String?)>{};
    for (final d in nearestFirst.reversed) {
      for (final v in d.envVars ?? const <ConnectionEnvVar>[]) {
        byName.remove(v.name);
        byName[v.name] = (v, d.groupId);
      }
    }
    for (final v in own) {
      byName.remove(v.name);
      byName[v.name] = (v, null);
    }
    final vars = [for (final e in byName.values) e.$1].take(ConnectionEnvVar.maxCount).toList(growable: false);
    final groupsById = {
      for (final e in byName.values)
        if (e.$2 != null) e.$1.id: e.$2!,
    };
    return (vars, groupsById);
  }
}
