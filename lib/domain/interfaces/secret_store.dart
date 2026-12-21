/// Availability of the OS credential store.
enum SecretStoreState {
  /// Reads and writes work.
  available,

  /// The store exists but rejected access (locked keyring, denied prompt).
  locked,

  /// No credential store is reachable (e.g. Linux without a Secret Service
  /// provider such as GNOME Keyring or KWallet).
  unavailable,
}

class SecretStoreStatus {
  const SecretStoreStatus(this.state, {this.detail});
  final SecretStoreState state;
  final String? detail;

  bool get isAvailable => state == SecretStoreState.available;
}

/// Storage for secret material (passwords, private keys, passphrases).
///
/// Implementations must never fall back to plaintext persistence. When the
/// platform store is unavailable, writes fail with an `AppException` of kind
/// `secureStorageUnavailable` and the UI explains how to fix it.
abstract interface class SecretStore {
  Future<void> write(String key, String value);
  Future<String?> read(String key);
  Future<void> delete(String key);

  /// Deletes every secret whose name starts with [prefix] and returns how
  /// many went. Used to remove all the secrets of a deleted record, so the
  /// prefix must end in a separator (`connection.<id>.`).
  Future<int> deleteByPrefix(String prefix);

  /// Verifies the store with a write/read/delete round trip.
  Future<SecretStoreStatus> probe();
}
