import '../../domain/entities/entities.dart';

/// Writes connections as an OpenSSH config. Contains no secrets.
class SshConfigExporter {
  const SshConfigExporter._();

  /// Control characters could start a new directive (say, a ProxyCommand
  /// that ssh would execute), so a crafted profile must not get them
  /// through to the file.
  static String _value(String v) => v.replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ').trim();

  static String export(List<ConnectionProfile> profiles, List<SshKeyMetadata> keys) {
    final byId = {for (final p in profiles) p.id: p};
    final aliases = <String, String>{};
    final used = <String>{};
    for (final p in profiles) {
      var alias = p.name.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');
      if (alias.isEmpty) alias = p.host;
      var candidate = alias;
      for (var i = 2; !used.add(candidate); i++) {
        candidate = '$alias-$i';
      }
      aliases[p.id] = candidate;
    }
    final b = StringBuffer(
      '# Exported by Handu Connection Manager on ${DateTime.now().toIso8601String()}\n# Contains no passwords or private keys.\n',
    );
    for (final p in profiles) {
      b
        ..writeln()
        ..writeln('Host ${aliases[p.id]}')
        ..writeln('    HostName ${_value(p.host)}')
        ..writeln('    User ${_value(p.username)}');
      if (p.port != 22) b.writeln('    Port ${p.port}');
      final jump = p.jumpHostId != null ? aliases[p.jumpHostId] : (p.proxyJump.isEmpty ? null : p.proxyJump);
      if (jump != null && (p.jumpHostId == null || byId.containsKey(p.jumpHostId))) {
        b.writeln('    ProxyJump ${_value(jump)}');
      }
      if (p.keepAliveSeconds > 0) b.writeln('    ServerAliveInterval ${p.keepAliveSeconds}');
      b.writeln('    ConnectTimeout ${p.connectTimeoutSeconds}');
      if (p.compression) b.writeln('    Compression yes');
      final key = keys.where((k) => k.id == p.keyId).firstOrNull;
      if (key != null) b.writeln('    # IdentityFile ~/.ssh/<file for "${_value(key.label)}" ${key.fingerprint}>');
      if (p.authMethod == AuthMethod.password) b.writeln('    PreferredAuthentications password,keyboard-interactive');
    }
    return b.toString();
  }
}
