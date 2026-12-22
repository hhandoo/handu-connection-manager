import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/settings/biometric_unlock.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/biometric_fakes.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  const passphrase = 'open sesame';
  const lockOn = AppSettings(appLockEnabled: true);
  const biometricOn = AppSettings(appLockEnabled: true, appLockBiometric: true);
  const recordRef = CredentialVault.appLockBiometricRef;
  final locked = find.textContaining('is locked');
  final biometricButton = find.text('Unlock with Touch ID');

  ProviderContainer containerOf(WidgetTester tester) => ProviderScope.containerOf(rootNavigatorKey.currentContext!);

  List<Override> on(HostOs os, FakeBiometricAuthenticator auth) => [
    capabilityRegistryProvider.overrideWithValue(CapabilityRegistry(os: os, environment: const {})),
    biometricAuthenticatorProvider.overrideWithValue(auth),
  ];

  /// Lets real async work run (Argon2id runs in an isolate), in steps, so
  /// that work started by earlier work gets its turn too.
  Future<void> work(WidgetTester tester, [int ms = 1500]) async {
    for (var waited = 0; waited < ms; waited += 250) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await settle(tester);
  }

  Future<void> typePassphrase(WidgetTester tester, String pass) async {
    await tester.enterText(find.byType(TextField).last, pass);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await work(tester, 2500);
  }

  /// A credential store in which biometric unlock was turned on in an
  /// earlier run, with the given passphrase.
  Future<void> turnedOnEarlier(TestEnv env) async {
    await AppLockVault(env.secrets).setPassphrase(passphrase);
    await env.secrets.write(
      recordRef,
      await BiometricKeyWrap.seal(passphrase: passphrase, enrollment: 'enrolled-1', deviceCredential: false),
    );
  }

  group('lock screen', () {
    testApp('at app start only the passphrase opens it; later locks open with Touch ID', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await pumpApp(
        tester,
        settings: biometricOn,
        before: turnedOnEarlier,
        overrides: on(HostOs.macos, auth),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await work(tester, 300);
      expect(locked, findsOneWidget);
      expect(biometricButton, findsNothing, reason: 'never before the passphrase at app start');
      expect(find.textContaining('Type the passphrase once after every start'), findsOneWidget);
      expect(auth.prompts, isEmpty, reason: 'no automatic prompt at app start');

      await typePassphrase(tester, passphrase);
      expect(locked, findsNothing);
      expect(containerOf(tester).read(biometricUnlockProvider).armed, isTrue);

      // A later lock prompts by itself (the window has focus) and opens.
      containerOf(tester).read(appLockProvider.notifier).lock();
      await work(tester, 300);
      expect(auth.prompts, hasLength(1));
      expect(auth.prompts.single.allowDeviceCredential, isFalse);
      expect(locked, findsNothing);
      await finish(tester, env);
    });

    testApp('a desktop prompts by itself only while the window has focus', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await pumpApp(
        tester,
        settings: biometricOn,
        before: turnedOnEarlier,
        overrides: on(HostOs.macos, auth),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await work(tester, 300);
      await typePassphrase(tester, passphrase);
      expect(locked, findsNothing);

      // The window lost focus, then the lock came (the idle timer).
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      containerOf(tester).read(appLockProvider.notifier).lock();
      await work(tester, 300);
      expect(locked, findsOneWidget);
      expect(auth.prompts, isEmpty, reason: 'not while another window is in front');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await work(tester, 300);
      expect(auth.prompts, hasLength(1));
      expect(locked, findsNothing);
      await finish(tester, env);
    });

    testApp('a cancelled prompt keeps it locked; the button tries again', (tester) async {
      final auth = FakeBiometricAuthenticator()..answers.add(BiometricOutcome.cancelled);
      final env = await pumpApp(
        tester,
        settings: biometricOn,
        before: turnedOnEarlier,
        overrides: on(HostOs.macos, auth),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await work(tester, 300);
      await typePassphrase(tester, passphrase);
      containerOf(tester).read(appLockProvider.notifier).lock();
      await work(tester, 300);
      expect(locked, findsOneWidget, reason: 'cancelled');
      expect(biometricButton, findsOneWidget);
      expect(find.byType(TextField), findsWidgets, reason: 'the passphrase is always there');

      auth.answers.add(BiometricOutcome.failed);
      await tester.tap(biometricButton);
      await work(tester, 300);
      expect(locked, findsOneWidget);
      expect(find.text('Not recognized. Try again or use the passphrase.'), findsOneWidget);

      await tester.tap(biometricButton);
      await work(tester, 300);
      expect(locked, findsNothing);
      expect(auth.prompts, hasLength(3));
      await finish(tester, env);
    });

    testApp('changed fingerprints turn it off and leave only the passphrase', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await pumpApp(
        tester,
        settings: biometricOn,
        before: turnedOnEarlier,
        overrides: on(HostOs.macos, auth),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await work(tester, 300);
      await typePassphrase(tester, passphrase);
      auth.enrollment = 'enrolled-2';
      containerOf(tester).read(appLockProvider.notifier).lock();
      await work(tester, 300);
      expect(locked, findsOneWidget);
      expect(auth.prompts, isEmpty, reason: 'no prompt once the enrolment changed');
      expect(find.textContaining('changed. Use the passphrase'), findsOneWidget);
      expect(biometricButton, findsNothing);
      expect(containerOf(tester).read(settingsProvider).appLockBiometric, isFalse);
      expect(await tester.runAsync(() => env.secrets.read(recordRef)), isNull);
      await finish(tester, env);
    });

    testApp('the setting without its stored key shows no button and is turned off', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await pumpApp(
        tester,
        settings: biometricOn,
        before: (env) => AppLockVault(env.secrets).setPassphrase(passphrase),
        overrides: on(HostOs.macos, auth),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await work(tester, 300);
      expect(containerOf(tester).read(settingsProvider).appLockBiometric, isFalse);
      await typePassphrase(tester, passphrase);
      containerOf(tester).read(appLockProvider.notifier).lock();
      await work(tester, 300);
      expect(locked, findsOneWidget);
      expect(biometricButton, findsNothing);
      expect(auth.prompts, isEmpty);
      await finish(tester, env);
    });
  });

  group('Settings → Security', () {
    Finder switchFor(String title) => find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(Row)).first,
      matching: find.byType(Switch),
    );

    Future<TestEnv> openSecurity(
      WidgetTester tester, {
      required HostOs os,
      required FakeBiometricAuthenticator auth,
      AppSettings settings = lockOn,
      Future<void> Function(TestEnv env)? before,
    }) async {
      final env = await pumpApp(
        tester,
        settings: settings,
        location: '/settings?section=security',
        before: before ?? (env) => AppLockVault(env.secrets).setPassphrase(passphrase),
        overrides: on(os, auth),
      );
      await work(tester, 300);
      await typePassphrase(tester, passphrase);
      await work(tester, 300);
      return env;
    }

    Future<void> answerPrompt(WidgetTester tester, String text) async {
      await tester.enterText(find.descendant(of: find.byType(AppDialog), matching: find.byType(TextField)), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await work(tester, 2500);
    }

    testApp('Linux explains that it is not available', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await openSecurity(tester, os: HostOs.linux, auth: auth);
      expect(find.text('Biometric unlock'), findsOneWidget);
      expect(find.text('Linux has no standard fingerprint prompt for apps.'), findsOneWidget);
      expect(find.text('Unavailable'), findsOneWidget);
      await finish(tester, env);
    });

    testApp('without the lock it is not offered', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await pumpApp(tester, location: '/settings?section=security', overrides: on(HostOs.macos, auth));
      await work(tester, 300);
      expect(find.text('Unlock with Touch ID'), findsNothing);
      await finish(tester, env);
    });

    testApp('no sensor: the switch is disabled with the reason', (tester) async {
      final auth = FakeBiometricAuthenticator()..available = BiometricAvailability.noHardware;
      final env = await openSecurity(tester, os: HostOs.macos, auth: auth);
      expect(find.text('Unlock with Touch ID'), findsOneWidget);
      expect(find.textContaining('no fingerprint sensor'), findsOneWidget);
      expect(tester.widget<Switch>(switchFor('Unlock with Touch ID')).onChanged, isNull);
      await finish(tester, env);
    });

    testApp('nothing enrolled: the switch is disabled with the reason', (tester) async {
      final auth = FakeBiometricAuthenticator()..available = BiometricAvailability.notEnrolled;
      final env = await openSecurity(tester, os: HostOs.macos, auth: auth);
      expect(find.textContaining('No fingerprint or face is enrolled'), findsOneWidget);
      expect(tester.widget<Switch>(switchFor('Unlock with Touch ID')).onChanged, isNull);
      await finish(tester, env);
    });

    testApp('Windows states that the Hello PIN is accepted and has no device PIN switch', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await openSecurity(tester, os: HostOs.windows, auth: auth);
      expect(find.text('Unlock with Windows Hello'), findsOneWidget);
      expect(find.textContaining('PIN also accepted'), findsOneWidget);
      await tester.tap(switchFor('Unlock with Windows Hello'));
      await settle(tester);
      await answerPrompt(tester, passphrase);
      expect(containerOf(tester).read(settingsProvider).appLockBiometric, isTrue);
      expect(find.text('Also accept the device PIN or password'), findsNothing);
      await finish(tester, env);
    });

    testApp('turning it on needs the passphrase and Touch ID; off deletes the stored key', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await openSecurity(tester, os: HostOs.macos, auth: auth);
      final toggle = switchFor('Unlock with Touch ID');
      expect(tester.widget<Switch>(toggle).value, isFalse);

      // A wrong passphrase: no prompt, nothing written.
      await tester.tap(toggle);
      await settle(tester);
      await answerPrompt(tester, 'wrong passphrase');
      expect(find.text('Incorrect passphrase.'), findsOneWidget);
      expect(auth.prompts, isEmpty);
      expect(await tester.runAsync(() => env.secrets.read(recordRef)), isNull);
      await tester.pump(ToastDurations.error + const Duration(seconds: 1));

      // A cancelled prompt: nothing written, nothing to report.
      auth.answers.add(BiometricOutcome.cancelled);
      await tester.tap(toggle);
      await settle(tester);
      await answerPrompt(tester, passphrase);
      expect(auth.prompts, hasLength(1));
      expect(find.textContaining('Biometric unlock stays off'), findsNothing);
      expect(containerOf(tester).read(settingsProvider).appLockBiometric, isFalse);
      expect(await tester.runAsync(() => env.secrets.read(recordRef)), isNull);

      // A finger that is not recognised: nothing written, and the reason.
      auth.answers.add(BiometricOutcome.failed);
      await tester.tap(toggle);
      await settle(tester);
      await answerPrompt(tester, passphrase);
      expect(auth.prompts, hasLength(2));
      expect(find.text('Biometric unlock stays off: Not recognized.'), findsOneWidget);
      expect(containerOf(tester).read(settingsProvider).appLockBiometric, isFalse);
      expect(await tester.runAsync(() => env.secrets.read(recordRef)), isNull);
      await tester.pump(ToastDurations.error + const Duration(seconds: 1));

      // Passphrase and Touch ID: on, with a wrapped key that holds no passphrase.
      await tester.tap(toggle);
      await settle(tester);
      await answerPrompt(tester, passphrase);
      expect(containerOf(tester).read(settingsProvider).appLockBiometric, isTrue);
      final raw = await tester.runAsync(() => env.secrets.read(recordRef));
      expect(raw, isNotNull);
      expect(raw, isNot(contains(passphrase)));
      expect(tester.widget<Switch>(switchFor('Unlock with Touch ID')).value, isTrue);
      expect(find.text('Also accept the device PIN or password'), findsOneWidget);
      await tester.pump(ToastDurations.error + const Duration(seconds: 1));

      // Off needs nothing and deletes the key.
      await tester.tap(switchFor('Unlock with Touch ID'));
      await work(tester, 300);
      expect(containerOf(tester).read(settingsProvider).appLockBiometric, isFalse);
      expect(await tester.runAsync(() => env.secrets.read(recordRef)), isNull);
      await finish(tester, env);
    });

    testApp('changing the passphrase deletes the stored key and turns it off', (tester) async {
      final auth = FakeBiometricAuthenticator();
      final env = await openSecurity(
        tester,
        os: HostOs.macos,
        auth: auth,
        settings: biometricOn,
        before: turnedOnEarlier,
      );
      expect(tester.widget<Switch>(switchFor('Unlock with Touch ID')).value, isTrue);
      await tester.tap(find.text('Change passphrase…'));
      await settle(tester);
      await answerPrompt(tester, passphrase);
      expect(find.textContaining('Biometric unlock turns off'), findsOneWidget);
      await answerPrompt(tester, 'new passphrase');
      await answerPrompt(tester, 'new passphrase');
      await work(tester, 1500);
      expect(find.text('App passphrase changed.'), findsOneWidget);
      expect(containerOf(tester).read(settingsProvider).appLockBiometric, isFalse);
      expect(await tester.runAsync(() => env.secrets.read(recordRef)), isNull);
      expect(
        await tester.runAsync(() => containerOf(tester).read(appLockVaultProvider).verify('new passphrase')),
        isTrue,
      );
      await finish(tester, env);
    });
  });
}
