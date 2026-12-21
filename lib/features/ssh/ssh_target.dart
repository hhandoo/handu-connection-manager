import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;

import '../../core/errors/app_exception.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/connection_group.dart';
import '../../domain/entities/connection_profile.dart';
import '../../domain/entities/connection_settings.dart';
import '../../domain/entities/network_proxy.dart';
import '../../domain/entities/sftp_profile.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/services/connection_settings_resolver.dart';
import '../../domain/services/ssh_config_parser.dart';
import '../credentials/credential_vault.dart';

/// An environment variable to send when a terminal opens, with the
/// credential-store scope that holds its value when it is secret.
class SshEnvVar {
  const SshEnvVar(this.variable, this.scope);
  final ConnectionEnvVar variable;

  /// The connection's or the group's scope. Null for a plain variable of a
  /// record whose id cannot name secrets ([SecretScope.isUsableId]); such a
  /// record has no secret variables.
  final SecretScope? scope;

  String get name => variable.name;

  /// Names the value without carrying a secret one: the secret's store
  /// name stands in for it.
  String get identity =>
      '${variable.name}=${variable.secret ? 'secret:${scope?.envRef(variable.id) ?? variable.id}' : 'value:${variable.value}'}';
}

/// Fully resolved parameters for one SSH hop. Built from a saved profile,
/// a quick-connect form, or a ProxyJump hop.
///
/// [SshTargetResolver] is the only place that fills [proxy],
/// [agentForwarding], [envVars] and [agentKeyFingerprint] from saved
/// records.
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
    this.proxy,
    this.agentForwarding = AgentForwarding.off,
    this.envVars = const [],
    this.agentKeyFingerprint,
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

  /// The proxy this hop's TCP connection goes through. Set on the first
  /// network hop only (the outermost jump host, or the target when it has
  /// none); every other hop is reached through the hop before it. Holds no
  /// password: that is read from the credential store when connecting.
  final NetworkProxy? proxy;

  /// Whether the server may use this computer's agent keys. Set on the final
  /// target only: jump hosts never get the agent.
  final AgentForwarding agentForwarding;

  /// Variables sent when a terminal opens. Final target only.
  final List<SshEnvVar> envVars;

  /// With [AuthMethod.agent], or agent keys offered to a ProxyJump hop: offer
  /// only the agent key with this `SHA256:` fingerprint (and its
  /// certificates). Per hop.
  final String? agentKeyFingerprint;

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

  /// Whether a terminal on this target sets up more than a shell: agent
  /// forwarding or environment variables. Such a connection is never shared
  /// with SFTP, forwards or the app's own commands.
  bool get hasSessionOptions => agentForwarding != AgentForwarding.off || envVars.isNotEmpty;

  /// The proxy of the first network hop, if any: where the connection
  /// really leaves this computer.
  NetworkProxy? get firstHopProxy => jumpChain.isEmpty ? proxy : jumpChain.first.proxy;

  /// Everything that decides where a connection goes and what it lets the
  /// server do, hop by hop: address and account, proxy, agent forwarding,
  /// environment variables (secret values by name only) and the agent key.
  /// Two targets with the same fingerprint may share one connection; keys
  /// and passwords may differ, as they reach the same place.
  ///
  /// Kept in memory only: it names hosts and variables, so it is never
  /// logged.
  String get routeFingerprint => [
    for (final hop in [...jumpChain, this]) hop._hopFingerprint,
  ].join(' > ');

  String get _hopFingerprint {
    final p = proxy;
    final proxyPart = p == null ? '-' : '${p.id},${p.type.name},${p.host.toLowerCase()},${p.port},${p.remoteDns}';
    final env = envVars.isEmpty ? '-' : _digest(envVars.map((v) => v.identity).join('\n'));
    return '$username@${host.toLowerCase()}:$port'
        '|proxy=$proxyPart|forward=${agentForwarding.name}|env=$env|agentKey=${agentKeyFingerprint ?? '-'}';
  }

  /// Whether a session opened with this target would behave differently
  /// if opened with [saved] now: where it goes and how, the login, timeouts
  /// and what runs when the shell opens. The label does not count.
  bool differsForSession(SshTarget saved) =>
      routeFingerprint != saved.routeFingerprint ||
      _sessionPart != saved._sessionPart ||
      jumpChain.length != saved.jumpChain.length ||
      [for (var i = 0; i < jumpChain.length; i++) jumpChain[i]._sessionPart != saved.jumpChain[i]._sessionPart]
          .any((d) => d);

  String get _sessionPart => [
    authMethod.name,
    credentialId ?? '-',
    keyId ?? '-',
    connectTimeout.inMilliseconds,
    keepAlive?.inMilliseconds ?? '-',
    startupCommand,
    terminalProfileId ?? '-',
    tryAgentAndPassword,
  ].join('|');

  static String _digest(String s) => base64.encode(pc.SHA256Digest().process(Uint8List.fromList(utf8.encode(s))));

  SshTarget copyWith({
    String? Function()? profileId,
    String? Function()? sftpProfileId,
    String? label,
    List<SshTarget>? jumpChain,
    NetworkProxy? Function()? proxy,
    AgentForwarding? agentForwarding,
    List<SshEnvVar>? envVars,
    String? Function()? agentKeyFingerprint,
    String? startupCommand,
    String? Function()? terminalProfileId,
  }) => SshTarget(
    profileId: profileId != null ? profileId() : this.profileId,
    sftpProfileId: sftpProfileId != null ? sftpProfileId() : this.sftpProfileId,
    label: label ?? this.label,
    host: host,
    port: port,
    username: username,
    authMethod: authMethod,
    credentialId: credentialId,
    keyId: keyId,
    connectTimeout: connectTimeout,
    keepAlive: keepAlive,
    jumpChain: jumpChain ?? this.jumpChain,
    startupCommand: startupCommand ?? this.startupCommand,
    terminalProfileId: terminalProfileId != null ? terminalProfileId() : this.terminalProfileId,
    tryAgentAndPassword: tryAgentAndPassword,
    proxy: proxy != null ? proxy() : this.proxy,
    agentForwarding: agentForwarding ?? this.agentForwarding,
    envVars: envVars ?? this.envVars,
    agentKeyFingerprint: agentKeyFingerprint != null ? agentKeyFingerprint() : this.agentKeyFingerprint,
  );

  /// The same target detached from any saved profile (quick connect).
  SshTarget withoutProfile() => copyWith(profileId: () => null, sftpProfileId: () => null);

  /// The same route without agent forwarding or environment variables: what
  /// SFTP, port forwards and the app's own commands connect with.
  SshTarget withoutSessionOptions() =>
      hasSessionOptions ? copyWith(agentForwarding: AgentForwarding.off, envVars: const []) : this;
}

