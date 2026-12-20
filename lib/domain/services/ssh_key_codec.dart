import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' as crypto;
import 'package:dartssh2/dartssh2.dart';
import 'package:pointycastle/export.dart' as pc;

import '../../core/errors/app_exception.dart';

/// Information extracted from a private key file. Contains no secret.
class PrivateKeyInfo {
  const PrivateKeyInfo({
    required this.algorithm,
    required this.publicKey,
    required this.fingerprint,
    required this.encrypted,
    required this.comment,
  });

  final String algorithm;

  /// OpenSSH one-line public key.
  final String publicKey;
  final String fingerprint;
  final bool encrypted;
  final String comment;
}

enum KeyAlgorithmChoice {
  ed25519('Ed25519 (recommended)'),
  ecdsa256('ECDSA P-256'),
  ecdsa384('ECDSA P-384'),
  rsa3072('RSA 3072'),
  rsa4096('RSA 4096');

  const KeyAlgorithmChoice(this.label);
  final String label;
}

class GeneratedKey {
  const GeneratedKey({required this.privatePem, required this.info});
  final String privatePem;
  final PrivateKeyInfo info;
}

/// Parsing, fingerprinting and generation of SSH keys.
///
/// Uses dartssh2 for OpenSSH/PEM decoding and serialisation, the
/// `cryptography` package for Ed25519 key generation and pointycastle (a
/// dartssh2 dependency) for RSA and ECDSA generation. All randomness comes
/// from `Random.secure()`.
class SshKeyCodec {
  const SshKeyCodec._();

  /// OpenSSH SHA256 fingerprint of a public key blob.
  static String fingerprintOfBlob(Uint8List blob) {
    final digest = pc.SHA256Digest().process(blob);
    return 'SHA256:${base64.encode(digest).replaceAll('=', '')}';
  }

  static String publicKeyLine(Uint8List blob, {String comment = ''}) {
    final type = SSHHostKey.getType(blob);
    final line = '$type ${base64.encode(blob)}';
    return comment.isEmpty ? line : '$line $comment';
  }

  static bool isEncrypted(String pem) {
    try {
      return SSHKeyPair.isEncryptedPem(pem);
    } on Object catch (e) {
      throw AppException.from(e, action: 'Reading private key');
    }
  }

  /// Extracts public information. For encrypted OpenSSH keys the public key
  /// is stored unencrypted in the file, so no passphrase is needed; legacy
  /// encrypted PEM keys require [passphrase].
  static PrivateKeyInfo inspect(String pem, {String? passphrase}) {
    final trimmed = pem.trim();
    if (!trimmed.contains('PRIVATE KEY-----')) {
      throw AppException(FailureKind.keyDecode, 'This file does not contain a private key.');
    }
    final encrypted = isEncrypted(trimmed);
    try {
      if (trimmed.contains('BEGIN OPENSSH PRIVATE KEY')) {
        final body = SSHPem.decode(trimmed);
        final pairs = OpenSSHKeyPairs.decode(body.content);
        if (pairs.publicKeys.isEmpty) {
          throw AppException(FailureKind.keyDecode, 'The key file contains no keys.');
        }
        final blob = pairs.publicKeys.first;
        String comment = '';
        if (!encrypted) {
          final keys = pairs.getPrivateKeys();
          comment = keys.first.comment ?? '';
        }
        return PrivateKeyInfo(
          algorithm: SSHHostKey.getType(blob),
          publicKey: publicKeyLine(blob, comment: comment),
          fingerprint: fingerprintOfBlob(blob),
          encrypted: encrypted,
          comment: comment,
        );
      }
      if (encrypted && (passphrase == null || passphrase.isEmpty)) {
        throw AppException(
          FailureKind.keyPassphrase,
          'This key is encrypted with a legacy PEM format. Enter its passphrase to import it.',
        );
      }
      final pair = SSHKeyPair.fromPem(trimmed, encrypted ? passphrase : null).first;
      final blob = pair.toPublicKey().encode();
      return PrivateKeyInfo(
        algorithm: SSHHostKey.getType(blob),
        publicKey: publicKeyLine(blob),
        fingerprint: fingerprintOfBlob(blob),
        encrypted: encrypted,
        comment: '',
      );
    } on AppException {
      rethrow;
    } on Object catch (e) {
      throw AppException.from(e, action: 'Reading private key');
    }
  }

