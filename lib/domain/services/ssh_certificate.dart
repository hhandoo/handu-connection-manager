import 'dart:convert';
import 'dart:typed_data';

import 'ssh_key_codec.dart';

/// Whether an OpenSSH certificate is for a user (logging in) or a host.
enum SshCertificateKind {
  user(1),
  host(2);

  const SshCertificateKind(this.code);
  final int code;
}

/// A certificate option: a critical option (`force-command`,
/// `source-address`) or an extension (`permit-pty`, ...). [value] is empty
/// for options that carry none.
class SshCertificateOption {
  const SshCertificateOption(this.name, this.value);
  final String name;
  final String value;

  @override
  bool operator ==(Object other) => other is SshCertificateOption && other.name == name && other.value == value;

  @override
  int get hashCode => Object.hash(name, value);

  @override
  String toString() => value.isEmpty ? name : '$name=$value';
}

/// An OpenSSH certificate (PROTOCOL.certkeys), read but not verified: the
/// server checks the CA's signature, the app trusts nothing by itself.
///
/// Public data only. The [keyId] is often an e-mail address: show it, but do
/// not log it (log [serial] and [caFingerprint] instead).
class SshCertificate {
  const SshCertificate._({
    required this.type,
    required this.blob,
    required this.publicKeyBlob,
    required this.serial,
    required this.kind,
    required this.keyId,
    required this.principals,
    required this.validAfter,
    required this.validBefore,
    required this.criticalOptions,
    required this.extensions,
    required this.caKeyBlob,
    this.comment = '',
  });

  /// The largest certificate read. Real ones are well under 4 KB (an RSA-8192
  /// CA signing an RSA-8192 key is about 2.5 KB).
  static const maxBytes = 16 * 1024;

  /// Certificate type to the plain key type it certifies.
  static const _baseTypes = {
    'ssh-rsa-cert-v01@openssh.com': 'ssh-rsa',
    'ssh-dss-cert-v01@openssh.com': 'ssh-dss',
    'ssh-ed25519-cert-v01@openssh.com': 'ssh-ed25519',
    'ecdsa-sha2-nistp256-cert-v01@openssh.com': 'ecdsa-sha2-nistp256',
    'ecdsa-sha2-nistp384-cert-v01@openssh.com': 'ecdsa-sha2-nistp384',
    'ecdsa-sha2-nistp521-cert-v01@openssh.com': 'ecdsa-sha2-nistp521',
    'sk-ssh-ed25519-cert-v01@openssh.com': 'sk-ssh-ed25519@openssh.com',
    'sk-ecdsa-sha2-nistp256-cert-v01@openssh.com': 'sk-ecdsa-sha2-nistp256@openssh.com',
  };

  /// Whether [type] names a certificate this parser reads.
  static bool isCertificateType(String type) => _baseTypes.containsKey(type);

  /// The plain key type a certificate of [type] certifies, or null.
  static String? baseTypeOf(String type) => _baseTypes[type];

  /// The certificate type, e.g. `ssh-ed25519-cert-v01@openssh.com`.
  final String type;

  /// The whole certificate as sent to the server.
  final Uint8List blob;

  /// The certified public key, as a plain public key blob (`ssh-ed25519 ...`).
  final Uint8List publicKeyBlob;
  final int serial;
  final SshCertificateKind kind;
  final String keyId;

  /// Empty means any principal (rarely accepted by servers for users).
  final List<String> principals;

  /// Null: valid from the beginning of time.
  final DateTime? validAfter;

  /// Null: never expires.
  final DateTime? validBefore;
  final List<SshCertificateOption> criticalOptions;
  final List<SshCertificateOption> extensions;

  /// The signing CA's public key blob.
  final Uint8List caKeyBlob;

  /// The comment after the base64 text of a certificate line, if any.
  final String comment;

  /// The plain key type, e.g. `ssh-ed25519`.
  String get keyType => _baseTypes[type]!;

  /// `SHA256:` fingerprint of the certified key: equal to the fingerprint of
  /// the private key the certificate belongs to.
  String get publicKeyFingerprint => SshKeyCodec.fingerprintOfBlob(publicKeyBlob);

  /// `SHA256:` fingerprint of the CA key.
  String get caFingerprint => SshKeyCodec.fingerprintOfBlob(caKeyBlob);

  bool get isRsa => keyType == 'ssh-rsa';

  bool get isSecurityKey => keyType.startsWith('sk-');

  /// The algorithm to log in with. An RSA certificate is signed with
  /// SHA-2 ([rsaSignature] is `rsa-sha2-256` or `rsa-sha2-512`), never with
  /// SHA-1, which OpenSSH 8.8 and later refuse; other types use their own
  /// name.
  String loginAlgorithm({String rsaSignature = 'rsa-sha2-256'}) {
    if (!isRsa) return type;
    if (rsaSignature != 'rsa-sha2-256' && rsaSignature != 'rsa-sha2-512') {
      throw ArgumentError.value(rsaSignature, 'rsaSignature', 'must be rsa-sha2-256 or rsa-sha2-512');
    }
    return '$rsaSignature-cert-v01@openssh.com';
  }

  /// Whether the certificate may be used at [now] (by the local clock, which
  /// is what the server compares with too, give or take its own skew).
  bool isValidAt(DateTime now) =>
      (validAfter == null || !now.isBefore(validAfter!)) && (validBefore == null || now.isBefore(validBefore!));

  bool isExpiredAt(DateTime now) => validBefore != null && !now.isBefore(validBefore!);

  bool isNotYetValidAt(DateTime now) => validAfter != null && now.isBefore(validAfter!);

