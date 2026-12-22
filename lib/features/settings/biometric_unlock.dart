import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:logging/logging.dart';

import '../../app/configuration/app_identity.dart';
import '../../app/providers.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/android_bridge.dart';
import '../../core/platform/capabilities.dart';
import '../../core/platform/macos_bridge.dart';
import '../../domain/entities/entities.dart';
import '../credentials/credential_vault.dart';
import 'app_lock.dart';
import 'confirm_owner.dart';

final _log = Logger('biometric_unlock');

/// How a biometric check ended.
enum BiometricOutcome {
  /// The system matched a fingerprint, face or Windows Hello.
  success,

  /// The system did not match; the prompt may allow another try.
  failed,

  /// The user (or the system, for example when the app went to the
  /// background) closed the prompt.
  cancelled,

  /// Too many failed tries; the system refuses for a while.
  lockedOut,

  /// No sensor or Windows Hello now, or the system cannot show a prompt.
  unavailable,

  /// Nothing is enrolled.
  notEnrolled,

  /// The fingerprints or faces enrolled on this device changed since
  /// biometric unlock was turned on, so it was turned off.
  changed,

  /// Biometric unlock is off, or the passphrase was not typed yet since the
  /// app started.
  notReady,

  /// Another biometric prompt is open.
  busy,

  /// Anything else that went wrong.
  error,
}

/// Whether this device could show a biometric prompt.
enum BiometricAvailability {
  available,

  /// The operating system has no prompt the app can use (Linux).
  unsupported,

  /// No sensor, camera or Windows Hello.
  noHardware,

  /// A sensor, but no fingerprint or face enrolled.
  notEnrolled,
}

/// The seam between the app and the operating system's biometric prompt.
/// The system does the match; the app only learns yes or no.
abstract class BiometricAuthenticator {
  Future<BiometricAvailability> availability();

  /// Shows the system prompt with [reason]. [allowDeviceCredential] lets the
  /// device PIN, pattern or password stand in for a fingerprint or face
  /// where the system can refuse it (Android and macOS). Windows Hello
  /// always accepts its PIN.
  Future<BiometricOutcome> authenticate({required String reason, required bool allowDeviceCredential});

  /// An opaque token for the set of enrolled fingerprints or faces, which
  /// changes when one is added or removed; null when this cannot be told
  /// now (Windows, or no sensor at the moment). [reset] starts over, when
  /// biometric unlock is turned on.
  Future<String?> enrollmentState({bool reset = false});

  /// Closes an open prompt, where the system allows it.
  Future<void> cancel();
}

/// [BiometricAuthenticator] backed by local_auth: BiometricPrompt on
/// Android, LocalAuthentication on macOS, Windows Hello on Windows.
class LocalAuthAuthenticator implements BiometricAuthenticator {
  LocalAuthAuthenticator({HostOs? os, LocalAuthentication? auth})
    : _os = os ?? HostOs.current,
      _auth = auth ?? LocalAuthentication();

  final HostOs _os;
  final LocalAuthentication _auth;

  @override
  Future<BiometricAvailability> availability() async {
    if (_os == HostOs.linux) return BiometricAvailability.unsupported;
    try {
      if (!await _auth.isDeviceSupported()) return BiometricAvailability.noHardware;
      // Windows Hello answers only "supported or not".
      if (_os == HostOs.windows) return BiometricAvailability.available;
      if (!await _auth.canCheckBiometrics) return BiometricAvailability.noHardware;
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isEmpty ? BiometricAvailability.notEnrolled : BiometricAvailability.available;
    } on Object catch (e) {
      _log.warn('Could not ask the system about biometrics', error: e);
      return BiometricAvailability.noHardware;
    }
  }

