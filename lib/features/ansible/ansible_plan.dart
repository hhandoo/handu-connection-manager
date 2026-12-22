import 'dart:convert';

import '../../core/security/validators.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../domain/services/known_hosts.dart';
import '../ssh/ssh_target.dart';

/// What the user chose for one run.
class AnsibleOptions {
  const AnsibleOptions({
    required this.playbook,
    this.checkMode = true,
    this.diff = false,
    this.tags = '',
    this.skipTags = '',
    this.limit = '',
    this.forks = 5,
    this.become = false,
  });

  /// The playbook's full path.
  final String playbook;

  /// `--check`: report what would change, change nothing. On by default.
  final bool checkMode;
  final bool diff;
  final String tags;
  final String skipTags;
  final String limit;
  final int forks;

  /// `--become`, without a password prompt: works with password-less sudo
  /// only, as the run cannot ask for one.
  final bool become;

  AnsibleOptions copyWith({
    String? playbook,
    bool? checkMode,
    bool? diff,
    String? tags,
    String? skipTags,
    String? limit,
    int? forks,
    bool? become,
  }) => AnsibleOptions(
    playbook: playbook ?? this.playbook,
    checkMode: checkMode ?? this.checkMode,
    diff: diff ?? this.diff,
    tags: tags ?? this.tags,
    skipTags: skipTags ?? this.skipTags,
    limit: limit ?? this.limit,
    forks: forks ?? this.forks,
    become: become ?? this.become,
  );

  /// What is wrong with the options, or null.
  String? validate() {
    if (playbook.trim().isEmpty) return 'Choose a playbook.';
    if (playbook.contains('\n') || playbook.contains('\x00')) return 'The playbook path cannot contain line breaks.';
    if (!playbook.endsWith('.yml') && !playbook.endsWith('.yaml')) return 'A playbook is a .yml or .yaml file.';
    if (Validators.ansibleTags(tags) case final p?) return 'Tags: $p';
    if (Validators.ansibleTags(skipTags) case final p?) return 'Skip tags: $p';
    if (Validators.ansibleLimit(limit) case final p?) return p;
    if (forks < 1 || forks > 50) return 'Forks range from 1 to 50.';
    return null;
  }
}

/// How one hop signs in during a run.
sealed class HopLogin {
  const HopLogin();
}

/// A key from the credential store, served by the run's agent.
class VaultKeyLogin extends HopLogin {
  const VaultKeyLogin(this.keyId);
  final String keyId;
}

/// The user's own ssh-agent, passed through the run's agent; [fingerprint]
/// limits it to one key.
class AgentLogin extends HopLogin {
  const AgentLogin([this.fingerprint]);
  final String? fingerprint;
}

/// One hop as OpenSSH will reach it.
class AnsibleHop {
  const AnsibleHop({required this.alias, required this.target, required this.login});
  final String alias;
  final SshTarget target;
  final HopLogin login;
}

/// A selected connection that takes part in the run.
class AnsibleHost {
  const AnsibleHost({required this.profile, required this.alias, required this.hop, required this.jumps});
  final ConnectionProfile profile;

  /// The inventory name: the connection's name made safe for Ansible and
  /// OpenSSH.
  final String alias;
  final AnsibleHop hop;
  final List<AnsibleHop> jumps;

  List<AnsibleHop> get hops => [...jumps, hop];
}

/// A selected connection left out, and why.
class AnsibleExclusion {
  const AnsibleExclusion(this.profile, this.reason);
  final ConnectionProfile profile;
  final String reason;
}

/// A connection as resolved for the run: its target, or why it has none.
/// [profile] is the connection as it is used, its group settings applied
/// (see `AnsibleRunner.plan`): its execution policy and environment tag
/// are the effective ones.
class AnsibleCandidate {
  const AnsibleCandidate(this.profile, {this.target, this.error});
  final ConnectionProfile profile;
  final SshTarget? target;
  final String? error;
}

/// The hosts of a run and what the run needs.
class AnsiblePlan {
  const AnsiblePlan({required this.hosts, required this.excluded});
  final List<AnsibleHost> hosts;
  final List<AnsibleExclusion> excluded;

  /// Credential-store keys the run's agent serves.
  Set<String> get keyIds => {
    for (final h in hosts)
      for (final hop in h.hops)
        if (hop.login case VaultKeyLogin(:final keyId)) keyId,
  };

  /// Whether a hop signs in with the user's own agent.
  bool get usesAgent => hosts.any((h) => h.hops.any((hop) => hop.login is AgentLogin));

