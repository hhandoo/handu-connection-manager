import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/services/ssh_certificate.dart';
import 'package:handu_link/domain/services/ssh_key_codec.dart';

import '../support/ssh_certs.dart';

void main() {
  final skip = CertFixtures.available ? null : 'needs ssh-keygen';
  late CertFixtures f;

  setUpAll(() async {
    if (skip != null) return;
    f = await CertFixtures.create();
    await f.key('ca');
  });
  tearDownAll(() async {
    if (skip == null) await f.dispose();
  });

  group('user certificates made by ssh-keygen', () {
    for (final (type, bits, certType, keyType) in [
      ('ed25519', null, 'ssh-ed25519-cert-v01@openssh.com', 'ssh-ed25519'),
      ('ecdsa', 256, 'ecdsa-sha2-nistp256-cert-v01@openssh.com', 'ecdsa-sha2-nistp256'),
      ('ecdsa', 384, 'ecdsa-sha2-nistp384-cert-v01@openssh.com', 'ecdsa-sha2-nistp384'),
      ('rsa', 2048, 'ssh-rsa-cert-v01@openssh.com', 'ssh-rsa'),
    ]) {
      test(certType, () async {
        final name = 'user_${type}_${bits ?? ''}';
        await f.key(name, type: type, bits: bits);
        final line = await f.sign(
          name,
          ca: 'ca',
          identity: 'alice@example.com',
          principals: ['alice', 'deploy'],
          validity: '20200101:20991231',
          serial: 42,
          options: ['force-command=/usr/bin/uptime', 'source-address=10.0.0.0/8', 'no-port-forwarding'],
        );
        final cert = SshCertificate.parse(line);
        expect(cert.type, certType);
        expect(cert.keyType, keyType);
        expect(cert.kind, SshCertificateKind.user);
        expect(cert.keyId, 'alice@example.com');
        expect(cert.principals, ['alice', 'deploy']);
        expect(cert.serial, 42);
        // ssh-keygen reads -V in local time, as DateTime() does.
        expect(cert.validAfter!.isAtSameMomentAs(DateTime(2020)), isTrue);
        expect(cert.validBefore!.isAtSameMomentAs(DateTime(2099, 12, 31)), isTrue);
        expect(
          cert.criticalOptions,
          containsAll(const [
            SshCertificateOption('force-command', '/usr/bin/uptime'),
            SshCertificateOption('source-address', '10.0.0.0/8'),
          ]),
        );
        expect(cert.extensions.map((e) => e.name), contains('permit-pty'));
        expect(cert.extensions.map((e) => e.name), isNot(contains('permit-port-forwarding')));
        // The certificate belongs to the key it certifies, and names its CA.
        expect(cert.publicKeyFingerprint, await f.fingerprint(name));
        expect(cert.caFingerprint, await f.fingerprint('ca'));
        expect(base64.encode(cert.publicKeyBlob), (await f.publicKey(name)).split(' ')[1]);
        expect(cert.isRsa, type == 'rsa');
        expect(cert.isValidAt(DateTime(2030)), isTrue);
      }, skip: skip);
    }
  });

  test('validity: forever, expired and not yet valid', () async {
    await f.key('v');
    final forever = SshCertificate.parse(await f.sign('v', ca: 'ca'));
    expect(forever.validAfter, isNull);
    expect(forever.validBefore, isNull);
    expect(forever.isValidAt(DateTime(2999)), isTrue);
    expect(forever.principals, isEmpty);

    final expired = SshCertificate.parse(await f.sign('v', ca: 'ca', validity: '20000101:20010101'));
    expect(expired.isExpiredAt(DateTime(2026)), isTrue);
    expect(expired.isValidAt(DateTime(2026)), isFalse);

    final future = SshCertificate.parse(await f.sign('v', ca: 'ca', validity: '20900101:20910101'));
    expect(future.isNotYetValidAt(DateTime(2026)), isTrue);
    expect(future.isValidAt(DateTime(2026)), isFalse);
  }, skip: skip);

  test('host certificates are refused unless asked for', () async {
    await f.key('h');
    final line = await f.sign('h', ca: 'ca', host: true, principals: ['server.example.com']);
    expect(
      () => SshCertificate.parse(line),
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('host certificate'))),
    );
    expect(SshCertificate.parse(line, allowHost: true).kind, SshCertificateKind.host);
  }, skip: skip);

  test('truncated, padded, mislabelled and oversized input is refused', () async {
    await f.key('t');
    final line = await f.sign('t', ca: 'ca');
    final parts = line.split(' ');
    final blob = base64.decode(parts[1]);

    expect(() => SshCertificate.parseBlob(Uint8List.sublistView(blob, 0, blob.length - 10)), throwsFormatException);
    expect(() => SshCertificate.parseBlob(Uint8List.fromList([...blob, 0, 0, 0, 0])), throwsFormatException);
    expect(() => SshCertificate.parse('ssh-rsa-cert-v01@openssh.com ${parts[1]}'), throwsFormatException);
    final plainKey = await f.publicKey('t');
    expect(() => SshCertificate.parse(plainKey), throwsFormatException);
    expect(() => SshCertificate.parse('ssh-ed25519-cert-v01@openssh.com !!!'), throwsFormatException);
    expect(() => SshCertificate.parse('nonsense'), throwsFormatException);
    expect(() => SshCertificate.parseBlob(Uint8List(SshCertificate.maxBytes + 1)), throwsFormatException);
    // The comment after the base64 text is kept.
    expect(SshCertificate.parse(line).comment, 't');
  }, skip: skip);

  test('every certificate type maps to the key type it certifies', () {
    expect(SshCertificate.baseTypeOf('sk-ssh-ed25519-cert-v01@openssh.com'), 'sk-ssh-ed25519@openssh.com');
    expect(
      SshCertificate.baseTypeOf('sk-ecdsa-sha2-nistp256-cert-v01@openssh.com'),
      'sk-ecdsa-sha2-nistp256@openssh.com',
    );
    expect(SshCertificate.isCertificateType('ssh-ed25519'), isFalse);
    expect(SshKeyCodec.fingerprintOfBlob(Uint8List(0)), startsWith('SHA256:'));
  });
}