  @override
  Future<BiometricOutcome> authenticate({required String reason, required bool allowDeviceCredential}) async {
    if (_os == HostOs.linux) return BiometricOutcome.unavailable;
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        // local_auth_windows throws on biometricOnly: Windows Hello always
        // offers its PIN, which the capability detail says.
        biometricOnly: _os != HostOs.windows && !allowDeviceCredential,
      );
      return ok ? BiometricOutcome.success : BiometricOutcome.failed;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback => BiometricOutcome.cancelled,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout => BiometricOutcome.lockedOut,
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noCredentialsSet => BiometricOutcome.notEnrolled,
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
        LocalAuthExceptionCode.uiUnavailable => BiometricOutcome.unavailable,
        LocalAuthExceptionCode.authInProgress => BiometricOutcome.busy,
        _ => BiometricOutcome.error,
      };
    } on MissingPluginException {
      return BiometricOutcome.unavailable;
    } on Object catch (e) {
      _log.warn('Biometric prompt failed', error: e);
      return BiometricOutcome.error;
    }
  }

  @override
  Future<String?> enrollmentState({bool reset = false}) async => switch (_os) {
    HostOs.android => AndroidBridge.biometricCanary(reset: reset),
    HostOs.macos => MacosBridge.biometricDomainState(),
    HostOs.windows || HostOs.linux => null,
  };

  @override
  Future<void> cancel() async {
    try {
      await _auth.stopAuthentication();
    } on Object catch (_) {
      // Not every system can close its prompt.
    }
  }
}

/// The system whose prompt is used; follows the capability registry, so
/// tests can pick one.
final biometricOsProvider = Provider<HostOs>((ref) => ref.watch(capabilityRegistryProvider).os);

final biometricAuthenticatorProvider = Provider<BiometricAuthenticator>(
  (ref) => LocalAuthAuthenticator(os: ref.watch(biometricOsProvider)),
);

/// Whether a prompt could be shown now; asked again when Settings opens.
final biometricAvailabilityProvider = FutureProvider.autoDispose<BiometricAvailability>((ref) async {
  final status = ref.watch(capabilityRegistryProvider).status(Capability.biometricUnlock);
  if (!status.usable) return BiometricAvailability.unsupported;
  return ref.watch(biometricAuthenticatorProvider).availability();
});

/// What the system prompt is called here, for buttons and settings.
String biometricLabel(HostOs os) => switch (os) {
  HostOs.macos => 'Touch ID',
  HostOs.windows => 'Windows Hello',
  HostOs.android || HostOs.linux => 'fingerprint or face',
};

/// What the record at [CredentialVault.appLockBiometricRef] holds once it is
/// unwrapped with the app passphrase. Kept in memory only, never written.
class UnwrappedBiometricKey {
  const UnwrappedBiometricKey({required this.raw, required this.enrollment, required this.deviceCredential});

  /// The stored record this came from, to notice it being replaced.
  final String raw;

  /// [BiometricAuthenticator.enrollmentState] when it was turned on.
  final String? enrollment;

  /// Whether the device PIN or password was allowed with the passphrase.
  final bool deviceCredential;
}

/// The wrapped key in the credential store: a random key and the settings
/// that loosen the prompt, sealed with AES-256-GCM under a key derived from
/// the app passphrase (Argon2id). Only the passphrase opens it, so the
/// record cannot be made or changed without it, and biometrics cannot stand
/// in for the passphrase before it was typed once since the app started.
class BiometricKeyWrap {
  const BiometricKeyWrap._();

  static const _version = 1;

  static Future<String> seal({
    required String passphrase,
    required String? enrollment,
    required bool deviceCredential,
  }) async {
    final random = Random.secure();
    List<int> bytes(int n) => List<int>.generate(n, (_) => random.nextInt(256));
    final salt = bytes(16);
    final kek = await AppLockVault.deriveKey(passphrase, salt);
    final payload = jsonEncode({
      'key': base64.encode(bytes(32)),
      'enrollment': enrollment,
      'deviceCredential': deviceCredential,
    });
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(payload),
      secretKey: SecretKey(kek),
      nonce: bytes(12),
      aad: utf8.encode(CredentialVault.appLockBiometricRef),
    );
    return jsonEncode({
      'v': _version,
      'salt': base64.encode(salt),
      'nonce': base64.encode(box.nonce),
      'data': base64.encode(box.cipherText),
      'mac': base64.encode(box.mac.bytes),
    });
  }

  /// Null when [passphrase] does not open [raw] or [raw] is damaged.
  static Future<UnwrappedBiometricKey?> open(String raw, String passphrase) async {
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      if (json['v'] != _version) return null;
      final kek = await AppLockVault.deriveKey(passphrase, base64.decode(json['salt']! as String));
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(
          base64.decode(json['data']! as String),
          nonce: base64.decode(json['nonce']! as String),
          mac: Mac(base64.decode(json['mac']! as String)),
        ),
        secretKey: SecretKey(kek),
        aad: utf8.encode(CredentialVault.appLockBiometricRef),
      );
      final payload = jsonDecode(utf8.decode(clear)) as Map<String, Object?>;
      if ((payload['key'] as String?)?.isNotEmpty != true) return null;
      return UnwrappedBiometricKey(
        raw: raw,
        enrollment: payload['enrollment'] as String?,
        deviceCredential: payload['deviceCredential'] == true,
      );
    } on Object {
      return null;
    }
  }
}

