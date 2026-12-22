import '../../../domain/entities/entities.dart';
import '../../../domain/services/connection_settings_resolver.dart';

/// The saved records group settings refer to, for showing their values.
class GroupValueLookups {
  const GroupValueLookups({
    this.keys = const [],
    this.credentials = const [],
    this.connections = const [],
    this.proxies = const [],
    this.terminalProfiles = const [],
  });

  final List<SshKeyMetadata> keys;
  final List<CredentialMetadata> credentials;
  final List<ConnectionProfile> connections;
  final List<NetworkProxy> proxies;
  final List<TerminalProfile> terminalProfiles;
}

/// The group that gives [field] to a connection in [groupId], nearest
/// first, with its settings; null when none does.
({ConnectionGroup group, GroupDefaults defaults})? groupSetting(
  InheritableField field,
  String? groupId, {
  required List<ConnectionGroup> groups,
  required List<GroupDefaults> defaults,
}) {
  if (groupId == null) return null;
  final byId = {for (final g in groups) g.id: g};
  final settings = {for (final d in defaults) d.groupId: d};
  for (final id in ConnectionSettingsResolver.ancestry(groupId, byId)) {
    final d = settings[id];
    if (d != null && d.sets(field)) return (group: byId[id]!, defaults: d);
  }
  return null;
}

/// A group's value for [field], as one line. A reference to a record that
/// was deleted since reads as "not set", with why: it never falls through
/// to another group's value.
String groupValueLabel(InheritableField field, GroupDefaults d, GroupValueLookups l) {
  String name<T>(List<T> list, String? id, String Function(T) label, bool Function(T) match, String gone) {
    if (id == null) return gone;
    final found = list.where(match).firstOrNull;
    return found == null ? gone : label(found);
  }

  return switch (field) {
    InheritableField.username => d.username ?? '',
    InheritableField.port => '${d.port}',
    InheritableField.login => switch (d.authMethod) {
      AuthMethod.publicKey =>
        'Key: ${name(l.keys, d.keyId, (k) => k.label, (k) => k.id == d.keyId, 'not set (the key was deleted)')}',
      AuthMethod.password || AuthMethod.keyboardInteractive =>
        '${d.authMethod!.label}: ${d.credentialId == null ? 'asked when connecting' : name(l.credentials, d.credentialId, (c) => 'saved (${c.label})', (c) => c.id == d.credentialId, 'not set (the saved password was deleted)')}',
      final m? => m.label,
      null => '',
    },
    InheritableField.jump =>
      d.jumpHostId != null
          ? 'Via ${name(l.connections, d.jumpHostId, (c) => c.name, (c) => c.id == d.jumpHostId, 'a deleted connection')}'
          : (d.proxyJump ?? '').isEmpty
          ? 'No jump host'
          : 'ProxyJump ${d.proxyJump}',
    InheritableField.proxy => name(
      l.proxies,
      d.proxyId,
      (p) => '${p.name} (${p.address})',
      (p) => p.id == d.proxyId,
      'Missing proxy',
    ),
    InheritableField.connectTimeout => '${d.connectTimeoutSeconds} s',
    InheritableField.keepAlive => d.keepAliveSeconds == 0 ? 'Off' : '${d.keepAliveSeconds} s',
    InheritableField.compression => d.compression == true ? 'Requested' : 'Not requested',
    InheritableField.terminalProfile =>
      d.terminalProfileId == null
          ? 'Default'
          : name(
              l.terminalProfiles,
              d.terminalProfileId,
              (t) => t.name,
              (t) => t.id == d.terminalProfileId,
              'Default (the profile was deleted)',
            ),
    InheritableField.startupCommand => (d.startupCommand ?? '').isEmpty ? 'None' : d.startupCommand!,
    InheritableField.envVars =>
      (d.envVars ?? const []).isEmpty
          ? 'None'
          : d.envVars!.map((v) => v.secret ? '${v.name} (secret)' : v.name).join(', '),
    InheritableField.agentForwarding => d.agentForwarding?.label ?? '',
    InheritableField.executionPolicy => d.executionPolicy?.label ?? '',
    InheritableField.environment =>
      d.environment == null || d.environment == EnvironmentTag.none ? 'Not set' : d.environment!.label,
  };
}

/// The app's default for [field], as one line: what a connection that
/// takes [field] from its groups gets when none sets it.
String appDefaultLabel(InheritableField field, AppSettings s) => switch (field) {
  InheritableField.username => s.defaultUsername.isEmpty ? 'its own' : s.defaultUsername,
  InheritableField.port => '${s.defaultPort}',
  InheritableField.login => 'Password, asked when connecting',
  InheritableField.jump => 'No jump host',
  InheritableField.proxy => 'None (connect directly)',
  InheritableField.connectTimeout => '${s.connectTimeoutSeconds} s',
  InheritableField.keepAlive => s.keepAliveSeconds == 0 ? 'Off' : '${s.keepAliveSeconds} s',
  InheritableField.compression => s.compression ? 'Requested' : 'Not requested',
  InheritableField.terminalProfile => 'Default',
  InheritableField.startupCommand => 'None',
  InheritableField.envVars => 'Its own only',
  InheritableField.agentForwarding => AgentForwarding.off.label,
  InheritableField.executionPolicy => ExecutionPolicy.standard.label,
  InheritableField.environment => 'Not set',
};
