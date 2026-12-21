import 'dart:typed_data';

/// One remembered command on one server, as stored: encrypted. Only the
/// command history repository, which holds the key, can read [sealed].
class SealedCommand {
  const SealedCommand({
    required this.id,
    required this.connectionId,
    required this.digest,
    required this.sealed,
    this.useCount = 1,
    required this.firstUsedAt,
    required this.lastUsedAt,
  });

  final int id;
  final String connectionId;

  /// Keyed HMAC of the command, to find repeats without decrypting.
  final String digest;

  /// The command encrypted with AES-256-GCM (nonce, ciphertext and tag).
  final Uint8List sealed;
  final int useCount;
  final DateTime firstUsedAt;
  final DateTime lastUsedAt;
}
