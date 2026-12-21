import '../../domain/entities/entities.dart';

/// Writes connections as an OpenSSH config. Contains no secrets.
class SshConfigExporter {
  const SshConfigExporter._();

  /// Control characters could start a new directive (say, a ProxyCommand
  /// that ssh would execute), so a crafted profile must not get them
  /// through to the file.
  static String _value(String v) => v.replaceAll(RegExp(r'[\x00-\x1F\x7F-\x9F\u2028\u2029]+'), ' ').trim();

  /// A `Host` alias: one word that ssh_config reads as a plain name, not as
  /// a pattern.
  static String _alias(String v) =>
      v.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

  /// A value ssh_config reads as one word: in double quotes when it has
  /// spaces or quotes, with `"` and `\` escaped.
  static String _quoted(String v) {
    final clean = _value(v);
    if (clean.isNotEmpty && !RegExp(r'[\s"\\#]').hasMatch(clean)) return clean;
    return '"${clean.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
  }

  /// The names of [profiles] that go through a saved proxy. ssh_config has
  /// no form for the app's proxies, so their Host blocks refuse to connect
  /// (see [export]); the export dialog lists them.
  static List<String> proxiedNames(List<ConnectionProfile> profiles) => [
    for (final p in profiles)
      if (p.proxyId != null) p.name,
  ];

  /// [profiles] as Host blocks. A connection that goes through a saved
  /// proxy (its own or its group's) gets `ProxyCommand false` before any
  /// other route line, so `ssh <alias>` fails instead of connecting
  /// directly, with the proxy named in a comment for the user to set up
  /// themselves. Jumping through such a host fails the same way.
  static String export(
    List<ConnectionProfile> profiles,
    List<SshKeyMetadata> keys, {
    List<NetworkProxy> proxies = const [],
  }) {
    final byId = {for (final p in profiles) p.id: p};
    final aliases = <String, String>{};
    final used = <String>{};
    for (final p in profiles) {
      var alias = _alias(p.name);
      if (alias.isEmpty) alias = _alias(p.host);
      if (alias.isEmpty) alias = 'host';
      var candidate = alias;
      for (var i = 2; !used.add(candidate); i++) {
        candidate = '$alias-$i';
      }
      aliases[p.id] = candidate;
    }
    final b = StringBuffer(
      '# Exported by handuLINK on ${DateTime.now().toIso8601String()}\n# Contains no passwords or private keys.\n',
    );
    for (final p in profiles) {
      b
        ..writeln()
        ..writeln('Host ${aliases[p.id]}')
        ..writeln('    HostName ${_value(p.host)}')
        ..writeln('    User ${_value(p.username)}');
      if (p.port != 22) b.writeln('    Port ${p.port}');
      if (p.proxyId case final proxyId?) {
        final proxy = proxies.where((x) => x.id == proxyId).firstOrNull;
        final named = proxy == null
            ? 'a saved proxy'
            : 'the ${proxy.type.label} proxy "${_value(proxy.name)}" at ${_value(proxy.host)}:${proxy.port}';
        b
          ..writeln('    # handuLINK connects to this host through $named.')
          ..writeln('    # The proxy was not exported: set it up yourself and replace the next line,')
          ..writeln('    # for example with: ProxyCommand nc -X 5 -x <proxy host>:<port> %h %p')
          ..writeln('    # Until then ssh refuses to connect rather than connect directly.')
          ..writeln('    ProxyCommand false');
      }
      final jump = p.jumpHostId != null ? aliases[p.jumpHostId] : (p.proxyJump.isEmpty ? null : p.proxyJump);
      if (jump != null && (p.jumpHostId == null || byId.containsKey(p.jumpHostId))) {
        b.writeln('    ProxyJump ${_value(jump)}');
      }
      if (p.keepAliveSeconds > 0) b.writeln('    ServerAliveInterval ${p.keepAliveSeconds}');
      b.writeln('    ConnectTimeout ${p.connectTimeoutSeconds}');
      if (p.compression) b.writeln('    Compression yes');
      final key = keys.where((k) => k.id == p.keyId).firstOrNull;
      if (key != null) {
        b.writeln('    # IdentityFile ~/.ssh/<file for "${_value(key.label)}" ${_value(key.fingerprint)}>');
        if (key.certificatePath case final cert? when cert.isNotEmpty) {
          b.writeln('    CertificateFile ${_quoted(cert)}');
        }
      }
      // Ask has no ssh_config form: OpenSSH's nearest is yes.
      if (p.agentForwarding != AgentForwarding.off) b.writeln('    ForwardAgent yes');
      // Secret values never leave the credential store.
      final plain = [
        for (final v in p.envVars)
          if (!v.secret && ConnectionEnvVar.nameRule.hasMatch(v.name)) '${v.name}=${_quoted(_value(v.value))}',
      ];
      if (plain.isNotEmpty) b.writeln('    SetEnv ${plain.join(' ')}');
      if (p.authMethod == AuthMethod.password) b.writeln('    PreferredAuthentications password,keyboard-interactive');
    }
    return b.toString();
  }
}
