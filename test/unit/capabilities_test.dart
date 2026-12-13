import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/platform/capabilities.dart';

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
    expect(r.findExecutable('ansible-playbook'), isNull);
    expect(r.status(Capability.git).level, SupportLevel.available);
    expect(r.status(Capability.git).detail, contains('/usr/bin/git'));
    expect(r.status(Capability.serialPorts).level, SupportLevel.available);
    expect(r.status(Capability.remoteDesktop).level, SupportLevel.available);
    expect(r.status(Capability.ansible).level, SupportLevel.needsTool);
    expect(r.status(Capability.ansible).tools, ['ansible-playbook']);
    expect(r.status(Capability.rsync).level, SupportLevel.needsTool);
  });

  test('Windows uses PATHEXT and the Windows tools', () {
    final r = registry(
      HostOs.windows,
      files: {r'C:\Windows\System32\mstsc.exe', r'C:\Tools\git.cmd', r'C:\Windows\System32\PING.EXE'},
      env: {'Path': r'C:\Windows\System32;C:\Tools', 'PATHEXT': '.COM;.EXE;.BAT;.CMD'},
    );
    expect(r.status(Capability.remoteDesktop).level, SupportLevel.available);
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
}