  /// Agent keys allowed through, by fingerprint; empty when a hop may use
  /// any of them.
  Set<String> get agentFingerprints {
    final out = <String>{};
    for (final h in hosts) {
      for (final hop in h.hops) {
        if (hop.login case AgentLogin(:final fingerprint)) {
          if (fingerprint == null) return const {};
          out.add(fingerprint);
        }
      }
    }
    return out;
  }

  List<ConnectionProfile> get production => [
    for (final h in hosts)
      if (h.profile.environment == EnvironmentTag.production) h.profile,
  ];
}

/// Decides which selected connections an Ansible run can reach, and writes
/// the files it reads: the inventory, the OpenSSH configuration and the
/// list of trusted host keys.
///
/// Left out, with the reason shown:
/// - connections reached through a proxy (OpenSSH could only use one by
///   running a ProxyCommand, which the app never writes);
/// - any hop that signs in with a password or keyboard-interactive login
///   (the run has no terminal to ask in; BatchMode);
/// - a key login without a saved key;
/// - servers whose execution policy is Off, and read-only ones outside
///   check mode;
/// - host or user names OpenSSH's configuration could misread.
///
/// Nothing secret is written: the inventory and configuration hold names,
/// addresses, ports, users and public-key paths only.
abstract final class AnsiblePlanner {
  static final _safeHost = RegExp(r'^[A-Za-z0-9._:-]{1,253}$');
  static final _safeUser = RegExp(r'^[A-Za-z0-9._][A-Za-z0-9._@-]{0,63}$');

  static AnsiblePlan plan(
    List<AnsibleCandidate> candidates, {
    required bool checkMode,
    required Map<String, SshKeyMetadata> keys,
  }) {
    final hosts = <AnsibleHost>[];
    final excluded = <AnsibleExclusion>[];
    final used = <String>{};
    for (final c in candidates) {
      final p = c.profile;
      final t = c.target;
      if (t == null) {
        excluded.add(AnsibleExclusion(p, c.error ?? 'Could not be resolved.'));
        continue;
      }
      if (t.firstHopProxy != null) {
        excluded.add(AnsibleExclusion(p, 'Reaches the server through a proxy; not supported for Ansible.'));
        continue;
      }
      if (p.executionPolicy == ExecutionPolicy.off) {
        excluded.add(AnsibleExclusion(p, 'Its execution policy is Off: the app runs no commands there.'));
        continue;
      }
      if (p.executionPolicy == ExecutionPolicy.readOnly && !checkMode) {
        excluded.add(AnsibleExclusion(p, 'Its execution policy is Read-only: check mode only.'));
        continue;
      }
      final alias = _alias(p.name, used);
      final hopTargets = [...t.jumpChain, t];
      String? problem;
      final hops = <AnsibleHop>[];
      for (final (i, hop) in hopTargets.indexed) {
        final isFinal = i == hopTargets.length - 1;
        final who = isFinal ? 'It' : 'Its jump host ${hop.label}';
        if (!_safeHost.hasMatch(hop.host) || hop.host.startsWith('-')) {
          problem = '$who has an address OpenSSH\'s configuration cannot hold safely.';
          break;
        }
        if (!_safeUser.hasMatch(hop.username)) {
          problem = '$who has a user name OpenSSH\'s configuration cannot hold safely.';
          break;
        }
        final (login, why) = _login(hop, keys);
        if (login == null) {
          problem = '$who $why';
          break;
        }
        hops.add(AnsibleHop(alias: isFinal ? alias : '$alias--jump$i', target: hop, login: login));
      }
      if (problem != null) {
        used.remove(alias);
        excluded.add(AnsibleExclusion(p, problem));
        continue;
      }
      hosts.add(AnsibleHost(profile: p, alias: alias, hop: hops.last, jumps: hops.sublist(0, hops.length - 1)));
    }
    return AnsiblePlan(hosts: hosts, excluded: excluded);
  }

  static (HopLogin?, String) _login(SshTarget hop, Map<String, SshKeyMetadata> keys) {
    if (hop.tryAgentAndPassword) return (AgentLogin(hop.agentKeyFingerprint), '');
    return switch (hop.authMethod) {
      AuthMethod.password || AuthMethod.keyboardInteractive => (
        null,
        'signs in with a password; Ansible runs here with keys or the agent only.',
      ),
      AuthMethod.publicKey =>
        hop.keyId != null && keys.containsKey(hop.keyId)
            ? (VaultKeyLogin(hop.keyId!), '')
            : (null, 'has no saved SSH key chosen.'),
      AuthMethod.agent => (AgentLogin(hop.agentKeyFingerprint), ''),
    };
  }