  /// Decodes key pairs for authentication. Throws [AppException] with kind
  /// [FailureKind.keyPassphrase] for a missing or wrong passphrase.
  static List<SSHKeyPair> decode(String pem, {String? passphrase}) {
    final encrypted = isEncrypted(pem);
    if (encrypted && (passphrase == null || passphrase.isEmpty)) {
      throw AppException(FailureKind.keyPassphrase, 'The private key is encrypted and needs a passphrase.');
    }
    try {
      return SSHKeyPair.fromPem(pem, encrypted ? passphrase : null);
    } on SSHKeyDecryptError {
      throw AppException(FailureKind.keyPassphrase, 'The private key passphrase is incorrect.');
    } on ArgumentError catch (e) {
      throw AppException(FailureKind.keyDecode, 'The private key could not be read: ${e.message}');
    } on Object catch (e) {
      throw AppException.from(e, action: 'Reading private key');
    }
  }

  /// [decode] on another isolate: unlocking an encrypted OpenSSH key runs
  /// bcrypt-pbkdf, which takes a third of a second or more and would
  /// otherwise freeze the window. The key pairs are plain data and come back
  /// whole; so do the [AppException]s that [decode] throws.
  static Future<List<SSHKeyPair>> decodeInBackground(String pem, {String? passphrase}) =>
      Isolate.run(() => decode(pem, passphrase: passphrase), debugName: 'Unlocking SSH key');

  /// Generates a new key pair off the UI isolate.
  static Future<GeneratedKey> generate(KeyAlgorithmChoice algorithm, {String comment = '', String? passphrase}) {
    return Isolate.run(() => _generateSync(algorithm, comment, passphrase));
  }

  static Future<GeneratedKey> _generateSync(KeyAlgorithmChoice algorithm, String comment, String? passphrase) async {
    final OpenSSHKeyPair pair = switch (algorithm) {
      KeyAlgorithmChoice.ed25519 => await _ed25519(comment),
      KeyAlgorithmChoice.ecdsa256 => _ecdsa('nistp256', pc.ECCurve_secp256r1(), comment),
      KeyAlgorithmChoice.ecdsa384 => _ecdsa('nistp384', pc.ECCurve_secp384r1(), comment),
      KeyAlgorithmChoice.rsa3072 => _rsa(3072, comment),
      KeyAlgorithmChoice.rsa4096 => _rsa(4096, comment),
    };
    final pem = pair.toPem(passphrase: (passphrase?.isEmpty ?? true) ? null : passphrase);
    final blob = pair.toPublicKey().encode();
    return GeneratedKey(
      privatePem: pem,
      info: PrivateKeyInfo(
        algorithm: SSHHostKey.getType(blob),
        publicKey: publicKeyLine(blob, comment: comment),
        fingerprint: fingerprintOfBlob(blob),
        encrypted: passphrase != null && passphrase.isNotEmpty,
        comment: comment,
      ),
    );
  }

  static Future<OpenSSHEd25519KeyPair> _ed25519(String comment) async {
    final algo = crypto.Ed25519();
    final kp = await algo.newKeyPair();
    final seed = Uint8List.fromList(await kp.extractPrivateKeyBytes());
    final pub = Uint8List.fromList((await kp.extractPublicKey()).bytes);
    // OpenSSH stores the 64-byte "private key" as seed || public key.
    return OpenSSHEd25519KeyPair(pub, Uint8List.fromList([...seed, ...pub]), comment);
  }

  static pc.SecureRandom _secureRandom() {
    final rnd = Random.secure();
    final seed = Uint8List.fromList(List.generate(32, (_) => rnd.nextInt(256)));
    return pc.FortunaRandom()..seed(pc.KeyParameter(seed));
  }

  static OpenSSHRsaKeyPair _rsa(int bits, String comment) {
    final gen = pc.RSAKeyGenerator()
      ..init(pc.ParametersWithRandom(pc.RSAKeyGeneratorParameters(BigInt.from(65537), bits, 64), _secureRandom()));
    final pair = gen.generateKeyPair();
    final priv = pair.privateKey;
    final p = priv.p!;
    final q = priv.q!;
    final iqmp = q.modInverse(p);
    return OpenSSHRsaKeyPair(priv.modulus!, priv.publicExponent!, priv.privateExponent!, iqmp, p, q, comment);
  }

  static OpenSSHEcdsaKeyPair _ecdsa(String curveId, pc.ECDomainParameters domain, String comment) {
    final gen = pc.ECKeyGenerator()
      ..init(pc.ParametersWithRandom(pc.ECKeyGeneratorParameters(domain), _secureRandom()));
    final pair = gen.generateKeyPair();
    final pub = pair.publicKey;
    final priv = pair.privateKey;
    final q = pub.Q!.getEncoded(false);
    return OpenSSHEcdsaKeyPair(curveId, q, priv.d!, comment);
  }
}
