import 'dart:io';

import 'package:path/path.dart' as p;

/// Makes keys and OpenSSH certificates with ssh-keygen, in a temporary
/// directory, for certificate parser and login tests.
class CertFixtures {
  CertFixtures._(this.dir);

  final Directory dir;

  static bool get available =>
      !Platform.isWindows && Process.runSync('sh', ['-c', 'command -v ssh-keygen']).exitCode == 0;

  static Future<CertFixtures> create() async => CertFixtures._(await Directory.systemTemp.createTemp('certs-'));

  String path(String name) => p.join(dir.path, name);

  /// Creates a key pair `<name>` / `<name>.pub` and returns the private key.
  Future<String> key(String name, {String type = 'ed25519', int? bits}) async {
    await _run('ssh-keygen', [
      '-q',
      '-t',
      type,
      if (bits != null) ...['-b', '$bits'],
      '-N',
      '',
      '-C',
      name,
      '-f',
      path(name),
    ]);
    return File(path(name)).readAsString();
  }

  /// The public key line of `<name>.pub`.
  Future<String> publicKey(String name) async => (await File(path('$name.pub')).readAsString()).trim();

  /// Signs `<name>.pub` with the CA key [ca] and returns the certificate
  /// line (`<name>-cert.pub`).
  Future<String> sign(
    String name, {
    required String ca,
    String identity = 'test-id',
    List<String> principals = const [],
    String? validity,
    int? serial,
    bool host = false,
    List<String> options = const [],
    String? rsaAlgorithm,
  }) async {
    await _run('ssh-keygen', [
      '-q',
      '-s',
      path(ca),
      '-I',
      identity,
      if (principals.isNotEmpty) ...['-n', principals.join(',')],
      if (validity != null) ...['-V', validity],
      if (serial != null) ...['-z', '$serial'],
      if (host) '-h',
      if (rsaAlgorithm != null) ...['-t', rsaAlgorithm],
      for (final o in options) ...['-O', o],
      path('$name.pub'),
    ]);
    return (await File(path('$name-cert.pub')).readAsString()).trim();
  }

  /// `SHA256:...` fingerprint of `<name>.pub`, as ssh-keygen prints it.
  Future<String> fingerprint(String name) async {
    final out = await _run('ssh-keygen', ['-l', '-E', 'sha256', '-f', path('$name.pub')]);
    return out.split(RegExp(r'\s+'))[1];
  }

  /// Writes [text] to `<name>` in the fixture directory.
  Future<void> writeFile(String name, String text) => File(path(name)).writeAsString(text);

  Future<void> dispose() => dir.delete(recursive: true);

  static Future<String> _run(String exe, List<String> args) async {
    final r = await Process.run(exe, args);
    if (r.exitCode != 0) throw StateError('$exe ${args.join(' ')} failed: ${r.stderr}');
    return '${r.stdout}';
  }
}
