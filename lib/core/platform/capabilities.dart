import 'dart:io';

import 'external_tool.dart';
import 'platform_info.dart';

/// The operating systems the app is built for.
enum HostOs {
  linux('Linux'),
  macos('macOS'),
  windows('Windows'),
  android('Android');

  const HostOs(this.label);
  final String label;

  static HostOs get current {
    if (PlatformInfo.isAndroid) return android;
    if (PlatformInfo.isMacOS) return macos;
    if (PlatformInfo.isWindows) return windows;
    return linux;
  }
}

/// Features whose availability depends on the operating system or on
/// programs installed on this computer.
enum Capability {
  sshAgent('SSH agent', 'Sign in with keys held by ssh-agent or the Windows OpenSSH agent'),
  agentForwarding('Agent forwarding', 'Let a server use the keys in this computer\'s SSH agent, per connection'),
  securityKeys('FIDO2 security keys', 'Sign in with sk-ed25519 and sk-ecdsa keys held by the SSH agent'),
  sshCertificates('SSH certificates', 'Sign in with OpenSSH user certificates'),
  proxies('SOCKS5 and HTTP proxies', 'Reach servers through a saved SOCKS5 or HTTP CONNECT proxy'),
  groupSettings('Group settings', 'Groups give their connections default settings'),
  commandHistory('Command history', 'Remember typed commands per server, encrypted, when turned on'),
  biometricUnlock('Biometric unlock', 'Unlock the app lock with a fingerprint, face or Windows Hello'),
  telnet('Telnet', 'Unencrypted Telnet sessions to old devices'),
  backgroundSessions('Background sessions', 'Keep connections open while the app is in the background'),
  fileDragAndDrop('Drag and drop', 'Drop files from the system file manager onto a folder'),
  localFiles('Local files', 'Browse and transfer files anywhere on this computer'),
  serialPorts('Serial ports', 'Connect to devices on a serial line'),
  remoteDesktop('Remote desktop (RDP)', 'Open RDP sessions in the system client'),
  mosh('Mosh', 'Mobile shell sessions that survive roaming'),
  localTerminal('Local terminal', 'Shells on this computer'),
  localNetworkTools('Ping and traceroute', 'Run network checks from this computer'),
  ansible('Ansible', 'Run playbooks with the installed Ansible'),
  cloudImport('Cloud import', 'List servers through the signed-in aws, doctl or az command-line tool'),
  launchLinks('Launch links', 'Open a saved connection from the command line or a handulink:// link'),
  git('Git', 'Inspect and work with Git repositories on this computer'),
  rsync('rsync', 'Synchronise folders with rsync'),
  mcpBridge('MCP bridge', 'Let AI tools on this computer use approved actions through MCP');

  const Capability(this.label, this.description);
  final String label;
  final String description;
}

enum SupportLevel {
  /// Works on this computer.
  available,

  /// Works with limits explained in the detail.
  limited,

  /// Needs a program that was not found.
  needsTool,

  /// Cannot work on this operating system.
  unsupported,

  /// Possible here, but not built yet.
  planned,
}

/// Whether a [Capability] works here, and why not when it does not.
class CapabilityStatus {
  const CapabilityStatus(this.capability, this.level, this.detail, {this.tools = const []});

  final Capability capability;
  final SupportLevel level;

  /// One sentence for the user.
  final String detail;

  /// Programs looked for (any one is enough).
  final List<String> tools;

  bool get usable => level == SupportLevel.available || level == SupportLevel.limited;
}

/// Answers "does this work here?" for every [Capability].
///
/// Static facts about each operating system are combined with a search of
/// `PATH` for the programs a feature needs. The search only looks at file
/// names; it starts no process and touches no network.
class CapabilityRegistry {
  CapabilityRegistry({
    HostOs? os,
    Map<String, String>? environment,
    bool Function(String path)? fileExists,
    Map<String, String> toolPaths = const {},
  }) : os = os ?? HostOs.current,
       _env = environment ?? Platform.environment,
       _tools = ExternalToolLocator(
         os: os ?? HostOs.current,
         environment: environment ?? Platform.environment,
         fileExists: fileExists,
         overrides: toolPaths,
       );

  final HostOs os;
  final Map<String, String> _env;
  final ExternalToolLocator _tools;

  /// The full path of [program] on `PATH` (or in the usual install
  /// directories on macOS and Linux), or null. Results are cached.
  String? findExecutable(String program) {
    final tool = ExternalTool.byProgram(program);
    return tool == null ? _tools.findExecutable(program) : _tools.locate(tool).path;
  }

  /// The first of [programs] found, or null.
  String? findAny(List<String> programs) {
    for (final program in programs) {
      final found = findExecutable(program);
      if (found != null) return found;
    }
    return null;
  }

