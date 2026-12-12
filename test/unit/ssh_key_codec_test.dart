import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/domain/services/ssh_key_codec.dart';

bool get _hasSshKeygen {
  try {
    Process.runSync('ssh-keygen', ['-?']);
    return true;
  } on ProcessException {
    return false;
  }
}

void main() {
  late Directory dir;
  setUpAll(() => dir = Directory.systemTemp.createTempSync('sw-keys-'));
  tearDownAll(() => dir.deleteSync(recursive: true));

  for (final alg in KeyAlgorithmChoice.values) {
    for (final pass in [null, 'pässphrase 1']) {
      test('generate ${alg.name}${pass == null ? '' : ' (encrypted)'} and read back, also with ssh-keygen', () async {
        final key = await SshKeyCodec.generate(alg, comment: 'me@box', passphrase: pass);
        expect(key.info.encrypted, pass != null);
        expect(key.info.fingerprint, startsWith('SHA256:'));
        expect(SshKeyCodec.decode(key.privatePem, passphrase: pass), hasLength(1));

        if (_hasSshKeygen && !Platform.isWindows) {
          final f = File(p.join(dir.path, '${alg.name}-${pass == null}'))..writeAsStringSync(key.privatePem);
          Process.runSync('chmod', ['600', f.path]);
          final r = Process.runSync('ssh-keygen', ['-y', '-P', pass ?? '', '-f', f.path]);
          expect(r.exitCode, 0, reason: '${r.stderr}');
          expect((r.stdout as String).split(' ').take(2), key.info.publicKey.split(' ').take(2));
        }
      }, timeout: const Timeout(Duration(minutes: 2)));
    }
  }

  test('wrong or missing passphrase is a passphrase error', () async {
    final key = await SshKeyCodec.generate(KeyAlgorithmChoice.values.first, comment: '', passphrase: 'right');
    final isPass = throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.keyPassphrase));
    expect(() => SshKeyCodec.decode(key.privatePem, passphrase: 'wrong'), isPass);
    expect(() => SshKeyCodec.decode(key.privatePem), isPass);
  });

  test('garbage and public keys are rejected without echoing content', () {
    expect(() => SshKeyCodec.inspect('ssh-ed25519 AAAA me'), throwsA(isA<AppException>()));
    const bad = '-----BEGIN OPENSSH PRIVATE KEY-----\nU0VDUkVUU0VDUkVU\n-----END OPENSSH PRIVATE KEY-----';
    expect(
      () => SshKeyCodec.inspect(bad),
      throwsA(isA<AppException>().having((e) => '${e.message} ${e.cause}', 'text', isNot(contains('U0VDUkVU')))),
    );
  });
}
