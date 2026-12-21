import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logging/logging.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/configuration/app_identity.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/platform_info.dart';
import '../../domain/interfaces/secret_store.dart';
import 'secret_file_guard.dart';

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
  /// [fileGuard] protects the Windows plugin's file; by default it is used
  /// with the real plugin on Windows.
  SecureSecretStore({FlutterSecureStorage? storage, SecretFileGuard? fileGuard})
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
          ),
      // The Windows plugin keeps its file in the per-user data folder.
      _fileGuard =
          fileGuard ??
          (storage == null && PlatformInfo.isWindows ? SecretFileGuard(getApplicationSupportDirectory) : null);

  final FlutterSecureStorage _storage;
  final SecretFileGuard? _fileGuard;

  String _key(String key) => '${AppIdentity.secretNamespace}.$key';

  @override
  Future<void> write(String key, String value) =>
      _guard('store a secret', () => _storage.write(key: _key(key), value: value), changes: true);

  @override
  Future<String?> read(String key) => _guard('read a secret', () => _storage.read(key: _key(key)));

  @override
  Future<void> delete(String key) => _guard('delete a secret', () => _storage.delete(key: _key(key)), changes: true);

  /// Lists the app's names with the plugin's `readAll`, which also reads
  /// the values; they are dropped at once and never logged.
  @override
  Future<int> deleteByPrefix(String prefix) => _guard('delete secrets', () async {
    final full = _key(prefix);
    final names = (await _storage.readAll()).keys.where((k) => k.startsWith(full)).toList();
    for (final name in names) {
      await _storage.delete(key: name);
    }
    return names.length;
  }, changes: true);

  @override
  Future<SecretStoreStatus> probe() async {
    const probeKey = '__probe__';
    try {
      final token = DateTime.now().microsecondsSinceEpoch.toString();
      final back = await _files(() async {
        await _storage.write(key: _key(probeKey), value: token);
        final back = await _storage.read(key: _key(probeKey));
        await _storage.delete(key: _key(probeKey));
        return back;
      }, changes: true);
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
    } on AppException catch (e) {
      _log.warn('Credential store probe failed', error: e.message);
      return SecretStoreStatus(SecretStoreState.unavailable, detail: e.hint ?? e.message);
    } on Object catch (e) {
      // Only the type: the text of a JSON error holds the decrypted secrets.
      _log.warn('Credential store probe failed', context: {'error': e.runtimeType.toString()});
      return SecretStoreStatus(SecretStoreState.unavailable, detail: _explainOther());
    }
  }

  Future<T> _files<T>(Future<T> Function() body, {bool changes = false}) =>
      _fileGuard?.run(body, changes: changes) ?? body();

  Future<T> _guard<T>(String action, Future<T> Function() body, {bool changes = false}) async {
    try {
      return await _files(body, changes: changes);
    } on AppException {
      rethrow;
    } on PlatformException catch (e) {
      throw AppException(
        FailureKind.secureStorageUnavailable,
        'Could not $action in the ${PlatformInfo.credentialStoreName}.',
        hint: _explain(e),
        cause: e.code,
      );
    } on Object catch (e) {
      // The Windows plugin reports a file it cannot read with plain Dart
      // exceptions. Only the type is kept: a JSON error's text holds the
      // decrypted secrets.
      throw AppException(
        FailureKind.secureStorageUnavailable,
        'Could not $action in the ${PlatformInfo.credentialStoreName}.',
        hint: _explainOther(),
        cause: e.runtimeType.toString(),
      );
    }
  }

  static String _explainOther() {
    if (PlatformInfo.isWindows) {
      return 'Windows could not read the file that holds saved passwords and keys '
          '(${SecretFileGuard.fileName} in the app\'s data folder). The file and its copy '
          '(${SecretFileGuard.backupName}) were kept. Restart the app and try again. If Windows can never read them '
          '(for example after an administrator reset your Windows password), move both files out of the data folder '
          'to start again without saved secrets.';
    }
    return 'The credential store failed. Restart the app and try again.';
  }

  static String _explain(PlatformException e) {
    if (PlatformInfo.isLinux) {
      return 'No unlocked Secret Service keyring was found. Install and unlock GNOME Keyring '
          '(gnome-keyring), or turn on the Secret Service integration of KWallet or KeePassXC, then restart the app. '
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

/// Used when there is no credential store to talk to: Linux without a Secret
/// Service, where the plugin would abort the process at its first use.
///
/// Every operation fails as a broken store does. Nothing is kept anywhere,
/// and a read never answers "not there": the app lock would take that for a
/// lost passphrase and offer to turn itself off.
class UnavailableSecretStore implements SecretStore {
  const UnavailableSecretStore(this.detail);

  /// What is missing and how to fix it.
  final String detail;

  static const linuxDetail =
      'No system keyring was found, so passwords, keys and passphrases cannot be saved. Install and start '
      'GNOME Keyring, KWallet (with its Secret Service integration) or KeePassXC (with Secret Service integration '
      'turned on), then restart the app. Until then, type passwords when asked or use the SSH agent.';

  Never _fail(String action) => throw AppException(
    FailureKind.secureStorageUnavailable,
    'Could not $action: no system keyring is available.',
    hint: detail,
  );

  @override
  Future<String?> read(String key) async => _fail('read a secret');

  @override
  Future<void> write(String key, String value) async => _fail('store a secret');

  @override
  Future<void> delete(String key) async => _fail('delete a secret');

  @override
  Future<int> deleteByPrefix(String prefix) async => _fail('delete secrets');

  @override
  Future<SecretStoreStatus> probe() async => SecretStoreStatus(SecretStoreState.unavailable, detail: detail);
}

/// Runs a program and returns its result; [Process.run] in the app.
typedef ProcessRunner = Future<ProcessResult> Function(String executable, List<String> arguments);

/// Linux only: whether a Secret Service (GNOME Keyring, KWallet, KeePassXC)
/// is running on the session bus, or can be started by it.
///
/// Asked before the credential store is first used. When libsecret fails,
/// flutter_secure_storage_linux throws a C++ exception that the Flutter
/// engine's own unwinder cannot deliver to the plugin's handler, so the
/// process aborts instead of reporting an error.
///
/// Null when this cannot be told (neither `dbus-send` nor `gdbus` is
/// installed): the store is then used as before.
Future<bool?> linuxSecretServiceAvailable({ProcessRunner? run, Map<String, String>? environment}) async {
  run ??= Process.run;
  final env = environment ?? Platform.environment;
  // As the plugin decides: libsecret may use its file backend instead, when
  // told to or inside a Flatpak or Snap sandbox.
  final backend = env['SECRET_BACKEND'];
  if (backend == 'file') return true;
  final sandboxed =
      (env['SNAP_NAME'] ?? '').isNotEmpty || env.containsKey('FLATPAK_ID') || File('/.flatpak-info').existsSync();
  if (sandboxed && backend != 'service') return true;

  const name = 'org.freedesktop.secrets';
  final tools = <String, List<List<String>>>{
    'dbus-send': [
      for (final call in ['NameHasOwner', 'ListActivatableNames'])
        [
          '--session',
          '--print-reply',
          '--reply-timeout=3000',
          '--dest=org.freedesktop.DBus',
          '/org/freedesktop/DBus',
          'org.freedesktop.DBus.$call',
          if (call == 'NameHasOwner') 'string:$name',
        ],
    ],
    'gdbus': [
      for (final call in ['NameHasOwner', 'ListActivatableNames'])
        [
          'call',
          '--session',
          '--timeout=3',
          '--dest=org.freedesktop.DBus',
          '--object-path=/org/freedesktop/DBus',
          '--method=org.freedesktop.DBus.$call',
          if (call == 'NameHasOwner') name,
        ],
    ],
  };
  for (final MapEntry(key: tool, value: calls) in tools.entries) {
    try {
      final owner = await run(tool, calls[0]).timeout(const Duration(seconds: 10));
      // No session bus: libsecret cannot reach a keyring either.
      if (owner.exitCode != 0) return false;
      if (RegExp(r'\btrue\b').hasMatch('${owner.stdout}')) return true;
      final activatable = await run(tool, calls[1]).timeout(const Duration(seconds: 10));
      return activatable.exitCode == 0 && RegExp('[\'"]${RegExp.escape(name)}[\'"]').hasMatch('${activatable.stdout}');
    } on ProcessException {
      continue; // not installed
    } on TimeoutException {
      return null;
    }
  }
  return null;
}

/// Process-memory store used by tests, and by the app only for values that
/// must not outlive the session (e.g. a passphrase entered with "don't
/// remember"). Never persisted.
class MemorySecretStore implements SecretStore {
  final _values = <String, String>{};

  @override
  Future<void> delete(String key) async => _values.remove(key);

  @override
  Future<int> deleteByPrefix(String prefix) async {
    final names = _values.keys.where((k) => k.startsWith(prefix)).toList();
    names.forEach(_values.remove);
    return names.length;
  }

  @override
  Future<SecretStoreStatus> probe() async => const SecretStoreStatus(SecretStoreState.available);

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  /// Forgets every value.
  void clear() => _values.clear();

  Map<String, String> get debugValues => Map.unmodifiable(_values);
}