  bool get _agentRunning => (_env['SSH_AUTH_SOCK'] ?? '').isNotEmpty;

  List<CapabilityStatus> all() => [for (final c in Capability.values) status(c)];

  CapabilityStatus status(Capability c) {
    CapabilityStatus no(String why) => CapabilityStatus(c, SupportLevel.unsupported, why);
    // Not built yet. The programs it would use are still looked for, so the
    // page can say what is installed, but a program alone is no feature.
    CapabilityStatus planned(List<String> programs, String uses) {
      final hit = findAny(programs);
      return CapabilityStatus(
        c,
        SupportLevel.planned,
        hit == null ? 'Not available yet; it would use $uses.' : 'Not available yet; it would use $uses ($hit).',
        tools: programs,
      );
    }

    // Built, and needs an installed program.
    CapabilityStatus tool(
      List<String> programs, {
      required String Function(String path) found,
      required String missing,
    }) {
      final hit = findAny(programs);
      return hit == null
          ? CapabilityStatus(c, SupportLevel.needsTool, missing, tools: programs)
          : CapabilityStatus(c, SupportLevel.available, found(hit), tools: programs);
    }

    final android = os == HostOs.android;
    switch (c) {
      case Capability.sshAgent:
        if (android) return no('Android apps cannot reach an SSH agent.');
        if (os == HostOs.windows) {
          return CapabilityStatus(
            c,
            SupportLevel.limited,
            'Uses the Windows OpenSSH agent service. PuTTY\'s Pageant is not supported.',
          );
        }
        return !_agentRunning
            ? CapabilityStatus(
                c,
                SupportLevel.limited,
                'No agent is running in this session (SSH_AUTH_SOCK is not set).',
              )
            : CapabilityStatus(c, SupportLevel.available, 'Agent socket found.');
      case Capability.agentForwarding:
        if (android) return no('Android apps cannot reach an SSH agent.');
        if (os == HostOs.windows) {
          return CapabilityStatus(c, SupportLevel.limited, 'Uses the Windows OpenSSH agent service.');
        }
        return _agentRunning
            ? CapabilityStatus(c, SupportLevel.available, 'Agent socket found.')
            : CapabilityStatus(
                c,
                SupportLevel.limited,
                'No agent is running in this session (SSH_AUTH_SOCK is not set).',
              );
      case Capability.securityKeys:
        return switch (os) {
          HostOs.android => no('Android apps cannot reach an SSH agent, which holds security keys.'),
          HostOs.windows => CapabilityStatus(
            c,
            SupportLevel.limited,
            'Through the Windows OpenSSH agent, version 8.9 or later.',
          ),
          HostOs.macos => CapabilityStatus(
            c,
            SupportLevel.limited,
            'Through an OpenSSH agent with FIDO support (the agent that comes with macOS has none).',
          ),
          HostOs.linux =>
            _agentRunning
                ? CapabilityStatus(c, SupportLevel.available, 'Through ssh-agent, OpenSSH 8.2 or later.')
                : CapabilityStatus(
                    c,
                    SupportLevel.limited,
                    'Needs ssh-agent: no agent is running in this session (SSH_AUTH_SOCK is not set).',
                  ),
        };
      case Capability.sshCertificates:
        return android
            ? CapabilityStatus(c, SupportLevel.limited, 'Certificates saved with a key; Android has no SSH agent.')
            : CapabilityStatus(c, SupportLevel.available, 'Saved with a key, read from a file or held by the agent.');
      case Capability.proxies:
        return CapabilityStatus(
          c,
          SupportLevel.available,
          android ? 'Including Orbot, the Tor app.' : 'For SSH and SFTP connections and their first jump host.',
        );
      case Capability.groupSettings:
        return CapabilityStatus(c, SupportLevel.available, 'Supported.');
      case Capability.commandHistory:
        return CapabilityStatus(
          c,
          SupportLevel.available,
          os == HostOs.linux
              ? 'Off by default. Needs the system keyring (Secret Service), which holds the encryption key.'
              : 'Off by default. The encryption key is kept in ${PlatformInfo.credentialStoreName}.',
        );
      case Capability.biometricUnlock:
        return switch (os) {
          HostOs.linux => no('Linux has no standard fingerprint prompt for apps.'),
          HostOs.windows => CapabilityStatus(
            c,
            SupportLevel.limited,
            'Windows Hello (PIN also accepted). The passphrase is still needed once after every start.',
          ),
          HostOs.macos => CapabilityStatus(
            c,
            SupportLevel.limited,
            'Touch ID, on Macs that have it. The passphrase is still needed once after every start.',
          ),
          HostOs.android => CapabilityStatus(
            c,
            SupportLevel.available,
            'Fingerprint or face. The passphrase is still needed once after every start.',
          ),
        };
      case Capability.telnet:
        return CapabilityStatus(c, SupportLevel.available, 'Telnet is unencrypted; use it only on trusted networks.');
      case Capability.backgroundSessions:
        return android
            ? CapabilityStatus(
                c,
                SupportLevel.limited,
                'A notification keeps sessions alive; battery savers can still stop them.',
              )
            : CapabilityStatus(c, SupportLevel.available, 'Sessions stay open while the app runs.');
      case Capability.fileDragAndDrop:
        return android
            ? no('Android has no system file manager to drag from.')
            : CapabilityStatus(c, SupportLevel.available, 'Supported.');
      case Capability.localFiles:
        return android
            ? CapabilityStatus(
                c,
                SupportLevel.limited,
                'The app\'s own folder, plus files chosen in the system picker.',
              )
            : CapabilityStatus(c, SupportLevel.available, 'Any folder your account can read.');
      case Capability.serialPorts:
        // Ports are opened directly through the operating system; no program
        // is needed. Android needs a USB driver of its own, not built yet.
        if (android) return no('USB serial adapters are not supported on Android yet.');
        return CapabilityStatus(
          c,
          SupportLevel.available,
          os == HostOs.windows ? 'COM ports, opened directly.' : 'Serial devices under /dev, opened directly.',
        );
      case Capability.remoteDesktop:
        return switch (os) {
          HostOs.android => no('Use an RDP app on Android.'),
          HostOs.windows => planned(['mstsc'], 'Remote Desktop Connection'),
          HostOs.macos => planned(['open'], 'the Windows App or Microsoft Remote Desktop'),
          HostOs.linux => planned(['xfreerdp3', 'xfreerdp', 'wlfreerdp', 'remmina'], 'FreeRDP or Remmina'),
        };
      case Capability.mosh:
        // Both need a pseudo-terminal on this computer, which this release
        // does not have. Kept on the page so the answer is honest.
        if (android || os == HostOs.windows) return no('Mosh is supported on Linux and macOS only.');
        return planned(['mosh-client'], 'mosh-client');
      case Capability.localTerminal:
        if (android) return no('Android does not allow apps to run a system shell.');
        return CapabilityStatus(c, SupportLevel.planned, 'Not available yet; planned for Linux, macOS and Windows.');
      case Capability.localNetworkTools:
        if (android) return no('Run these checks from a server instead.');
        return planned(
          os == HostOs.windows ? ['ping', 'tracert'] : ['ping', 'traceroute', 'tracepath'],
          'the system ping and traceroute',
        );
      case Capability.ansible:
        if (android) return no('Ansible does not run on Android.');
        if (os == HostOs.windows) return no('Ansible does not run on Windows; use it from WSL or a server.');
        return tool(
          ['ansible-playbook'],
          found: (path) => 'Uses $path. Logins by key or agent only; servers reached through a proxy are left out.',
          missing: 'Install Ansible (ansible-core) or set its path in Settings → Integrations.',
        );
      case Capability.cloudImport:
        if (android) return no('The cloud command-line tools do not run on Android.');
        final found = [
          for (final t in [ExternalTool.aws, ExternalTool.doctl, ExternalTool.az])
            if (_tools.locate(t).path case final path?) '${t.program} ($path)',
        ];
        return found.isEmpty
            ? CapabilityStatus(
                c,
                SupportLevel.needsTool,
                'Install and sign in to aws, doctl or az, or set its path in Settings → Integrations. '
                'The app stores no cloud keys.',
                tools: const ['aws', 'doctl', 'az'],
              )
            : CapabilityStatus(
                c,
                SupportLevel.available,
                'Found ${found.join(', ')}. The app stores no cloud keys; the tool uses your own sign-in.',
                tools: const ['aws', 'doctl', 'az'],
              );
      case Capability.launchLinks:
        return switch (os) {
          HostOs.android => no('Android does not pass handulink:// links to the app in this release.'),
          HostOs.macos => CapabilityStatus(
            c,
            SupportLevel.limited,
            'The command line only (--open); macOS does not pass handulink:// links to the app in this release.',
          ),
          _ => CapabilityStatus(
            c,
            SupportLevel.available,
            'The command line (--open), and handulink:// links when turned on and the app is installed from a '
            'package. Each asks before opening a saved connection.',
          ),
        };
      case Capability.git:
        if (android) return no('Git is not available on Android.');
        return planned(['git'], 'the installed Git');
      case Capability.rsync:
        if (android || os == HostOs.windows) return no('rsync is used on Linux and macOS only.');
        return planned(['rsync'], 'the installed rsync');
      case Capability.mcpBridge:
        if (android) return no('MCP clients run on desktop computers.');
        return CapabilityStatus(c, SupportLevel.planned, 'Not available yet; planned for Linux, macOS and Windows.');
    }
  }
}