  static String _alias(String name, Set<String> used) {
    var base = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]+'), '-').replaceAll(RegExp(r'-+'), '-');
    base = base.replaceAll(RegExp(r'^[-_]+|[-_]+$'), '');
    if (base.length > 40) base = base.substring(0, 40);
    if (base.isEmpty || RegExp(r'^[0-9]').hasMatch(base)) base = 'host-$base'.replaceAll(RegExp(r'-$'), '');
    var alias = base;
    for (var n = 2; used.contains(alias); n++) {
      alias = '$base-$n';
    }
    used.add(alias);
    return alias;
  }

  /// The inventory, as JSON (which Ansible's YAML inventory reads): every
  /// host under `all`, named by its alias, with only its address, port and
  /// user. OpenSSH's configuration supplies the rest.
  static String inventory(AnsiblePlan plan) => const JsonEncoder.withIndent('  ').convert({
    'all': {
      'hosts': {
        for (final h in plan.hosts)
          h.alias: {'ansible_host': h.alias, 'ansible_port': h.hop.target.port, 'ansible_user': h.hop.target.username},
      },
    },
  });

  static String _quote(String path) {
    if (path.contains('"') || path.contains('\n') || path.contains('%')) {
      throw ArgumentError('Unsafe path for ssh_config');
    }
    return '"$path"';
  }

  /// OpenSSH's configuration for the run, read with `-F` by every ssh
  /// Ansible starts (jump hosts included):
  /// - one `Host` block per hop, with its address, port, user, jump hosts
  ///   and the public half of its key ([publicKeyPath]);
  /// - BatchMode, no passwords, no forwarding, no connection sharing;
  /// - host keys checked strictly against the app's trusted keys only,
  ///   through [knownHostsCommand]; the user's own known_hosts files and
  ///   ~/.ssh/config are not read.
  static String sshConfig(
    AnsiblePlan plan, {
    required String agentSocket,
    required String knownHostsCommand,
    required String noKeyFile,
    required String Function(String keyId) publicKeyPath,
  }) {
    final b = StringBuffer('# Written by handuLINK for one Ansible run; removed when the run ends.\n');
    void hop(AnsibleHop h, List<AnsibleHop> before) {
      final t = h.target;
      b
        ..writeln('Host ${h.alias}')
        ..writeln('  HostName ${t.host}')
        ..writeln('  Port ${t.port}')
        ..writeln('  User ${t.username}');
      if (before.isNotEmpty) b.writeln('  ProxyJump ${before.map((j) => j.alias).join(',')}');
      switch (h.login) {
        case VaultKeyLogin(:final keyId):
          b
            ..writeln('  IdentitiesOnly yes')
            ..writeln('  IdentityFile ${_quote(publicKeyPath(keyId))}');
        case AgentLogin():
          break;
      }
    }

    for (final h in plan.hosts) {
      for (final (i, j) in h.jumps.indexed) {
        hop(j, h.jumps.sublist(0, i));
      }
      hop(h.hop, h.jumps);
    }
    b
      ..writeln('Host *')
      ..writeln('  IdentityAgent ${_quote(agentSocket)}')
      // A file that does not exist: keeps OpenSSH from trying ~/.ssh/id_*.
      ..writeln('  IdentityFile ${_quote(noKeyFile)}')
      ..writeln('  BatchMode yes')
      ..writeln('  PasswordAuthentication no')
      ..writeln('  KbdInteractiveAuthentication no')
      ..writeln('  PubkeyAuthentication yes')
      ..writeln('  StrictHostKeyChecking yes')
      ..writeln('  UserKnownHostsFile /dev/null')
      ..writeln('  GlobalKnownHostsFile /dev/null')
      ..writeln('  KnownHostsCommand ${_quote(knownHostsCommand)} %H %t %K')
      ..writeln('  UpdateHostKeys no')
      ..writeln('  CheckHostIP no')
      ..writeln('  ForwardAgent no')
      ..writeln('  ForwardX11 no')
      ..writeln('  ClearAllForwardings yes')
      ..writeln('  ControlMaster no')
      ..writeln('  ControlPath none')
      ..writeln('  ConnectTimeout 20');
    return b.toString();
  }

  /// The trusted host keys of every hop: `name key-type fingerprint` per
  /// line, `name` as OpenSSH looks it up (`host` or `[host]:port`, lower
  /// case). Revoked keys are never listed. A hop without a trusted key gets
  /// no line, so OpenSSH refuses it (StrictHostKeyChecking).
  static String trustedKeys(AnsiblePlan plan, List<KnownHost> store) {
    final revoked = {
      for (final e in store)
        if (e.revoked) e.fingerprint,
    };
    final lines = <String>{};
    for (final h in plan.hosts) {
      for (final hop in h.hops) {
        final t = hop.target;
        final name = KnownHostsMatcher.canonicalName(t.host, t.port);
        for (final e in store) {
          if (e.revoked || revoked.contains(e.fingerprint)) continue;
          if (!KnownHostsMatcher.matches(e.hostPattern, t.host, t.port)) continue;
          if (!RegExp(r'^[A-Za-z0-9@._-]+$').hasMatch(e.keyType)) continue;
          if (!RegExp(r'^SHA256:[A-Za-z0-9+/=]+$').hasMatch(e.fingerprint)) continue;
          lines.add('$name ${e.keyType} ${e.fingerprint}');
        }
      }
    }
    return lines.isEmpty ? '' : '${lines.join('\n')}\n';
  }

  /// The program OpenSSH runs to look up a host key (KnownHostsCommand). It
  /// prints a known_hosts line for the key the server offered only when
  /// that key's SHA-256 fingerprint is one the app trusts for that host and
  /// type. Its arguments are passed by OpenSSH, never through a shell.
  static String knownHostsScript({required String sshKeygen, required String trustedFile}) {
    for (final v in [sshKeygen, trustedFile]) {
      if (v.contains("'") || v.contains('\n')) throw ArgumentError('Unsafe path for the host key script');
    }
    return '''#!/bin/sh
# Written by handuLINK for one Ansible run; removed when the run ends.
# Arguments from OpenSSH: host name (%H), key type (%t), key (%K).
[ \$# -eq 3 ] || exit 0
name=\$(printf '%s' "\$1" | tr 'A-Z' 'a-z')
fp=\$(printf '%s %s\\n' "\$2" "\$3" | '$sshKeygen' -l -E sha256 -f - 2>/dev/null | awk '{print \$2}')
[ -n "\$fp" ] || exit 0
while read -r host type want; do
  if [ "\$host" = "\$name" ] && [ "\$type" = "\$2" ] && [ "\$want" = "\$fp" ]; then
    printf '%s %s %s\\n' "\$1" "\$2" "\$3"
    exit 0
  fi
done < '$trustedFile'
exit 0
''';
  }

  /// The `ansible-playbook` arguments. Every value is checked by
  /// [AnsibleOptions.validate] first; none goes through a shell.
  static List<String> arguments(AnsibleOptions o, {required String inventoryPath}) => [
    '-i',
    inventoryPath,
    if (o.checkMode) '--check',
    if (o.diff) '--diff',
    if (o.tags.trim().isNotEmpty) ...['--tags', o.tags.trim()],
    if (o.skipTags.trim().isNotEmpty) ...['--skip-tags', o.skipTags.trim()],
    if (o.limit.trim().isNotEmpty) ...['--limit', o.limit.trim()],
    '--forks',
    '${o.forks}',
    if (o.become) '--become',
    '--',
    o.playbook,
  ];
}