  /// Reads one certificate line (`<type> <base64> [comment]`), as in a
  /// `-cert.pub` file. Throws [FormatException] for anything else, for host
  /// certificates unless [allowHost], and for oversized input.
  static SshCertificate parse(String text, {bool allowHost = false}) {
    final trimmed = text.trim();
    if (trimmed.length > maxBytes * 2) throw const FormatException('The certificate is too large.');
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length < 2) throw const FormatException('This is not an OpenSSH certificate line.');
    final Uint8List blob;
    try {
      blob = base64.decode(parts[1]);
    } on FormatException {
      throw const FormatException('The certificate is not valid base64.');
    }
    final cert = parseBlob(blob, allowHost: allowHost, comment: parts.skip(2).join(' '));
    if (parts[0] != cert.type) {
      throw const FormatException('The certificate type does not match its contents.');
    }
    return cert;
  }

  /// Reads a certificate blob (the base64-decoded middle of a line).
  static SshCertificate parseBlob(Uint8List blob, {bool allowHost = false, String comment = ''}) {
    if (blob.length > maxBytes) throw const FormatException('The certificate is too large.');
    try {
      final r = _Reader(blob);
      final type = r.text();
      final base = _baseTypes[type];
      if (base == null) throw FormatException('"$type" is not a supported certificate type.');
      r.bytes(); // nonce
      final key = BytesBuilder()..add(_string(utf8.encode(base)));
      switch (base) {
        case 'ssh-rsa':
          // The certificate carries e before n, as the public key does.
          key
            ..add(_string(r.bytes()))
            ..add(_string(r.bytes()));
        case 'ssh-dss':
          for (var i = 0; i < 4; i++) {
            key.add(_string(r.bytes()));
          }
        case 'ssh-ed25519':
          key.add(_string(r.bytes()));
        case 'sk-ssh-ed25519@openssh.com':
          key
            ..add(_string(r.bytes()))
            ..add(_string(r.bytes())); // application
        case 'sk-ecdsa-sha2-nistp256@openssh.com':
          key
            ..add(_string(r.bytes())) // curve
            ..add(_string(r.bytes())) // point
            ..add(_string(r.bytes())); // application
        default: // ecdsa-sha2-*
          key
            ..add(_string(r.bytes()))
            ..add(_string(r.bytes()));
      }
      final serial = r.uint64();
      final kindCode = r.uint32();
      final kind = SshCertificateKind.values.where((k) => k.code == kindCode).firstOrNull;
      if (kind == null) throw FormatException('Unknown certificate kind $kindCode.');
      if (kind == SshCertificateKind.host && !allowHost) {
        throw const FormatException('This is a host certificate. A user certificate is needed to log in.');
      }
      final keyId = r.text();
      final principals = _Reader(r.bytes()).allStrings();
      final validAfter = r.time();
      final validBefore = r.time();
      final critical = _options(r.bytes());
      final extensions = _options(r.bytes());
      r.bytes(); // reserved
      final caKey = r.bytes();
      r.bytes(); // signature
      if (!r.atEnd) throw const FormatException('The certificate has trailing data.');
      return SshCertificate._(
        type: type,
        blob: Uint8List.fromList(blob),
        publicKeyBlob: key.toBytes(),
        serial: serial,
        kind: kind,
        keyId: keyId,
        principals: principals,
        validAfter: validAfter,
        validBefore: validBefore,
        criticalOptions: critical,
        extensions: extensions,
        caKeyBlob: caKey,
        comment: comment,
      );
    } on RangeError {
      throw const FormatException('The certificate is truncated.');
    }
  }

  /// Name/value pairs; a value is itself an SSH string inside the data.
  static List<SshCertificateOption> _options(Uint8List data) {
    final r = _Reader(data);
    final out = <SshCertificateOption>[];
    while (!r.atEnd) {
      final name = r.text();
      final raw = r.bytes();
      final value = raw.isEmpty ? '' : _Reader(raw).text();
      out.add(SshCertificateOption(name, value));
    }
    return out;
  }

  static Uint8List _string(List<int> v) {
    final b = BytesBuilder()
      ..add((ByteData(4)..setUint32(0, v.length)).buffer.asUint8List())
      ..add(v);
    return b.toBytes();
  }
}

class _Reader {
  _Reader(this._data);
  final Uint8List _data;
  int _offset = 0;

  bool get atEnd => _offset == _data.length;

  int uint32() {
    if (_offset + 4 > _data.length) throw RangeError('truncated');
    final v = ByteData.sublistView(_data, _offset, _offset + 4).getUint32(0);
    _offset += 4;
    return v;
  }

  /// Unsigned 64-bit, read as two halves (Dart ints are signed).
  int uint64() {
    final hi = uint32();
    final lo = uint32();
    return hi * 0x100000000 + lo;
  }

  /// Seconds since the epoch; 0 and all-ones (the "forever" marker), or any
  /// value past year 9999, read as null.
  DateTime? time() {
    final hi = uint32();
    final lo = uint32();
    if (hi == 0 && lo == 0) return null;
    // Above 2^40 seconds is beyond year 36000: "forever" in practice.
    if (hi >= 0x100) return null;
    final seconds = hi * 0x100000000 + lo;
    if (seconds > 253402300799) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }

  Uint8List bytes() {
    final len = uint32();
    if (_offset + len > _data.length) throw RangeError('truncated');
    final v = Uint8List.sublistView(_data, _offset, _offset + len);
    _offset += len;
    return Uint8List.fromList(v);
  }

  String text() => utf8.decode(bytes(), allowMalformed: true);

  List<String> allStrings() => [for (; !atEnd;) text()];
}
