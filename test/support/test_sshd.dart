import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A disposable, unprivileged OpenSSH server for integration tests.
///
/// Looks for binaries in `SSHD_ROOT` (a directory containing usr/sbin/sshd
/// and usr/lib/openssh/*), then `.test-tools/root`, then the system. Runs
/// as the current user on 127.0.0.1 with a random high port; only the
/// current user can log in, with keys from [authorizedKeys].
class TestSshd {
  TestSshd._(this.dir, this.port, this._root, this._extraConfig);

  final Directory dir;
  final int port;
  final String _root;
  final List<String> _extraConfig;
  Process? _process;
  final _log = StringBuffer();

  String get user => Platform.environment['USER'] ?? Platform.environment['LOGNAME'] ?? 'root';
  String get log => _log.toString();
  String get hostKeyPath => p.join(dir.path, 'host_ed25519');
  String get authorizedKeys => p.join(dir.path, 'authorized_keys');

  static String? findRoot() {
    final candidates = [Platform.environment['SSHD_ROOT'], p.join(Directory.current.path, '.test-tools', 'root'), '/'];
    for (final c in candidates.whereType<String>()) {
      if (File(p.join(c, 'usr', 'sbin', 'sshd')).existsSync() &&
          File(p.join(c, 'usr', 'lib', 'openssh', 'sftp-server')).existsSync()) {
        return c;
      }
    }
    return null;
  }

  static bool get available => !Platform.isWindows && findRoot() != null && _which('ssh-keygen');

  static bool _which(String tool) => Process.runSync('sh', ['-c', 'command -v $tool']).exitCode == 0;

  /// [extraConfig] lines are appended to sshd_config (for example
  /// `SetEnv PATH=…` to put fake programs in front of the real ones).
  static Future<TestSshd> start({List<String> extraConfig = const []}) async {
    final root = findRoot();
    if (root == null) throw StateError('sshd not found');
    final dir = await Directory.systemTemp.createTemp('sw-sshd-');
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    final s = TestSshd._(dir, port, root, extraConfig);
    await s._keygen('host_ed25519', type: 'ed25519');
    await File(s.authorizedKeys).writeAsString('');
    await s._run();
    return s;
  }

  /// Creates a client key with ssh-keygen and returns the private key PEM.
  Future<String> createClientKey(
    String name, {
    String type = 'ed25519',
    String passphrase = '',
    bool authorize = true,
  }) async {
    await _keygen(name, type: type, passphrase: passphrase);
    if (authorize) {
      final pub = await File(p.join(dir.path, '$name.pub')).readAsString();
      await File(authorizedKeys).writeAsString(pub, mode: FileMode.append);
    }
    return File(p.join(dir.path, name)).readAsString();
  }

  Future<void> _keygen(String name, {required String type, String passphrase = ''}) async {
    final path = p.join(dir.path, name);
    for (final f in [path, '$path.pub']) {
      if (File(f).existsSync()) File(f).deleteSync();
    }
    final r = await Process.run('ssh-keygen', [
      '-q',
      '-t',
      type,
      if (type == 'rsa') ...['-b', '3072'],
      '-N',
      passphrase,
      '-C',
      'test',
      '-f',
      path,
    ]);
    if (r.exitCode != 0) throw StateError('ssh-keygen failed: ${r.stderr}');
  }

  /// Replaces the host key and restarts (for "changed host key" tests).
  Future<void> rotateHostKey() async {
    await stop();
    await _keygen('host_ed25519', type: 'ed25519');
    await _run();
  }

  Future<String> hostFingerprint() async {
    final r = await Process.run('ssh-keygen', ['-l', '-E', 'sha256', '-f', '$hostKeyPath.pub']);
    return (r.stdout as String).split(' ')[1];
  }

  Future<void> _run() async {
    final lib = p.join(_root, 'usr', 'lib', 'openssh');
    final config = File(p.join(dir.path, 'sshd_config'));
    await config.writeAsString(
      [
        'Port $port',
        'ListenAddress 127.0.0.1',
        'HostKey $hostKeyPath',
        'PidFile ${p.join(dir.path, 'sshd.pid')}',
        'AuthorizedKeysFile $authorizedKeys',
        'StrictModes no',
        'UsePAM no',
        'PasswordAuthentication yes',
        'KbdInteractiveAuthentication no',
        'PubkeyAuthentication yes',
        'Subsystem sftp ${p.join(lib, 'sftp-server')}',
        if (File(p.join(lib, 'sshd-session')).existsSync()) 'SshdSessionPath ${p.join(lib, 'sshd-session')}',
        if (File(p.join(lib, 'sshd-auth')).existsSync()) 'SshdAuthPath ${p.join(lib, 'sshd-auth')}',
        'AllowTcpForwarding yes',
        'GatewayPorts no',
        'MaxAuthTries 10',
        // Since 9.8 sshd blocks an address after failed logins, which the
        // wrong-password tests trigger on purpose. sshd-session appeared in
        // the same release, and older versions reject the unknown option.
        if (File(p.join(lib, 'sshd-session')).existsSync()) 'PerSourcePenalties no',
        'LogLevel VERBOSE',
        ..._extraConfig,
        '',
      ].join('\n'),
    );
    final sshd = p.join(_root, 'usr', 'sbin', 'sshd');
    final proc = await Process.start(sshd, ['-D', '-e', '-f', config.path]);
    _process = proc;
    proc.stdout.transform(const SystemEncoding().decoder).listen(_log.write);
    proc.stderr.transform(const SystemEncoding().decoder).listen(_log.write);
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(deadline)) {
      try {
        final s = await Socket.connect('127.0.0.1', port, timeout: const Duration(milliseconds: 300));
        s.destroy();
        return;
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    throw StateError('sshd did not start:\n$log');
  }

  Future<void> stop() async {
    final proc = _process;
    _process = null;
    if (proc == null) return;
    proc.kill();
    await proc.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        proc.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
  }

  Future<void> dispose() async {
    await stop();
    // Kill leftover per-connection session processes for this server.
    await Process.run('pkill', ['-f', dir.path]);
    await dir.delete(recursive: true);
  }
}
