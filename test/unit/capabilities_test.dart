import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/platform/capabilities.dart';

void main() {
  CapabilityRegistry registry(HostOs os, {Set<String> files = const {}, Map<String, String>? env}) =>
      CapabilityRegistry(
        os: os,
        environment:
            env ?? (os == HostOs.windows ? {'PATH': r'C:\Windows\System32;C:\Tools'} : {'PATH': '/usr/bin:/bin'}),
        fileExists: files.contains,
      );

  test('every capability has an answer on every platform', () {
    for (final os in HostOs.values) {
      final all = registry(os).all();
      expect(all.map((s) => s.capability), Capability.values);
      for (final s in all) {
        expect(s.detail, isNotEmpty, reason: '${os.name} ${s.capability.name}');
      }
    }
  });

  test('Android marks desktop-only features unsupported', () {
    final r = registry(HostOs.android);
    for (final c in [
      Capability.sshAgent,
      Capability.serialPorts,
      Capability.remoteDesktop,
      Capability.mosh,
      Capability.localTerminal,
      Capability.ansible,
      Capability.git,
      Capability.mcpBridge,
      Capability.fileDragAndDrop,
      Capability.agentForwarding,
      Capability.securityKeys,
      Capability.cloudImport,
    ]) {
      expect(r.status(c).level, SupportLevel.unsupported, reason: c.name);
      expect(r.status(c).usable, isFalse);
    }
    expect(r.status(Capability.localFiles).level, SupportLevel.limited);
  });

  test('programs are found on PATH without running anything', () {
    final r = registry(HostOs.linux, files: {'/usr/bin/git', '/bin/stty', '/usr/bin/xfreerdp'});
    expect(r.findExecutable('git'), '/usr/bin/git');
    expect(r.findExecutable('stty'), '/bin/stty');
    expect(r.findAny(['xfreerdp3', 'xfreerdp']), '/usr/bin/xfreerdp');
    expect(r.findExecutable('ansible-playbook'), isNull);
    // The program found is named, but the feature is not claimed.
    expect(r.status(Capability.git).detail, contains('/usr/bin/git'));
    expect(r.status(Capability.ansible).tools, ['ansible-playbook']);
  });

  test('Windows uses PATHEXT and the Windows tools', () {
    final r = registry(
      HostOs.windows,
      files: {r'C:\Windows\System32\mstsc.exe', r'C:\Tools\git.cmd', r'C:\Windows\System32\PING.EXE'},
      env: {'Path': r'C:\Windows\System32;C:\Tools', 'PATHEXT': '.COM;.EXE;.BAT;.CMD'},
    );
    expect(r.findExecutable('mstsc'), r'C:\Windows\System32\mstsc.exe');
    expect(r.findExecutable('git'), r'C:\Tools\git.cmd');
    expect(r.status(Capability.serialPorts).level, SupportLevel.available);
    expect(r.status(Capability.serialPorts).tools, isEmpty);
    expect(r.status(Capability.ansible).level, SupportLevel.unsupported);
    expect(r.status(Capability.sshAgent).level, SupportLevel.limited);
  });

  test('the SSH agent depends on SSH_AUTH_SOCK', () {
    expect(registry(HostOs.linux).status(Capability.sshAgent).level, SupportLevel.limited);
    final withAgent = registry(HostOs.macos, env: {'PATH': '/usr/bin', 'SSH_AUTH_SOCK': '/tmp/agent.sock'});
    expect(withAgent.status(Capability.sshAgent).level, SupportLevel.available);
  });

  test('unbuilt features say so instead of claiming support', () {
    for (final os in [HostOs.linux, HostOs.macos, HostOs.windows]) {
      expect(registry(os).status(Capability.localTerminal).level, SupportLevel.planned);
      expect(registry(os).status(Capability.mcpBridge).level, SupportLevel.planned);
    }
  });

  test('features the app does not have are never available, even with every program installed', () {
    // Every program any capability looks for, in every PATH directory.
    const programs = [
      'stty', 'mstsc', 'open', 'xfreerdp3', 'xfreerdp', 'wlfreerdp', 'remmina', 'mosh-client', 'ping', //
      'tracert', 'traceroute', 'tracepath', 'ansible-playbook', 'git', 'rsync',
    ];
    const unbuilt = [
      Capability.remoteDesktop,
      Capability.mosh,
      Capability.localTerminal,
      Capability.localNetworkTools,
      Capability.git,
      Capability.rsync,
    ];
    for (final os in HostOs.values) {
      final windows = os == HostOs.windows;
      final dirs = windows ? [r'C:\Windows\System32', r'C:\Tools'] : ['/usr/bin', '/bin'];
      final r = registry(
        os,
        files: {
          for (final d in dirs)
            for (final p in programs) windows ? '$d\\$p.exe' : '$d/$p',
        },
      );
      for (final c in unbuilt) {
        final s = r.status(c);
        expect(s.usable, isFalse, reason: '${os.name} ${c.name}: ${s.level.name}');
        expect(s.level, anyOf(SupportLevel.planned, SupportLevel.unsupported), reason: '${os.name} ${c.name}');
      }
    }
  });

  test('0.4.0 features have a real level on every platform', () {
    const expected = <Capability, Map<HostOs, SupportLevel>>{
      Capability.agentForwarding: {
        HostOs.linux: SupportLevel.limited, // no SSH_AUTH_SOCK in this environment
        HostOs.macos: SupportLevel.limited,
        HostOs.windows: SupportLevel.limited,
        HostOs.android: SupportLevel.unsupported,
      },
      Capability.securityKeys: {
        HostOs.linux: SupportLevel.limited,
        HostOs.macos: SupportLevel.limited,
        HostOs.windows: SupportLevel.limited,
        HostOs.android: SupportLevel.unsupported,
      },
      Capability.sshCertificates: {
        HostOs.linux: SupportLevel.available,
        HostOs.macos: SupportLevel.available,
        HostOs.windows: SupportLevel.available,
        HostOs.android: SupportLevel.limited,
      },
      Capability.proxies: {
        HostOs.linux: SupportLevel.available,
        HostOs.macos: SupportLevel.available,
        HostOs.windows: SupportLevel.available,
        HostOs.android: SupportLevel.available,
      },
      Capability.groupSettings: {
        HostOs.linux: SupportLevel.available,
        HostOs.macos: SupportLevel.available,
        HostOs.windows: SupportLevel.available,
        HostOs.android: SupportLevel.available,
      },
      Capability.commandHistory: {
        HostOs.linux: SupportLevel.available,
        HostOs.macos: SupportLevel.available,
        HostOs.windows: SupportLevel.available,
        HostOs.android: SupportLevel.available,
      },
      Capability.biometricUnlock: {
        HostOs.linux: SupportLevel.unsupported,
        HostOs.macos: SupportLevel.limited,
        HostOs.windows: SupportLevel.limited,
        HostOs.android: SupportLevel.available,
      },
      Capability.telnet: {
        HostOs.linux: SupportLevel.available,
        HostOs.macos: SupportLevel.available,
        HostOs.windows: SupportLevel.available,
        HostOs.android: SupportLevel.available,
      },
      Capability.cloudImport: {
        HostOs.linux: SupportLevel.needsTool,
        HostOs.macos: SupportLevel.needsTool,
        HostOs.windows: SupportLevel.needsTool,
        HostOs.android: SupportLevel.unsupported,
      },
      Capability.launchLinks: {
        HostOs.linux: SupportLevel.available,
        HostOs.macos: SupportLevel.limited,
        HostOs.windows: SupportLevel.available,
        HostOs.android: SupportLevel.unsupported,
      },
      Capability.serialPorts: {
        HostOs.linux: SupportLevel.available,
        HostOs.macos: SupportLevel.available,
        HostOs.windows: SupportLevel.available,
        HostOs.android: SupportLevel.unsupported,
      },
      Capability.ansible: {
        HostOs.linux: SupportLevel.needsTool,
        HostOs.macos: SupportLevel.needsTool,
        HostOs.windows: SupportLevel.unsupported,
        HostOs.android: SupportLevel.unsupported,
      },
      Capability.localTerminal: {
        HostOs.linux: SupportLevel.planned,
        HostOs.macos: SupportLevel.planned,
        HostOs.windows: SupportLevel.planned,
        HostOs.android: SupportLevel.unsupported,
      },
      Capability.mosh: {
        HostOs.linux: SupportLevel.planned,
        HostOs.macos: SupportLevel.planned,
        HostOs.windows: SupportLevel.unsupported,
        HostOs.android: SupportLevel.unsupported,
      },
    };
    for (final MapEntry(key: c, value: levels) in expected.entries) {
      for (final MapEntry(key: os, value: level) in levels.entries) {
        expect(registry(os).status(c).level, level, reason: '${os.name} ${c.name}');
      }
    }
    // Serial ports need no program any more.
    for (final os in HostOs.values) {
      expect(registry(os).status(Capability.serialPorts).tools, isEmpty);
    }
  });

  test('the agent makes forwarding and security keys available on Linux', () {
    final r = registry(HostOs.linux, env: {'PATH': '/usr/bin', 'SSH_AUTH_SOCK': '/tmp/agent.sock'});
    expect(r.status(Capability.agentForwarding).level, SupportLevel.available);
    expect(r.status(Capability.securityKeys).level, SupportLevel.available);
  });

  test('Windows Hello says the PIN is accepted too', () {
    expect(registry(HostOs.windows).status(Capability.biometricUnlock).detail, contains('PIN also accepted'));
  });

  test('Ansible and cloud import become available once their program is found', () {
    final r = registry(HostOs.linux, files: {'/usr/bin/ansible-playbook', '/usr/bin/doctl'});
    expect(r.status(Capability.ansible).level, SupportLevel.available);
    expect(r.status(Capability.ansible).detail, contains('/usr/bin/ansible-playbook'));
    final cloud = r.status(Capability.cloudImport);
    expect(cloud.level, SupportLevel.available);
    expect(cloud.detail, contains('doctl (/usr/bin/doctl)'));
    expect(cloud.detail, isNot(contains('aws (')));
  });

  test('a saved tool path is used, and the usual install directories are searched', () {
    final saved = CapabilityRegistry(
      os: HostOs.macos,
      environment: {'PATH': '/usr/bin', 'HOME': '/Users/me'},
      fileExists: {'/Users/me/tools/az', '/opt/homebrew/bin/ansible-playbook'}.contains,
      toolPaths: {'az': '/Users/me/tools/az'},
    );
    expect(saved.status(Capability.cloudImport).detail, contains('az (/Users/me/tools/az)'));
    // Not on PATH, but where Homebrew puts it.
    expect(saved.status(Capability.ansible).level, SupportLevel.available);
  });
}
