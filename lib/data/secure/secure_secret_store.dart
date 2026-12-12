import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logging/logging.dart';

import '../../app/configuration/app_identity.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/platform_info.dart';
import '../../domain/interfaces/secret_store.dart';

final _log = Logger('secrets');

/// [SecretStore] backed by the OS credential store via
/// flutter_secure_storage:
///
/// * macOS: the login Keychain.
/// * Windows: values encrypted with DPAPI (user-bound) by the plugin.
/// * Linux: Secret Service API through libsecret (GNOME Keyring, KWallet
///   with its Secret Service bridge, KeePassXC, ...).
/// * Android: values encrypted with AES-GCM; the key is wrapped by a key
///   that lives in the Android Keystore and cannot be exported.
///
/// Never falls back to plaintext. If the platform store fails, the error is
/// surfaced as [FailureKind.secureStorageUnavailable].
class SecureSecretStore implements SecretStore {
  SecureSecretStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            // The plugin's default wipes every secret when one cannot be
            // decrypted. Report the failure instead of losing passwords.
            aOptions: AndroidOptions(resetOnError: false),
            mOptions: MacOsOptions(
              accountName: AppIdentity.secretNamespace,
              // The login keychain works without a provisioning profile; the
              // data-protection keychain needs a signed keychain-access-group.
              usesDataProtectionKeychain: false,
            ),
          );

  final FlutterSecureStorage _storage;

  String _key(String key) => '${AppIdentity.secretNamespace}.$key';

  @override
  Future<void> write(String key, String value) =>
      _guard('store a secret', () => _storage.write(key: _key(key), value: value));

  @override
  Future<String?> read(String key) => _guard('read a secret', () => _storage.read(key: _key(key)));

  @override
  Future<void> delete(String key) => _guard('delete a secret', () => _storage.delete(key: _key(key)));

  @override
  Future<SecretStoreStatus> probe() async {
    const probeKey = '__probe__';
    try {
      final token = DateTime.now().microsecondsSinceEpoch.toString();
      await _storage.write(key: _key(probeKey), value: token);
      final back = await _storage.read(key: _key(probeKey));
      await _storage.delete(key: _key(probeKey));
      if (back != token) {
        return const SecretStoreStatus(
          SecretStoreState.locked,
          detail: 'The credential store returned unexpected data.',
        );
      }
      return const SecretStoreStatus(SecretStoreState.available);
    } on PlatformException catch (e) {
      _log.warn('Credential store probe failed', context: {'code': e.code});
      final text = '${e.code} ${e.message ?? ''}'.toLowerCase();
      final locked = text.contains('locked') || text.contains('denied') || text.contains('cancel');
      return SecretStoreStatus(locked ? SecretStoreState.locked : SecretStoreState.unavailable, detail: _explain(e));
    } on MissingPluginException {
      return const SecretStoreStatus(SecretStoreState.unavailable, detail: 'Secure storage plugin is not available.');
    }
  }

  Future<T> _guard<T>(String action, Future<T> Function() body) async {
    try {
      return await body();
    } on PlatformException catch (e) {
      throw AppException(
        FailureKind.secureStorageUnavailable,
        'Could not $action in the ${PlatformInfo.credentialStoreName}.',
        hint: _explain(e),
        cause: e.code,
      );
    }
  }

  static String _explain(PlatformException e) {
    if (PlatformInfo.isLinux) {
      return 'No unlocked Secret Service keyring was found. Install and unlock GNOME Keyring '
          '(gnome-keyring) or enable KWallet\'s Secret Service integration, then restart the app. '
          'Details: ${e.code}';
    }
    if (PlatformInfo.isMacOS) {
      return 'The Keychain refused access. Unlock your login keychain and try again. Details: ${e.code}';
    }
    if (PlatformInfo.isAndroid) {
      return 'Android could not open its key store. Restart the phone and try again. If it keeps failing, '
          'clear the app\'s storage in Android settings; saved passwords and keys are then removed. Details: ${e.code}';
    }
    return 'The system credential store reported: ${e.code}';
  }
}

/// Process-memory store used by tests, and by the app only for values that
/// must not outlive the session (e.g. a passphrase entered with "don't
/// remember"). Never persisted.
class MemorySecretStore implements SecretStore {
  final _values = <String, String>{};

  @override
  Future<void> delete(String key) async => _values.remove(key);

  @override
  Future<SecretStoreStatus> probe() async => const SecretStoreStatus(SecretStoreState.available);

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  Map<String, String> get debugValues => Map.unmodifiable(_values);
}