class BiometricUnlockState {
  const BiometricUnlockState({this.armed = false, this.notice});

  /// The passphrase was typed since the app started and opened the wrapped
  /// key: biometrics may unlock from now on, until the app quits.
  final bool armed;

  /// Why biometric unlock was turned off by itself, for Settings.
  final String? notice;
}

/// Biometric unlock of the app lock.
///
/// On only while the setting is on *and* the wrapped key is in the
/// credential store; either alone does nothing. At every app start the
/// passphrase must be typed once ([arm]); only then can a fingerprint, face
/// or Windows Hello open later locks or confirm the owner.
class BiometricUnlockController extends Notifier<BiometricUnlockState> {
  UnwrappedBiometricKey? _key;
  Future<BiometricOutcome>? _pending;

  @override
  BiometricUnlockState build() {
    unawaited(Future<void>.microtask(_reconcile));
    return const BiometricUnlockState();
  }

  AppSettings get _settings => ref.read(settingsProvider);

  /// Brings the setting and the stored record back in line at startup: a
  /// setting without its record (an edited or restored database) is turned
  /// off, and a record whose setting is off is deleted.
  Future<void> _reconcile() async {
    final String? raw;
    try {
      raw = await ref.read(secretStoreProvider).read(CredentialVault.appLockBiometricRef);
    } on Object catch (e) {
      _log.warn('Could not read the biometric unlock record', error: e);
      return;
    }
    if (!ref.mounted) return;
    final on = _settings.appLockEnabled && _settings.appLockBiometric;
    if (on && raw == null) {
      await _setSetting(false);
    } else if (!on && raw != null) {
      await _deleteRecord();
      if (_settings.appLockBiometric) await _setSetting(false);
    }
  }

  /// Called with the passphrase that just opened the lock: opens the wrapped
  /// key, so biometrics can unlock later locks. A record the passphrase does
  /// not open (made with an older passphrase, or damaged) is deleted.
  Future<void> arm(String passphrase) async {
    if (_key != null || !_settings.appLockEnabled || !_settings.appLockBiometric) return;
    final String? raw;
    try {
      raw = await ref.read(secretStoreProvider).read(CredentialVault.appLockBiometricRef);
    } on Object catch (e) {
      _log.warn('Could not read the biometric unlock record', error: e);
      return;
    }
    if (!ref.mounted) return;
    if (raw == null) return _turnOff();
    final opened = await BiometricKeyWrap.open(raw, passphrase);
    if (!ref.mounted) return;
    if (opened == null) {
      _log.warn('The biometric unlock record does not match the passphrase; turning biometric unlock off');
      return _turnOff();
    }
    // Turned off while the key was being opened.
    if (!_settings.appLockBiometric) return;
    _key = opened;
    state = BiometricUnlockState(armed: true, notice: state.notice);
  }