/// Converts saved profiles into [SshTarget]s, resolving group settings,
/// jump hosts and proxies. The only place that turns saved records into
/// targets.
class SshTargetResolver {
  SshTargetResolver(
    this._connections, {
    this._groups,
    this._groupSettings,
    this._proxies,
    this._settings = const ConnectionSettingsResolver(),
  });

  final ConnectionRepository _connections;
  final GroupRepository? _groups;
  final GroupSettingsRepository? _groupSettings;
  final NetworkProxyRepository? _proxies;
  final ConnectionSettingsResolver _settings;
  static const _maxHops = 8;

  Future<SshTarget> resolve(ConnectionProfile profile, AppSettings settings) async => _placeProxy(
    await _resolve(profile, settings, <String>{}, await _ResolveContext.load(_groups, _groupSettings, _proxies)),
  );

  /// The connection as it is used: its group settings applied. Loads the
  /// group tree; callers resolving many connections should load it once and
  /// use [ConnectionSettingsResolver] directly.
  Future<ConnectionProfile> effectiveProfile(ConnectionProfile profile, AppSettings settings) async {
    final ctx = await _ResolveContext.load(_groups, _groupSettings, null);
    return _settings.resolve(profile, groups: ctx.groups, defaults: ctx.defaults, appDefaults: settings);
  }

  /// [effectiveProfile] for each of [profiles] (as stored), loading the
  /// group tree once. Resolving is idempotent, so [resolve] gives the same
  /// target for one of these as for the stored profile: a variable taken
  /// from a group keeps the group's scope (it is known by its id).
  Future<List<ConnectionProfile>> effectiveProfiles(List<ConnectionProfile> profiles, AppSettings settings) async {
    if (profiles.isEmpty) return const [];
    final ctx = await _ResolveContext.load(_groups, _groupSettings, null);
    return [
      for (final p in profiles) _settings.resolve(p, groups: ctx.groups, defaults: ctx.defaults, appDefaults: settings),
    ];
  }

  /// A saved SFTP server. Its jump host, if any, is an SSH connection whose
  /// own jump hosts come first. SFTP records take no group settings.
  Future<SshTarget> resolveSftp(SftpProfile profile, AppSettings settings) async {
    final ctx = await _ResolveContext.load(_groups, _groupSettings, _proxies);
    final chain = <SshTarget>[];
    if (profile.jumpHostId != null) {
      final jump = await _connections.getById(profile.jumpHostId!);
      if (jump == null) {
        throw AppException(FailureKind.notFound, 'The jump host for "${profile.name}" no longer exists.');
      }
      final jumpTarget = await _resolve(jump, settings, <String>{}, ctx);
      chain
        ..addAll(jumpTarget.jumpChain)
        ..add(_stripChain(jumpTarget));
    }
    return _placeProxy(
      SshTarget(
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
        agentKeyFingerprint: _blankToNull(profile.agentKeyFingerprint),
        proxy: _proxy(profile.proxyId, profile.name, ctx),
      ),
    );
  }

