import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/services/ssh_key_codec.dart';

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

  test('an encrypted key is unlocked on another isolate, and the window keeps drawing', () async {
    for (final alg in KeyAlgorithmChoice.values) {
      final key = await SshKeyCodec.generate(alg, comment: 'me@box', passphrase: 'right');
      // The UI isolate stays free: a timer keeps firing while the key unlocks.
      var ticks = 0;
      final timer = Timer.periodic(const Duration(milliseconds: 10), (_) => ticks++);
      final unlocking = Stopwatch()..start();
      final pairs = await SshKeyCodec.decodeInBackground(key.privatePem, passphrase: 'right');
      timer.cancel();
      expect(pairs, hasLength(1));
      if (unlocking.elapsedMilliseconds > 100) expect(ticks, greaterThan(2), reason: alg.name);

      // The key pairs come back whole: they sign for the original key.
      final data = Uint8List.fromList(utf8.encode('signed'));
      final here = SshKeyCodec.decode(key.privatePem, passphrase: 'right').single;
      expect(pairs.single.toPublicKey().encode(), here.toPublicKey().encode(), reason: alg.name);
      final public = here.toPublicKey() as dynamic;
      expect(public.verify(data, pairs.single.sign(data)), isTrue, reason: alg.name);

      final isPass = throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.keyPassphrase));
      await expectLater(SshKeyCodec.decodeInBackground(key.privatePem, passphrase: 'wrong'), isPass);
      await expectLater(SshKeyCodec.decodeInBackground(key.privatePem), isPass);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('garbage and public keys are rejected without echoing content', () {
    expect(() => SshKeyCodec.inspect('ssh-ed25519 AAAA me'), throwsA(isA<AppException>()));
    const bad = '-----BEGIN OPENSSH PRIVATE KEY-----\nU0VDUkVUU0VDUkVU\n-----END OPENSSH PRIVATE KEY-----';
    expect(
      () => SshKeyCodec.inspect(bad),
      throwsA(isA<AppException>().having((e) => '${e.message} ${e.cause}', 'text', isNot(contains('U0VDUkVU')))),
    );
  });
}
