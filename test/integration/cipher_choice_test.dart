@Tags(['integration'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Servers that offer only some ciphers (a FIPS build without ChaCha20, say)
/// still connect, run commands and move files, whichever cipher is agreed.
void main() {
  if (!TestSshd.available) {
    test('cipher choice', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  for (final (ciphers, macs) in [
    ('aes256-ctr,aes128-ctr', null),
    ('aes256-gcm@openssh.com,aes128-gcm@openssh.com', null),
    // AES-CTR would need a MAC, and this client has neither of these: it
    // must fall back to AES-GCM, which needs none.
    ('aes256-ctr,aes256-gcm@openssh.com', 'umac-128-etm@openssh.com,umac-64-etm@openssh.com'),
  ]) {
    group('a server offering only $ciphers${macs == null ? '' : ' with $macs'}', () {
      late TestSshd sshd;
      late TestEnv env;
      late String keyId;

      setUpAll(
        () async => sshd = await TestSshd.start(extraConfig: ['Ciphers $ciphers', if (macs != null) 'MACs $macs']),
      );
      tearDownAll(() => sshd.dispose());

      setUp(() async {
        env = TestEnv();
        final pem = await sshd.createClientKey('client_${DateTime.now().microsecondsSinceEpoch}');
        keyId = (await env.vault.importKey(label: 'test key', privatePem: pem)).id;
      });
      tearDown(() => env.dispose());

      test('connects, runs a command and reads a file back intact', () async {
        final conn = await env.connector.connect(
          SshTarget(
            label: 'test',
            host: '127.0.0.1',
            port: sshd.port,
            username: sshd.user,
            authMethod: AuthMethod.publicKey,
            keyId: keyId,
            connectTimeout: const Duration(seconds: 10),
            keepAlive: null,
          ),
          ScriptedInteraction(),
        );
        addTearDown(conn.close);
        expect((await conn.run('echo ok')).trim(), 'ok');

        // Several packets' worth, so every packet's encryption and MAC is used.
        final data = Uint8List.fromList(List.generate(300000, (i) => (i * 31 + i ~/ 7) & 0xff));
        final path = p.join(sshd.dir.path, 'blob.bin');
        await File(path).writeAsBytes(data);
        final sftp = await conn.sftp();
        final file = await sftp.open(path);
        final read = await file.readBytes();
        await file.close();
        expect(read, data);
        expect(sshd.log, isNot(contains('no matching cipher')));
      });
    });
  }
}