  /// Turns biometric unlock on: needs the app passphrase and one successful
  /// biometric check. Writes nothing unless both pass. Returns the outcome
  /// of the check; throws on a wrong passphrase or an unusable device.
  Future<BiometricOutcome> enable(String passphrase) async {
    if (!_settings.appLockEnabled) {
      throw AppException(FailureKind.validation, 'Set an app passphrase first.');
    }
    if (!await ref.read(appLockVaultProvider).verify(passphrase)) {
      throw AppException(FailureKind.validation, 'Incorrect passphrase.');
    }
    final auth = ref.read(biometricAuthenticatorProvider);
    final availability = await auth.availability();
    if (availability != BiometricAvailability.available) {
      throw AppException(FailureKind.notAllowed, availabilityText(availability, ref.read(biometricOsProvider)));
    }
    if (_pending != null) return BiometricOutcome.busy;
    final outcome = await _prompt(
      () => auth.authenticate(
        reason: 'Turn on unlocking ${AppIdentity.name} with ${biometricLabel(ref.read(biometricOsProvider))}',
        allowDeviceCredential: false,
      ),
    );
    if (outcome != BiometricOutcome.success) return outcome;
    String? enrollment;
    try {
      enrollment = await auth.enrollmentState(reset: true);
    } on Object catch (e) {
      _log.warn('Could not read the biometric enrolment state', error: e);
    }
    // Android and macOS can tell when a fingerprint or face is added; without
    // that check it is not turned on there. Windows cannot tell at all.
    if (enrollment == null && ref.read(biometricOsProvider) != HostOs.windows) return BiometricOutcome.unavailable;
    final raw = await BiometricKeyWrap.seal(passphrase: passphrase, enrollment: enrollment, deviceCredential: false);
    await ref.read(secretStoreProvider).write(CredentialVault.appLockBiometricRef, raw);
    _key = UnwrappedBiometricKey(raw: raw, enrollment: enrollment, deviceCredential: false);
    await ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(appLockBiometric: true, appLockBiometricDeviceCredential: false));
    state = const BiometricUnlockState(armed: true);
    await _record('biometric_unlock_on', 'Turned on biometric unlock of the app lock');
    return BiometricOutcome.success;
  }

  /// Turns biometric unlock off and deletes the wrapped key. Needs nothing:
  /// it only makes the app stricter.
  Future<void> disable() async {
    final wasOn = _settings.appLockBiometric;
    _key = null;
    state = const BiometricUnlockState();
    if (wasOn) await _setSetting(false);
    await _deleteRecord();
    if (wasOn) await _record('biometric_unlock_off', 'Turned off biometric unlock of the app lock');
  }

  /// Lets the device PIN, pattern or password stand in for a fingerprint or
  /// face (Android and macOS). Allowing it needs the passphrase, which seals
  /// the choice into the wrapped key, so editing the database alone cannot
  /// loosen the prompt. Refusing it needs nothing.
  Future<void> setDeviceCredential(bool allow, {String? passphrase}) async {
    if (!allow) {
      await ref.read(settingsProvider.notifier).update((s) => s.copyWith(appLockBiometricDeviceCredential: false));
      return;
    }
    final key = _key;
    if (key == null || !_settings.appLockBiometric) {
      throw AppException(FailureKind.validation, 'Turn on biometric unlock first.');
    }
    if (passphrase == null || !await ref.read(appLockVaultProvider).verify(passphrase)) {
      throw AppException(FailureKind.validation, 'Incorrect passphrase.');
    }
    final raw = await BiometricKeyWrap.seal(passphrase: passphrase, enrollment: key.enrollment, deviceCredential: true);
    await ref.read(secretStoreProvider).write(CredentialVault.appLockBiometricRef, raw);
    _key = UnwrappedBiometricKey(raw: raw, enrollment: key.enrollment, deviceCredential: true);
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(appLockBiometricDeviceCredential: true));
  }

  /// Asks for a fingerprint, face or Windows Hello with [reason]. Only
  /// [BiometricOutcome.success] means the owner is here; anything else
  /// means asking for the passphrase.
  Future<BiometricOutcome> authenticate(String reason) async {
    final key = _key;
    if (key == null || !_settings.appLockEnabled || !_settings.appLockBiometric) return BiometricOutcome.notReady;
    if (_pending != null) return BiometricOutcome.busy;
    return _prompt(() async {
      // The record is the authoritative "on": gone or replaced means off
      // until the passphrase is typed again.
      final String? raw;
      try {
        raw = await ref.read(secretStoreProvider).read(CredentialVault.appLockBiometricRef);
      } on Object catch (e) {
        _log.warn('Could not read the biometric unlock record', error: e);
        return BiometricOutcome.unavailable;
      }
      if (!ref.mounted) return BiometricOutcome.notReady;
      if (raw == null) {
        await _turnOff();
        return BiometricOutcome.notReady;
      }
      if (raw != key.raw) {
        _log.warn('The biometric unlock record changed; the passphrase is needed again');
        _key = null;
        state = BiometricUnlockState(notice: state.notice);
        return BiometricOutcome.notReady;
      }
      final auth = ref.read(biometricAuthenticatorProvider);
      if (key.enrollment != null) {
        String? now;
        try {
          now = await auth.enrollmentState();
        } on Object catch (e) {
          _log.warn('Could not read the biometric enrolment state', error: e);
        }
        if (!ref.mounted) return BiometricOutcome.notReady;
        if (now == null) return BiometricOutcome.unavailable;
        if (now != key.enrollment) {
          await _turnOff(
            notice:
                'Biometric unlock was turned off because the fingerprints or faces on this device changed. '
                'Turn it on again with your passphrase.',
          );
          return BiometricOutcome.changed;
        }
      }
      final allowDeviceCredential = key.deviceCredential && _settings.appLockBiometricDeviceCredential;
      final outcome = await auth.authenticate(reason: reason, allowDeviceCredential: allowDeviceCredential);
      // Turned off while the prompt was open.
      if (!ref.mounted || _key == null || !_settings.appLockBiometric) return BiometricOutcome.notReady;
      return outcome;
    });
  }

  Future<BiometricOutcome> _prompt(Future<BiometricOutcome> Function() run) async {
    final pending = run();
    _pending = pending;
    try {
      return await pending;
    } finally {
      if (identical(_pending, pending)) _pending = null;
    }
  }

  /// Closes an open prompt (the app is locking again or quitting).
  Future<void> cancelPrompt() async {
    if (_pending == null || !ref.mounted) return;
    await ref.read(biometricAuthenticatorProvider).cancel();
  }

  Future<void> _turnOff({String? notice}) async {
    _key = null;
    state = BiometricUnlockState(notice: notice ?? state.notice);
    if (_settings.appLockBiometric) await _setSetting(false);
    await _deleteRecord();
    if (notice != null) await _record('biometric_unlock_off', 'Biometric unlock turned off: enrolment changed');
  }

  Future<void> _setSetting(bool on) async {
    try {
      await ref.read(settingsProvider.notifier).update((s) => s.copyWith(appLockBiometric: on));
    } on Object catch (e) {
      _log.warn('Could not save the biometric unlock setting', error: e);
    }
  }

  Future<void> _deleteRecord() async {
    try {
      await ref.read(secretStoreProvider).delete(CredentialVault.appLockBiometricRef);
    } on Object catch (e) {
      // The setting is off, so the record opens nothing; the next start
      // deletes it.
      _log.warn('Could not delete the biometric unlock record', error: e);
    }
  }

  Future<void> _record(String action, String summary) async {
    try {
      await ref
          .read(activityRecorderProvider)
          .record(ActivityCategory.security, action, outcome: ActivityOutcome.success, summary: summary);
    } on Object catch (e) {
      _log.warn('Could not record the biometric unlock change', error: e);
    }
  }
}

