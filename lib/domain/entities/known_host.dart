import 'package:collection/collection.dart';

enum KnownHostSource {
  user,
  imported;

  static KnownHostSource parse(String? v) =>
      KnownHostSource.values.firstWhereOrNull((e) => e.name == v) ?? KnownHostSource.user;
}

/// A trusted (or revoked) host key.
///
/// [hostPattern] uses OpenSSH known_hosts host syntax: a plain host name,
/// `[host]:port` for non-standard ports, a comma separated list, simple
/// `*`/`?` wildcards, or a hashed `|1|salt|hash` entry from an imported
/// known_hosts file.
class KnownHost {
  const KnownHost({
    required this.id,
    required this.hostPattern,
    required this.keyType,
    required this.fingerprint,
    this.publicKeyBase64,
    this.comment = '',
    this.source = KnownHostSource.user,
    this.revoked = false,
    required this.createdAt,
    this.lastSeenAt,
  });

  final String id;
  final String hostPattern;
  final String keyType;

  /// `SHA256:<base64>` fingerprint of the host key blob.
  final String fingerprint;

  /// Full key blob when known (imported entries); trust decisions made at
  /// connect time only have the fingerprint, which is what we compare.
  final String? publicKeyBase64;
  final String comment;
  final KnownHostSource source;

  /// `@revoked` marker: the key must never be accepted.
  final bool revoked;
  final DateTime createdAt;
  final DateTime? lastSeenAt;

  bool get isHashed => hostPattern.startsWith('|1|');

  KnownHost copyWith({DateTime? Function()? lastSeenAt, String? comment}) => KnownHost(
    id: id,
    hostPattern: hostPattern,
    keyType: keyType,
    fingerprint: fingerprint,
    publicKeyBase64: publicKeyBase64,
    comment: comment ?? this.comment,
    source: source,
    revoked: revoked,
    createdAt: createdAt,
    lastSeenAt: lastSeenAt != null ? lastSeenAt() : this.lastSeenAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'hostPattern': hostPattern,
    'keyType': keyType,
    'fingerprint': fingerprint,
    'publicKeyBase64': publicKeyBase64,
    'comment': comment,
    'source': source.name,
    'revoked': revoked,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  static KnownHost fromJson(Map<String, Object?> j) => KnownHost(
    id: j['id']! as String,
    hostPattern: j['hostPattern']! as String,
    keyType: j['keyType']! as String,
    fingerprint: j['fingerprint']! as String,
    publicKeyBase64: j['publicKeyBase64'] as String?,
    comment: (j['comment'] as String?) ?? '',
    source: KnownHostSource.parse(j['source'] as String?),
    revoked: (j['revoked'] as bool?) ?? false,
    createdAt: DateTime.tryParse((j['createdAt'] as String?) ?? '') ?? DateTime.now(),
  );
}