/// One host's line of the PLAY RECAP.
class AnsibleRecapHost {
  const AnsibleRecapHost(this.host, this.counts);
  final String host;
  final Map<String, int> counts;

  int count(String key) => counts[key] ?? 0;
  bool get failed => count('failed') > 0 || count('unreachable') > 0;
}

/// Reads the PLAY RECAP at the end of a run.
abstract final class AnsibleRecap {
  static final _line = RegExp(r'^([A-Za-z0-9_.:-]+)\s+:\s+((?:[a-z]+=\d+\s*)+)$');

  static List<AnsibleRecapHost> parse(Iterable<String> lines) {
    final out = <AnsibleRecapHost>[];
    var inRecap = false;
    for (final raw in lines) {
      final line = raw.trimRight();
      if (line.startsWith('PLAY RECAP')) {
        inRecap = true;
        out.clear();
        continue;
      }
      if (!inRecap) continue;
      final m = _line.firstMatch(line.trim());
      if (m == null) continue;
      final counts = <String, int>{};
      for (final pair in m.group(2)!.trim().split(RegExp(r'\s+'))) {
        final [k, v] = pair.split('=');
        counts[k] = int.parse(v);
      }
      out.add(AnsibleRecapHost(m.group(1)!, counts));
    }
    return out;
  }

  /// "3 ok, 1 changed, 1 failed" over every host.
  static String summary(List<AnsibleRecapHost> hosts) {
    if (hosts.isEmpty) return 'no recap';
    int sum(String k) => hosts.fold(0, (s, h) => s + h.count(k));
    final failed = hosts.where((h) => h.failed).length;
    return [
      plural(hosts.length, 'host'),
      if (sum('changed') > 0) '${sum('changed')} changed',
      if (failed > 0) '$failed failed' else 'none failed',
    ].join(', ');
  }
}