final biometricUnlockProvider = NotifierProvider<BiometricUnlockController, BiometricUnlockState>(
  BiometricUnlockController.new,
);

/// The check [confirmOwner] tries first: a fingerprint, face or Windows
/// Hello, only once the passphrase was typed since the app started.
BiometricCheck biometricOwnerCheck(Ref ref) =>
    (reason) async => await ref.read(biometricUnlockProvider.notifier).authenticate(reason) == BiometricOutcome.success;

/// One sentence on why biometric unlock cannot be turned on here.
String availabilityText(BiometricAvailability a, HostOs os) => switch (a) {
  BiometricAvailability.available => 'Available.',
  BiometricAvailability.unsupported => 'Not available on this system.',
  BiometricAvailability.noHardware =>
    os == HostOs.windows
        ? 'Windows Hello is not set up on this computer (it is not offered over Remote Desktop).'
        : 'This device has no fingerprint sensor or face unlock the app can use.',
  BiometricAvailability.notEnrolled =>
    'No fingerprint or face is enrolled. Add one in the system settings, then try again.',
};

/// What to tell the user after a biometric check that did not unlock; null
/// when there is nothing to say (cancelled, or not ready).
String? outcomeText(BiometricOutcome o, HostOs os) => switch (o) {
  BiometricOutcome.success || BiometricOutcome.cancelled || BiometricOutcome.notReady || BiometricOutcome.busy => null,
  BiometricOutcome.failed => 'Not recognized. Try again or use the passphrase.',
  BiometricOutcome.lockedOut => 'Too many attempts. Use the passphrase.',
  BiometricOutcome.unavailable => '${_capital(biometricLabel(os))} is not available now. Use the passphrase.',
  BiometricOutcome.notEnrolled => 'No fingerprint or face is enrolled. Use the passphrase.',
  BiometricOutcome.changed => 'The fingerprints or faces on this device changed. Use the passphrase.',
  BiometricOutcome.error => 'The biometric check failed. Use the passphrase.',
};

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
