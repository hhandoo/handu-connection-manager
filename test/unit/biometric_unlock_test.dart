import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/data/secure/secure_secret_store.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/interfaces/secret_store.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/settings/biometric_unlock.dart';
import 'package:handu_link/features/settings/confirm_owner.dart';
import 'package:local_auth/local_auth.dart';

import '../support/biometric_fakes.dart';
import '../support/lock_fakes.dart';
import '../support/test_env.dart';

const passphrase = 'open sesame';
const ref = CredentialVault.appLockBiometricRef;

/// One app start: a fresh container over the same credential store and
/// database, like quitting and opening the app again.
class AppRun {
  AppRun(this.secrets, this.env, this.auth, {AppSettings? settings, HostOs os = HostOs.android}) {
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        secretStoreProvider.overrideWithValue(secrets),
        initialSettingsProvider.overrideWithValue(settings ?? const AppSettings(appLockEnabled: true)),
        biometricAuthenticatorProvider.overrideWithValue(auth),
        capabilityRegistryProvider.overrideWithValue(CapabilityRegistry(os: os, environment: const {})),
      ],
    );
  }

  final SecretStore secrets;
  final TestEnv env;
  final FakeBiometricAuthenticator auth;
  late final ProviderContainer container;

  AppLockController get lock => container.read(appLockProvider.notifier);
  BiometricUnlockController get bio => container.read(biometricUnlockProvider.notifier);
  AppSettings get settings => container.read(settingsProvider);
  bool get locked => container.read(appLockProvider).locked;
  bool get armed => container.read(biometricUnlockProvider).armed;

  /// Starts the app (locked) and lets the startup reads finish.
  Future<void> start() async {
    container.read(appLockProvider);
    await pumpEventQueue();
  }

  /// Types the passphrase on the lock screen and waits for biometrics to arm.
  Future<void> unlockWithPassphrase() async {
    expect(await lock.unlock(passphrase), isTrue);
    for (var i = 0; i < 100 && settings.appLockBiometric && !armed; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  void dispose() => container.dispose();
}

void main() {
  late TestEnv env;
  late MemorySecretStore secrets;
  late FakeBiometricAuthenticator auth;

  setUp(() async {
    env = TestEnv();
    secrets = MemorySecretStore();
    auth = FakeBiometricAuthenticator();
    await AppLockVault(secrets).setPassphrase(passphrase);
  });
  tearDown(() => env.dispose());

  Future<AppRun> run({AppSettings? settings, SecretStore? store, HostOs os = HostOs.android}) async {
    final r = AppRun(store ?? secrets, env, auth, settings: settings, os: os);
    addTearDown(r.dispose);
    await r.start();
    return r;
  }

  /// An app run in which biometric unlock was turned on; returns the
  /// settings it saved, for the next run.
  Future<AppSettings> turnedOn() async {
    final r = await run();
    await r.unlockWithPassphrase();
    expect(await r.bio.enable(passphrase), BiometricOutcome.success);
    final saved = r.settings;
    r.dispose();
    return saved;
  }

  group('turning it on', () {
    test('a wrong passphrase writes nothing and shows no prompt', () async {
      final r = await run();
      await r.unlockWithPassphrase();
      await expectLater(r.bio.enable('wrong passphrase'), throwsA(isA<AppException>()));
      expect(await secrets.read(ref), isNull);
      expect(r.settings.appLockBiometric, isFalse);
      expect(auth.prompts, isEmpty);
    });

    test('a cancelled or failed prompt writes nothing', () async {
      final r = await run();
      await r.unlockWithPassphrase();
      for (final answer in [BiometricOutcome.cancelled, BiometricOutcome.failed, BiometricOutcome.lockedOut]) {
        auth.answer = answer;
        expect(await r.bio.enable(passphrase), answer);
        expect(await secrets.read(ref), isNull);
        expect(r.settings.appLockBiometric, isFalse);
      }
    });

    test('without a usable sensor it is refused before any prompt', () async {
      final r = await run();
      await r.unlockWithPassphrase();
      auth.available = BiometricAvailability.notEnrolled;
      await expectLater(
        r.bio.enable(passphrase),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('enrolled'))),
      );
      expect(auth.prompts, isEmpty);
      expect(await secrets.read(ref), isNull);
    });

    test('where enrolment changes can be told, it is not turned on without that check', () async {
      auth.enrollment = null;
      for (final os in [HostOs.android, HostOs.macos]) {
        final r = await run(os: os);
        await r.unlockWithPassphrase();
        expect(await r.bio.enable(passphrase), BiometricOutcome.unavailable, reason: '$os');
        expect(await secrets.read(ref), isNull);
        expect(r.settings.appLockBiometric, isFalse);
        r.dispose();
      }
      // Windows cannot tell, which its capability detail says.
      final r = await run(os: HostOs.windows);
      await r.unlockWithPassphrase();
      expect(await r.bio.enable(passphrase), BiometricOutcome.success);
      expect(await secrets.read(ref), isNotNull);
    });

    test('never without an app lock passphrase', () async {
      await AppLockVault(secrets).clear();
      final r = await run();
      await expectLater(r.bio.enable(passphrase), throwsA(isA<AppException>()));
      expect(await secrets.read(ref), isNull);
    });

    test('success stores a wrapped key that holds no passphrase, and saves the setting', () async {
      final r = await run();
      await r.unlockWithPassphrase();
      expect(await r.bio.enable(passphrase), BiometricOutcome.success);
      expect(auth.prompts.single.allowDeviceCredential, isFalse);
      expect(auth.enrollmentResets, 1);
      final raw = (await secrets.read(ref))!;
      expect(raw, isNot(contains(passphrase)));
      expect(raw, isNot(contains('enrolled-1')), reason: 'sealed');
      expect((jsonDecode(raw) as Map).keys, containsAll(['v', 'salt', 'nonce', 'data', 'mac']));
      expect(r.settings.appLockBiometric, isTrue);
      expect(await env.settings.read(settingsKey), contains('"appLockBiometric":true'));
      expect(r.armed, isTrue);
      final events = await env.activity.query(const ActivityFilter());
      expect(events.map((e) => e.action), contains('biometric_unlock_on'));
    });
  });

  group('unlocking', () {
    test('at app start only the passphrase opens the lock; then biometrics open later locks', () async {
      final saved = await turnedOn();
      final r = await run(settings: saved);
      expect(r.locked, isTrue);
      expect(r.settings.appLockBiometric, isTrue);
      expect(r.armed, isFalse);
      auth.prompts.clear();

      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.notReady);
      expect(r.locked, isTrue, reason: 'biometrics never replace the passphrase at start');
      expect(auth.prompts, isEmpty, reason: 'no prompt before the passphrase');

      await r.unlockWithPassphrase();
      expect(r.locked, isFalse);
      expect(r.armed, isTrue);

      r.lock.lock();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.success);
      expect(r.locked, isFalse);
      expect(auth.prompts.single.reason, contains('Unlock'));
    });

    test('a cancelled, failed or locked-out prompt keeps the app locked', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      for (final answer in [
        BiometricOutcome.cancelled,
        BiometricOutcome.failed,
        BiometricOutcome.lockedOut,
        BiometricOutcome.unavailable,
        BiometricOutcome.error,
      ]) {
        r.lock.lock();
        auth.answer = answer;
        expect(await r.lock.unlockWithBiometrics(), answer);
        expect(r.locked, isTrue, reason: '$answer');
      }
      // The passphrase still works.
      expect(await r.lock.unlock(passphrase), isTrue);
      expect(r.locked, isFalse);
    });

    test('a lock that comes while the prompt is open keeps the app locked', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      r.lock.lock();
      final held = auth.hold = Completer();
      final opening = r.lock.unlockWithBiometrics();
      await pumpEventQueue();
      r.lock.lock();
      held.complete(BiometricOutcome.success);
      expect(await opening, BiometricOutcome.success);
      expect(r.locked, isTrue);
    });

    test('a second prompt while one is open is refused', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      r.lock.lock();
      final held = auth.hold = Completer();
      final first = r.lock.unlockWithBiometrics();
      await pumpEventQueue();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.busy);
      held.complete(BiometricOutcome.success);
      expect(await first, BiometricOutcome.success);
      expect(auth.prompts, hasLength(2), reason: 'the one to turn it on, and one to unlock');
    });

    test('a credential store that cannot be read falls back to the passphrase', () async {
      final flaky = FlakySecretStore(secrets);
      final r = await run(settings: await turnedOn(), store: flaky);
      await r.unlockWithPassphrase();
      expect(r.armed, isTrue);
      r.lock.lock();
      auth.prompts.clear();
      flaky.failing = true;
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.unavailable);
      expect(r.locked, isTrue);
      expect(auth.prompts, isEmpty);
      flaky.failing = false;
      expect(await secrets.read(ref), isNotNull, reason: 'kept');
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.success);
    });

    test('a store that cannot be read at start leaves it off for this run, and changes nothing', () async {
      final saved = await turnedOn();
      final flaky = FlakySecretStore(secrets);
      flaky.failing = true;
      final r = await run(settings: saved, store: flaky);
      expect(r.settings.appLockBiometric, isTrue);
      flaky.failing = false;
      expect(await r.lock.unlock(passphrase), isTrue);
      expect(await secrets.read(ref), isNotNull);
    });
  });

  group('tampering and changes', () {
    test('the setting alone, without the stored key, turns nothing on', () async {
      final r = await run(settings: const AppSettings(appLockEnabled: true, appLockBiometric: true));
      expect(r.settings.appLockBiometric, isFalse, reason: 'turned off at start');
      await r.unlockWithPassphrase();
      expect(r.armed, isFalse);
      r.lock.lock();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.notReady);
      expect(r.locked, isTrue);
      expect(auth.prompts, isEmpty);
    });

    test('a stored key whose setting is off is deleted at start', () async {
      await turnedOn();
      expect(await secrets.read(ref), isNotNull);
      final r = await run();
      expect(r.settings.appLockBiometric, isFalse);
      expect(await secrets.read(ref), isNull);
    });

    test('a stored key the passphrase does not open is deleted', () async {
      final saved = await turnedOn();
      await secrets.write(
        ref,
        await BiometricKeyWrap.seal(passphrase: 'someone else', enrollment: 'enrolled-1', deviceCredential: true),
      );
      final r = await run(settings: saved);
      await r.unlockWithPassphrase();
      expect(r.armed, isFalse);
      expect(r.settings.appLockBiometric, isFalse);
      expect(await secrets.read(ref), isNull);
    });

    test('a damaged stored key is deleted', () async {
      final saved = await turnedOn();
      await secrets.write(ref, '{"v":1,"salt":"AAAA","nonce":"AAAA","data":"AAAA","mac":"AAAA"}');
      final r = await run(settings: saved);
      await r.unlockWithPassphrase();
      expect(r.armed, isFalse);
      expect(await secrets.read(ref), isNull);
    });

    test('a stored key replaced while the app runs needs the passphrase again', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      await secrets.write(
        ref,
        await BiometricKeyWrap.seal(passphrase: passphrase, enrollment: 'enrolled-1', deviceCredential: true),
      );
      r.lock.lock();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.notReady);
      expect(r.locked, isTrue);
      expect(r.armed, isFalse);
    });

    test('a stored key deleted while the app runs turns it off', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      await secrets.delete(ref);
      r.lock.lock();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.notReady);
      expect(r.locked, isTrue);
      expect(r.settings.appLockBiometric, isFalse);
    });

    test('changed fingerprints or faces turn it off until the passphrase turns it on again', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      auth.enrollment = 'enrolled-2';
      r.lock.lock();
      auth.prompts.clear();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.changed);
      expect(r.locked, isTrue);
      expect(auth.prompts, isEmpty, reason: 'no prompt with a changed enrolment');
      expect(r.settings.appLockBiometric, isFalse);
      expect(await secrets.read(ref), isNull);
      expect(r.container.read(biometricUnlockProvider).notice, contains('changed'));

      expect(await r.lock.unlock(passphrase), isTrue);
      expect(await r.bio.enable(passphrase), BiometricOutcome.success);
      r.lock.lock();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.success);
    });

    test('an enrolment that cannot be read now falls back to the passphrase without turning it off', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      auth.enrollment = null;
      r.lock.lock();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.unavailable);
      expect(r.settings.appLockBiometric, isTrue);
      expect(await secrets.read(ref), isNotNull);
    });

    test('a new passphrase deletes the stored key', () async {
      final saved = await turnedOn();
      await AppLockVault(secrets).setPassphrase('new passphrase');
      expect(await secrets.read(ref), isNull);
      final r = await run(settings: saved);
      expect(r.settings.appLockBiometric, isFalse);
    });

    test('turning the lock off deletes the stored key', () async {
      await turnedOn();
      await AppLockVault(secrets).clear();
      expect(await secrets.read(ref), isNull);
    });

    test('turning it off deletes the stored key and needs nothing', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      await r.bio.disable();
      expect(await secrets.read(ref), isNull);
      expect(r.settings.appLockBiometric, isFalse);
      expect(r.armed, isFalse);
      r.lock.lock();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.notReady);
    });

    test('a passphrase change made while it runs disarms it', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      await r.container.read(appLockVaultProvider).setPassphrase('new passphrase');
      r.lock.lock();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.notReady);
      expect(r.locked, isTrue);
      expect(r.settings.appLockBiometric, isFalse);
    });
  });

  group('device PIN or password', () {
    test('the database setting alone does not loosen the prompt', () async {
      final saved = await turnedOn();
      final r = await run(settings: saved.copyWith(appLockBiometricDeviceCredential: true));
      await r.unlockWithPassphrase();
      r.lock.lock();
      auth.prompts.clear();
      expect(await r.lock.unlockWithBiometrics(), BiometricOutcome.success);
      expect(auth.prompts.single.allowDeviceCredential, isFalse);
    });

    test('allowing it needs the passphrase; refusing it needs nothing', () async {
      final r = await run(settings: await turnedOn());
      await r.unlockWithPassphrase();
      await expectLater(r.bio.setDeviceCredential(true, passphrase: 'wrong'), throwsA(isA<AppException>()));
      expect(r.settings.appLockBiometricDeviceCredential, isFalse);

      await r.bio.setDeviceCredential(true, passphrase: passphrase);
      expect(r.settings.appLockBiometricDeviceCredential, isTrue);
      r.lock.lock();
      auth.prompts.clear();
      await r.lock.unlockWithBiometrics();
      expect(auth.prompts.single.allowDeviceCredential, isTrue);

      await r.bio.setDeviceCredential(false);
      r.lock.lock();
      auth.prompts.clear();
      await r.lock.unlockWithBiometrics();
      expect(auth.prompts.single.allowDeviceCredential, isFalse);
    });
  });

  group('confirming the owner', () {
    test('the biometric check is used only once armed', () async {
      final saved = await turnedOn();
      final r = await run(settings: saved);
      final check = r.container.read(biometricCheckProvider)!;
      expect(await check('Show the saved password.'), isFalse);
      await r.unlockWithPassphrase();
      auth.prompts.clear();
      expect(await check('Show the saved password.'), isTrue);
      expect(auth.prompts.single.reason, 'Show the saved password.');
      auth.answer = BiometricOutcome.cancelled;
      expect(await check('Show the saved password.'), isFalse);
    });
  });

  group('the system prompt', () {
    test('Windows never asks for biometrics only; elsewhere it follows the setting', () async {
      final local = _FakeLocalAuth();
      await LocalAuthAuthenticator(
        os: HostOs.windows,
        auth: local,
      ).authenticate(reason: 'r', allowDeviceCredential: false);
      expect(local.biometricOnly, [false]);
      await LocalAuthAuthenticator(
        os: HostOs.android,
        auth: local,
      ).authenticate(reason: 'r', allowDeviceCredential: false);
      await LocalAuthAuthenticator(
        os: HostOs.macos,
        auth: local,
      ).authenticate(reason: 'r', allowDeviceCredential: true);
      expect(local.biometricOnly, [false, true, false]);
    });

    test('system errors become outcomes, never exceptions', () async {
      final cases = {
        LocalAuthExceptionCode.userCanceled: BiometricOutcome.cancelled,
        LocalAuthExceptionCode.systemCanceled: BiometricOutcome.cancelled,
        LocalAuthExceptionCode.temporaryLockout: BiometricOutcome.lockedOut,
        LocalAuthExceptionCode.biometricLockout: BiometricOutcome.lockedOut,
        LocalAuthExceptionCode.noBiometricsEnrolled: BiometricOutcome.notEnrolled,
        LocalAuthExceptionCode.noBiometricHardware: BiometricOutcome.unavailable,
        LocalAuthExceptionCode.authInProgress: BiometricOutcome.busy,
        LocalAuthExceptionCode.deviceError: BiometricOutcome.error,
      };
      for (final MapEntry(key: code, value: outcome) in cases.entries) {
        final local = _FakeLocalAuth()..error = LocalAuthException(code: code);
        expect(
          await LocalAuthAuthenticator(
            os: HostOs.android,
            auth: local,
          ).authenticate(reason: 'r', allowDeviceCredential: false),
          outcome,
          reason: '$code',
        );
      }
      final local = _FakeLocalAuth()..result = false;
      expect(
        await LocalAuthAuthenticator(
          os: HostOs.android,
          auth: local,
        ).authenticate(reason: 'r', allowDeviceCredential: false),
        BiometricOutcome.failed,
      );
    });

    test('availability', () async {
      expect(
        await LocalAuthAuthenticator(os: HostOs.linux, auth: _FakeLocalAuth()).availability(),
        BiometricAvailability.unsupported,
      );
      expect(
        await LocalAuthAuthenticator(os: HostOs.android, auth: _FakeLocalAuth()).availability(),
        BiometricAvailability.available,
      );
      expect(
        await LocalAuthAuthenticator(os: HostOs.android, auth: _FakeLocalAuth()..enrolled = []).availability(),
        BiometricAvailability.notEnrolled,
      );
      expect(
        await LocalAuthAuthenticator(os: HostOs.macos, auth: _FakeLocalAuth()..supported = false).availability(),
        BiometricAvailability.noHardware,
      );
      // Windows Hello: supported is all it says.
      expect(
        await LocalAuthAuthenticator(os: HostOs.windows, auth: _FakeLocalAuth()..enrolled = []).availability(),
        BiometricAvailability.available,
      );
      expect(
        await LocalAuthAuthenticator(
          os: HostOs.linux,
          auth: _FakeLocalAuth(),
        ).authenticate(reason: 'r', allowDeviceCredential: true),
        BiometricOutcome.unavailable,
      );
    });

    test('capability levels', () {
      SupportLevel level(HostOs os) =>
          CapabilityRegistry(os: os, environment: const {}).status(Capability.biometricUnlock).level;
      expect(level(HostOs.android), SupportLevel.available);
      expect(level(HostOs.macos), SupportLevel.limited);
      expect(level(HostOs.windows), SupportLevel.limited);
      expect(level(HostOs.linux), SupportLevel.unsupported);
    });
  });
}

class _FakeLocalAuth implements LocalAuthentication {
  final biometricOnly = <bool>[];
  LocalAuthException? error;
  bool result = true;
  bool supported = true;
  List<BiometricType> enrolled = [BiometricType.fingerprint];

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<Object?> authMessages = const [],
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async {
    this.biometricOnly.add(biometricOnly);
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<bool> get canCheckBiometrics async => supported;

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => enrolled;

  @override
  Future<bool> stopAuthentication() async => true;
}
