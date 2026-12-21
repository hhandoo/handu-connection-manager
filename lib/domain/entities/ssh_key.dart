import 'package:collection/collection.dart';

enum SshKeySource {
  imported('imported', 'imported'),
  generated('generated', 'generated'),

  /// A FIDO2 security key (`sk-*`): only the public part and the key
  /// handle's file are known; signing happens in the SSH agent.
  securityKey('security_key', 'security key');

  const SshKeySource(this.value, this.label);

  /// Stored in the database and in exports: never change one.
  final String value;
  final String label;

  /// Unknown values (from a newer version) read as [imported].
  static SshKeySource parse(String? v) =>
      SshKeySource.values.firstWhereOrNull((e) => e.value == v) ?? SshKeySource.imported;
}

/// Metadata for an SSH identity. The public key is not secret and is kept
/// in the database so it can be shown and copied without unlocking the
/// keyring; the private key (and optionally its passphrase) are stored in
/// the OS credential store.
class SshKeyMetadata {
  const SshKeyMetadata({
    required this.id,
    required this.label,
    required this.algorithm,
    required this.publicKey,
    required this.fingerprint,
    this.comment = '',
    required this.encrypted,
    required this.privateKeyRef,
    this.passphraseRef,
    this.source = SshKeySource.imported,
    required this.createdAt,
    required this.updatedAt,
    this.lastUsedAt,
    this.certificate,
    this.certificatePath,
  });

  final String id;
  final String label;

  /// e.g. `ssh-ed25519`, `ssh-rsa`, `ecdsa-sha2-nistp256`.
  final String algorithm;

  /// OpenSSH single-line public key (`ssh-ed25519 AAAA... comment`).
  final String publicKey;

  /// `SHA256:...` fingerprint, as printed by `ssh-keygen -l`.
  final String fingerprint;
  final String comment;

  /// Whether the private key is passphrase-protected.
  final bool encrypted;
  final String privateKeyRef;

  /// Set when the user chose to remember the passphrase.
  final String? passphraseRef;
  final SshKeySource source;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastUsedAt;

  /// An OpenSSH user certificate for this key, as one line
  /// (`ssh-ed25519-cert-v01@openssh.com AAAA... comment`). Public data.
  final String? certificate;

  /// A certificate file read again at every connection, for short-lived
  /// certificates that are renewed outside the app. Used when set, instead
  /// of [certificate].
  final String? certificatePath;

  bool get hasCertificate => certificate != null || certificatePath != null;

  SshKeyMetadata copyWith({
    String? label,
    String? Function()? passphraseRef,
    DateTime? updatedAt,
    DateTime? Function()? lastUsedAt,
    String? Function()? certificate,
    String? Function()? certificatePath,
  }) => SshKeyMetadata(
    id: id,
    label: label ?? this.label,
    algorithm: algorithm,
    publicKey: publicKey,
    fingerprint: fingerprint,
    comment: comment,
    encrypted: encrypted,
    privateKeyRef: privateKeyRef,
    passphraseRef: passphraseRef != null ? passphraseRef() : this.passphraseRef,
    source: source,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastUsedAt: lastUsedAt != null ? lastUsedAt() : this.lastUsedAt,
    certificate: certificate != null ? certificate() : this.certificate,
    certificatePath: certificatePath != null ? certificatePath() : this.certificatePath,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'algorithm': algorithm,
    'publicKey': publicKey,
    'fingerprint': fingerprint,
    'comment': comment,
    'encrypted': encrypted,
    'source': source.value,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'certificate': certificate,
    'certificatePath': certificatePath,
  };
}
