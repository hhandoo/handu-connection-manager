import '../../core/errors/app_exception.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/connection_profile.dart';
import '../../domain/entities/sftp_profile.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/services/ssh_config_parser.dart';

/// Fully resolved parameters for one SSH hop. Built from a saved profile,
/// a quick-connect form, or a ProxyJump hop.
class SshTarget {
  const SshTarget({
    this.profileId,
    this.sftpProfileId,
    required this.label,
    required this.host,
    this.port = 22,
    required this.username,
    this.authMethod = AuthMethod.password,
    this.credentialId,
    this.keyId,
    this.connectTimeout = const Duration(seconds: 15),
    this.keepAlive = const Duration(seconds: 30),
    this.jumpChain = const [],
    this.startupCommand = '',
    this.terminalProfileId,
    this.tryAgentAndPassword = false,
  });

  /// The saved SSH connection this target came from.
  final String? profileId;

  /// The saved SFTP server this target came from. Never set together with
  /// [profileId]: SSH history and statistics stay with SSH connections.
  final String? sftpProfileId;
  final String label;
  final String host;
  final int port;
  final String username;
  final AuthMethod authMethod;
  final String? credentialId;
  final String? keyId;
  final Duration connectTimeout;

  /// Null or zero disables keep-alive.
  final Duration? keepAlive;

  /// Jump hosts, outermost first.
  final List<SshTarget> jumpChain;
  final String startupCommand;
  final String? terminalProfileId;

  /// For hops without a saved profile (ProxyJump strings): offer agent keys
  /// and fall back to password / keyboard-interactive prompts.
  final bool tryAgentAndPassword;

  /// Key used to cache session-only secrets for this target. It names the
  /// address as well, so a password typed for a saved record is not offered
  /// once the record points at another server or account.
  String get cacheKey {
    final address = '$username@${host.toLowerCase()}:$port';
    if (profileId != null) return '$profileId|$address';
    if (sftpProfileId != null) return 'sftp:$sftpProfileId|$address';
    return address;
  }

  /// Saved in the app, so a password typed for it may be remembered.
  bool get isSaved => profileId != null || sftpProfileId != null;

  String get address => port == 22 ? '$username@$host' : '$username@$host:$port';

  /// The same target detached from any saved profile (quick connect).
  SshTarget withoutProfile() => SshTarget(
    label: label,
    host: host,
    port: port,
    username: username,
    authMethod: authMethod,
    credentialId: credentialId,
    keyId: keyId,
    connectTimeout: connectTimeout,
    keepAlive: keepAlive,
    jumpChain: jumpChain,
    startupCommand: startupCommand,
    terminalProfileId: terminalProfileId,
    tryAgentAndPassword: tryAgentAndPassword,
  );
}

/// Converts saved profiles into [SshTarget]s, resolving jump hosts.
class SshTargetResolver {
  SshTargetResolver(this._connections);

  final ConnectionRepository _connections;
  static const _maxHops = 8;

  Future<SshTarget> resolve(ConnectionProfile profile, AppSettings settings) => _resolve(profile, settings, <String>{});

  /// A saved SFTP server. Its jump host, if any, is an SSH connection whose
  /// own jump hosts come first.
  Future<SshTarget> resolveSftp(SftpProfile profile, AppSettings settings) async {
    final chain = <SshTarget>[];
    if (profile.jumpHostId != null) {
      final jump = await _connections.getById(profile.jumpHostId!);
      if (jump == null) {
        throw AppException(FailureKind.notFound, 'The jump host for "${profile.name}" no longer exists.');
      }
      final jumpTarget = await resolve(jump, settings);
      chain
        ..addAll(jumpTarget.jumpChain)
        ..add(_stripChain(jumpTarget));
    }
    return SshTarget(
      sftpProfileId: profile.id,
      label: profile.name,
      host: profile.host,
      port: profile.port,
      username: profile.username.isEmpty ? settings.defaultUsername : profile.username,
      authMethod: profile.authMethod,
      credentialId: profile.credentialId,
      keyId: profile.keyId,
      connectTimeout: Duration(seconds: profile.connectTimeoutSeconds),
      keepAlive: profile.keepAliveSeconds <= 0 ? null : Duration(seconds: profile.keepAliveSeconds),
      jumpChain: chain,
    );
  }

  Future<SshTarget> _resolve(ConnectionProfile profile, AppSettings settings, Set<String> visiting) async {
    if (!visiting.add(profile.id)) {
      throw AppException(FailureKind.validation, 'Jump host configuration loops back to "${profile.name}".');
    }
    if (visiting.length > _maxHops) {
      throw AppException(FailureKind.validation, 'Too many jump hosts (maximum $_maxHops).');
    }
    final chain = <SshTarget>[];
    if (profile.jumpHostId != null) {
      final jump = await _connections.getById(profile.jumpHostId!);
      if (jump == null) {
        throw AppException(FailureKind.notFound, 'The jump host for "${profile.name}" no longer exists.');
      }
      final jumpTarget = await _resolve(jump, settings, visiting);
      chain
        ..addAll(jumpTarget.jumpChain)
        ..add(_stripChain(jumpTarget));
    } else if (profile.proxyJump.trim().isNotEmpty) {
      final all = await _connections.getAll();
      final List<JumpHop> hops;
      try {
        hops = JumpHop.parseList(
          profile.proxyJump,
          isSavedName: (h) => all.any((c) => c.id != profile.id && c.name == h),
        );
      } on FormatException catch (e) {
        throw AppException(FailureKind.validation, '${e.message} in the ProxyJump of "${profile.name}".');
      }
      for (final hop in hops) {
        final saved = all.where(
          (c) =>
              c.id != profile.id &&
              (c.host.toLowerCase() == hop.host.toLowerCase() || c.name == hop.host) &&
              (hop.user == null || hop.user == c.username) &&
              (c.port == hop.port || hop.port == 22),
        );
        if (saved.isNotEmpty) {
          final t = await _resolve(saved.first, settings, {...visiting});
          // As in OpenSSH, the first hop is reached through its own jump hosts.
          if (chain.isEmpty) chain.addAll(t.jumpChain);
          chain.add(_stripChain(t));
        } else {
          chain.add(
            SshTarget(
              label: hop.host,
              host: hop.host,
              port: hop.port,
              username: hop.user ?? profile.username,
              connectTimeout: Duration(seconds: profile.connectTimeoutSeconds),
              keepAlive: Duration(seconds: profile.keepAliveSeconds),
              tryAgentAndPassword: true,
            ),
          );
        }
      }
    }
    visiting.remove(profile.id);
    return SshTarget(
      profileId: profile.id,
      label: profile.name,
      host: profile.host,
      port: profile.port,
      username: profile.username.isEmpty ? settings.defaultUsername : profile.username,
      authMethod: profile.authMethod,
      credentialId: profile.credentialId,
      keyId: profile.keyId,
      connectTimeout: Duration(seconds: profile.connectTimeoutSeconds),
      keepAlive: profile.keepAliveSeconds <= 0 ? null : Duration(seconds: profile.keepAliveSeconds),
      jumpChain: chain,
      startupCommand: profile.startupCommand,
      terminalProfileId: profile.terminalProfileId,
    );
  }

  static SshTarget _stripChain(SshTarget t) => SshTarget(
    profileId: t.profileId,
    label: t.label,
    host: t.host,
    port: t.port,
    username: t.username,
    authMethod: t.authMethod,
    credentialId: t.credentialId,
    keyId: t.keyId,
    connectTimeout: t.connectTimeout,
    keepAlive: t.keepAlive,
    tryAgentAndPassword: t.tryAgentAndPassword,
  );
}