  /// The target with every hop's [SshTarget.proxy] set to that hop's own
  /// proxy; [_placeProxy] then keeps the one that applies.
  Future<SshTarget> _resolve(
    ConnectionProfile stored,
    AppSettings settings,
    Set<String> visiting,
    _ResolveContext ctx,
  ) async {
    if (!visiting.add(stored.id)) {
      throw AppException(FailureKind.validation, 'Jump host configuration loops back to "${stored.name}".');
    }
    if (visiting.length > _maxHops) {
      throw AppException(FailureKind.validation, 'Too many jump hosts (maximum $_maxHops).');
    }
    final resolved = _settings.resolveDetailed(
      stored,
      groups: ctx.groups,
      defaults: ctx.defaults,
      appDefaults: settings,
    );
    final profile = resolved.profile;
    final chain = <SshTarget>[];
    if (profile.jumpHostId != null) {
      final jump = await _connections.getById(profile.jumpHostId!);
      if (jump == null) {
        throw AppException(FailureKind.notFound, 'The jump host for "${profile.name}" no longer exists.');
      }
      final jumpTarget = await _resolve(jump, settings, visiting, ctx);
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
          final t = await _resolve(saved.first, settings, {...visiting}, ctx);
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
    visiting.remove(stored.id);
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
      agentForwarding: profile.agentForwarding,
      envVars: [for (final v in profile.envVars) _envVar(v, resolved.envVarGroups[v.id], profile)],
      agentKeyFingerprint: _blankToNull(profile.agentKeyFingerprint),
      proxy: _proxy(profile.proxyId, profile.name, ctx),
    );
  }

  /// [v] with the scope of the record it came from: the group [groupId], or
  /// the connection itself. Records imported with ids that cannot name
  /// secrets (`web.prod`) keep their plain variables; a secret one there is
  /// refused rather than read from a store name it cannot have.
  static SshEnvVar _envVar(ConnectionEnvVar v, String? groupId, ConnectionProfile profile) {
    final owner = groupId ?? profile.id;
    if (SecretScope.isUsableId(owner)) {
      return SshEnvVar(v, groupId != null ? SecretScope.group(groupId) : SecretScope.connection(profile.id));
    }
    if (!v.secret) return SshEnvVar(v, null);
    throw AppException(
      FailureKind.validation,
      'The secret environment variable ${v.name} of "${profile.name}" cannot be used: '
      'its ${groupId != null ? 'group' : 'connection'} id "$owner" cannot hold secrets.',
      hint: 'Remove the variable, or save the connection again as a new one.',
    );
  }

  /// Keeps a proxy on the first network hop only, where the connection
  /// leaves this computer; every later hop is reached through the one
  /// before it.
  ///
  /// The first hop uses its own proxy (a saved jump host's). One without
  /// takes the target's, so a proxy chosen for a server is never skipped
  /// because the route starts at a jump host. The proxies of hops in
  /// between do not apply.
  static SshTarget _placeProxy(SshTarget target) {
    if (target.jumpChain.isEmpty) return target;
    final first = target.jumpChain.first;
    return target.copyWith(
      proxy: () => null,
      jumpChain: [
        first.copyWith(proxy: () => first.proxy ?? target.proxy),
        for (final hop in target.jumpChain.skip(1)) hop.copyWith(proxy: () => null),
      ],
    );
  }

  /// The saved proxy [id], or null for none. A proxy that is named but gone
  /// stops the connection rather than going direct.
  static NetworkProxy? _proxy(String? id, String owner, _ResolveContext ctx) {
    if (id == null) return null;
    final proxy = ctx.proxies[id];
    if (proxy == null) {
      throw AppException(
        FailureKind.notFound,
        'The proxy for "$owner" no longer exists.',
        hint: 'Edit the connection and choose another proxy, or none to connect directly.',
      );
    }
    return proxy;
  }

  static String? _blankToNull(String? v) => v == null || v.trim().isEmpty ? null : v.trim();

  /// A hop inside a chain: no chain of its own, and no agent forwarding or
  /// environment variables, which belong to the final target only.
  static SshTarget _stripChain(SshTarget t) => t.copyWith(
    jumpChain: const [],
    agentForwarding: AgentForwarding.off,
    envVars: const [],
    startupCommand: '',
    terminalProfileId: () => null,
  );
}

/// Group tree, group settings and proxies, loaded once per resolve.
class _ResolveContext {
  const _ResolveContext(this.groups, this.defaults, this.proxies);

  final Map<String, ConnectionGroup> groups;
  final Map<String, GroupDefaults> defaults;
  final Map<String, NetworkProxy> proxies;

  static Future<_ResolveContext> load(
    GroupRepository? groups,
    GroupSettingsRepository? settings,
    NetworkProxyRepository? proxies,
  ) async {
    final g = groups == null ? const <ConnectionGroup>[] : await groups.getAll();
    final d = settings == null ? const <GroupDefaults>[] : await settings.getAll();
    final p = proxies == null ? const <NetworkProxy>[] : await proxies.getAll();
    return _ResolveContext({for (final x in g) x.id: x}, {for (final x in d) x.groupId: x}, {
      for (final x in p) x.id: x,
    });
  }
}
