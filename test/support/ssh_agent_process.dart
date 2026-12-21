import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A real OpenSSH agent for tests, listening on a socket in a private
/// temporary directory. Keys are added with `ssh-add`; nothing touches the
/// agent of the person running the tests.
class TestSshAgent {
  TestSshAgent._(this.dir, this._process);

  final Directory dir;
  final Process _process;

  String get socketPath => p.join(dir.path, 'agent.sock');

  /// The environment a program needs to use this agent.
  Map<String, String> get environment => {'SSH_AUTH_SOCK': socketPath};

  static bool get available =>
      !Platform.isWindows && Process.runSync('sh', ['-c', 'command -v ssh-agent && command -v ssh-add']).exitCode == 0;

  /// Starts `ssh-agent -D -a <socket>` and waits until the socket exists.
  static Future<TestSshAgent> start() async {
    final dir = await Directory.systemTemp.createTemp('agent-');
    final sock = p.join(dir.path, 'agent.sock');
    final process = await Process.start('ssh-agent', ['-D', '-a', sock]);
    process.stdout.drain<void>().ignore();
    process.stderr.drain<void>().ignore();
    final agent = TestSshAgent._(dir, process);
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!File(sock).existsSync() && FileSystemEntity.typeSync(sock) != FileSystemEntityType.unixDomainSock) {
      if (DateTime.now().isAfter(deadline)) {
        await agent.dispose();
        throw StateError('ssh-agent did not create its socket');
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return agent;
  }

  /// Adds the private key at [keyPath] (ssh-add needs it to be 0600).
  Future<void> add(String keyPath, {Duration? lifetime}) async {
    await Process.run('chmod', ['600', keyPath]);
    final r = await Process.run('ssh-add', [
      if (lifetime != null) ...['-t', '${lifetime.inSeconds}'],
      keyPath,
    ], environment: environment);
    if (r.exitCode != 0) throw StateError('ssh-add failed: ${r.stderr}');
  }

  /// The public keys the agent holds, as `ssh-add -L` prints them.
  Future<List<String>> list() async {
    final r = await Process.run('ssh-add', ['-L'], environment: environment);
    if (r.exitCode == 1) return const [];
    if (r.exitCode != 0) throw StateError('ssh-add -L failed: ${r.stderr}');
    return '${r.stdout}'.split('\n').where((l) => l.trim().isNotEmpty).toList();
  }

  Future<void> dispose() async {
    _process.kill();
    await _process.exitCode.timeout(const Duration(seconds: 5), onTimeout: () => -1);
    if (dir.existsSync()) await dir.delete(recursive: true);
  }
}
