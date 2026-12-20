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
    expect(r.status(Capability.serialPorts).level, SupportLevel.unsupported);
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
      Capability.serialPorts,
      Capability.remoteDesktop,
      Capability.mosh,
      Capability.localNetworkTools,
      Capability.ansible,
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
}
