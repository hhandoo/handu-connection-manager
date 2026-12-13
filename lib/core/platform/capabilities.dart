import 'dart:io';

import 'package:path/path.dart' as p;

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
  backgroundSessions('Background sessions', 'Keep connections open while the app is in the background'),
  fileDragAndDrop('Drag and drop', 'Drop files from the system file manager onto a folder'),
  localFiles('Local files', 'Browse and transfer files anywhere on this computer'),
  serialPorts('Serial ports', 'Connect to devices on a serial line'),
  remoteDesktop('Remote desktop (RDP)', 'Open RDP sessions in the system client'),
  mosh('Mosh', 'Mobile shell sessions that survive roaming'),
  localTerminal('Local terminal', 'Shells on this computer'),
  localNetworkTools('Ping and traceroute', 'Run network checks from this computer'),
  ansible('Ansible', 'Run playbooks with the installed Ansible'),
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
  CapabilityRegistry({HostOs? os, Map<String, String>? environment, bool Function(String path)? fileExists})
    : os = os ?? HostOs.current,
      _env = environment ?? Platform.environment,
      _exists = fileExists ?? ((path) => File(path).existsSync());

  final HostOs os;
  final Map<String, String> _env;
  final bool Function(String path) _exists;
  final _found = <String, String?>{};

  /// The full path of [program] on `PATH`, or null. Results are cached.
  String? findExecutable(String program) => _found.putIfAbsent(program, () {
    final windows = os == HostOs.windows;
    final ctx = windows ? p.windows : p.posix;
    final path = _env['PATH'] ?? _env['Path'] ?? '';
    final extensions = windows
        ? ['', ...(_env['PATHEXT'] ?? '.EXE;.CMD;.BAT;.COM').toLowerCase().split(';').where((e) => e.isNotEmpty)]
        : [''];
    for (final dir in path.split(windows ? ';' : ':')) {
      if (dir.trim().isEmpty) continue;
      for (final ext in extensions) {
        final candidate = ctx.join(dir.trim(), '$program$ext');
        if (_exists(candidate)) return candidate;
      }
    }
    return null;
  });

  /// The first of [programs] found on `PATH`, or null.
  String? findAny(List<String> programs) {
    for (final program in programs) {
      final found = findExecutable(program);
      if (found != null) return found;
    }
    return null;
  }

  List<CapabilityStatus> all() => [for (final c in Capability.values) status(c)];

  CapabilityStatus status(Capability c) {
    CapabilityStatus no(String why) => CapabilityStatus(c, SupportLevel.unsupported, why);
    CapabilityStatus tool(List<String> programs, String found, String missing) {
      final hit = findAny(programs);
      return hit == null
          ? CapabilityStatus(c, SupportLevel.needsTool, missing, tools: programs)
          : CapabilityStatus(c, SupportLevel.available, '$found ($hit).', tools: programs);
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
        final sock = _env['SSH_AUTH_SOCK'];
        return sock == null || sock.isEmpty
            ? CapabilityStatus(
                c,
                SupportLevel.limited,
                'No agent is running in this session (SSH_AUTH_SOCK is not set).',
              )
            : CapabilityStatus(c, SupportLevel.available, 'Agent socket found.');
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
        if (android || os == HostOs.windows) return no('Serial lines are supported on Linux and macOS only.');
        return tool(['stty'], 'Uses stty', 'Needs the stty program.');
      case Capability.remoteDesktop:
        return switch (os) {
          HostOs.android => no('Use an RDP app on Android.'),
          HostOs.windows => tool(
            ['mstsc'],
            'Uses Remote Desktop Connection',
            'Remote Desktop Connection (mstsc) was not found.',
          ),
          HostOs.macos => tool(
            ['open'],
            'Opens .rdp files with the Windows App or Microsoft Remote Desktop',
            'The open command was not found.',
          ),
          HostOs.linux => tool(
            ['xfreerdp3', 'xfreerdp', 'wlfreerdp', 'remmina'],
            'Uses FreeRDP or Remmina',
            'Install FreeRDP (xfreerdp) or Remmina.',
          ),
        };
      case Capability.mosh:
        if (android || os == HostOs.windows) return no('Mosh is supported on Linux and macOS only.');
        final client = findExecutable('mosh-client');
        if (client == null) {
          return CapabilityStatus(
            c,
            SupportLevel.needsTool,
            'Install mosh (mosh-client).',
            tools: const ['mosh-client'],
          );
        }
        return CapabilityStatus(c, SupportLevel.limited, 'mosh-client found; Mosh sessions need the local terminal.');
      case Capability.localTerminal:
        if (android) return no('Android does not allow apps to run a system shell.');
        return CapabilityStatus(c, SupportLevel.planned, 'Not available yet; planned for Linux, macOS and Windows.');
      case Capability.localNetworkTools:
        if (android) return no('Run these checks from a server instead.');
        return tool(
          os == HostOs.windows ? ['ping', 'tracert'] : ['ping', 'traceroute', 'tracepath'],
          'Uses the system tools',
          'The ping program was not found.',
        );
      case Capability.ansible:
        if (android) return no('Ansible does not run on Android.');
        if (os == HostOs.windows) return no('Ansible does not run on Windows; use it from WSL or a server.');
        return tool(['ansible-playbook'], 'Uses the installed Ansible', 'Install Ansible (ansible-playbook).');
      case Capability.git:
        if (android) return no('Git is not available on Android.');
        return tool(['git'], 'Uses the installed Git', 'Install Git.');
      case Capability.rsync:
        if (android || os == HostOs.windows) return no('rsync is used on Linux and macOS only.');
        return tool(['rsync'], 'Uses the installed rsync', 'Install rsync.');
      case Capability.mcpBridge:
        if (android) return no('MCP clients run on desktop computers.');
        return CapabilityStatus(c, SupportLevel.planned, 'Not available yet; planned for Linux, macOS and Windows.');
    }
  }
}
