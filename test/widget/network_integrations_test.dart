import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/connections/ui/connection_editor.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/settings/biometric_unlock.dart';
import 'package:handu_link/features/settings/confirm_owner.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/app_select.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is LabeledField && w.label == label),
    matching: find.byType(TextField),
  );
  Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);

  group('Settings → Network', () {
    testApp('starts empty, and a proxy can be added with its password in the credential store', (tester) async {
      final env = await pumpApp(tester, location: '/settings?section=network');
      expect(find.textContaining('No proxies yet'), findsOneWidget);
      await tester.tap(find.text('Add proxy'));
      await settle(tester);
      await tester.enterText(field('Name'), 'Tor');
      await tester.enterText(field('Host'), '127.0.0.1');
      await tester.enterText(field('Port'), '9050');
      await tester.enterText(field('Username'), 'me');
      await tester.enterText(field('Password'), 's3cret-proxy-pass');
      await tester.tap(inDialog(find.text('Save')));
      await settle(tester);
      final proxy = (await tester.runAsync(env.proxies.getAll))!.single;
      expect(
        (proxy.name, proxy.host, proxy.port, proxy.username, proxy.type),
        ('Tor', '127.0.0.1', 9050, 'me', ProxyType.socks5),
      );
      expect(proxy.credentialId, isNotNull);
      final cred = (await tester.runAsync(() => env.credentials.getById(proxy.credentialId!)))!;
      expect(cred.label, 'Proxy: Tor');
      expect(await tester.runAsync(() => env.vault.readPassword(proxy.credentialId!)), 's3cret-proxy-pass');
      // Nothing secret reached the database.
      final dump = (await tester.runAsync(() => env.db.customSelect('SELECT * FROM network_proxies').get()))!;
      expect(dump.map((r) => r.data.toString()).join(), isNot(contains('s3cret')));
      expect(find.text('Tor'), findsOneWidget);
      expect(find.textContaining('socks5://127.0.0.1:9050'), findsOneWidget);
      await finish(tester, env);
    });

    testApp('the proxy form is validated', (tester) async {
      final env = await pumpApp(tester, location: '/settings?section=network');
      await tester.tap(find.text('Add proxy'));
      await settle(tester);
      await tester.tap(inDialog(find.text('Save')));
      await settle(tester);
      expect(find.text('Host is required.'), findsOneWidget);
      await tester.enterText(field('Host'), 'proxy.example');
      await tester.enterText(field('Port'), '70000');
      await tester.enterText(field('Password'), 'x');
      await tester.tap(inDialog(find.text('Save')));
      await settle(tester);
      expect(find.text('Port must be 1–65535.'), findsOneWidget);
      expect(find.text('A password needs a username.'), findsOneWidget);
      expect(await tester.runAsync(env.proxies.getAll), isEmpty);
      await finish(tester, env);
    });

    testApp('deleting a proxy names what uses it and asks first', (tester) async {
      final env = await pumpApp(
        tester,
        location: '/settings?section=network',
        before: (env) async {
          await env.proxies.upsert(
            NetworkProxy(
              id: 'px',
              name: 'Corp',
              host: 'proxy.corp',
              port: 3128,
              type: ProxyType.http,
              createdAt: at,
              updatedAt: at,
            ),
          );
          await env.connections.upsert(
            ConnectionProfile(
              id: 'c',
              name: 'web',
              host: 'web.example',
              username: 'u',
              proxyId: 'px',
              createdAt: at,
              updatedAt: at,
            ),
          );
        },
      );
      await tester.tap(find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Delete Corp'));
      await settle(tester);
      expect(find.textContaining('SSH connection "web"'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(await tester.runAsync(env.proxies.getAll), hasLength(1));
      await tester.tap(find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Delete Corp'));
      await settle(tester);
      // Nothing is chosen yet, so the delete button does nothing.
      await tester.tap(inDialog(find.text('Delete proxy')));
      await settle(tester);
      expect(await tester.runAsync(env.proxies.getAll), hasLength(1));
      expect(find.byType(AppDialog), findsOneWidget);
      // Going direct only when chosen explicitly.
      await tester.tap(inDialog(find.byType(AppSelect<String>)));
      await settle(tester);
      await tester.tap(find.text('No proxy: connect directly').last);
      await settle(tester);
      expect(find.textContaining('revealing this computer'), findsOneWidget);
      await tester.tap(inDialog(find.text('Delete proxy')));
      await settle(tester);
      expect(await tester.runAsync(env.proxies.getAll), isEmpty);
      expect((await tester.runAsync(() => env.connections.getById('c')))!.proxyId, isNull);
      await finish(tester, env);
    });

    testApp('a connection can choose a saved proxy', (tester) async {
      final env = await pumpApp(
        tester,
        location: '/connections',
        before: (env) => env.proxies.upsert(
          NetworkProxy(id: 'px', name: 'Tor', host: '127.0.0.1', port: 9050, createdAt: at, updatedAt: at),
        ),
      );
      final context = rootNavigatorKey.currentContext!;
      unawaited(showAppDialog<ConnectionProfile>(context, (_) => const ConnectionEditor(), dismissible: false));
      await settle(tester);
      await tester.enterText(field('Host'), 'hidden.example');
      await tester.enterText(field('Username'), 'u');
      final select = find.descendant(
        of: find.byWidgetPredicate((w) => w is LabeledField && w.label == 'Proxy'),
        matching: find.byWidgetPredicate((w) => w is AppSelect<String?>),
      );
      final widget = tester.widget<AppSelect<String?>>(select);
      expect(widget.options, [null, 'px']);
      expect(widget.label('px'), 'Tor · socks5://127.0.0.1:9050');
      widget.onChanged('px');
      await settle(tester);
      await tester.tap(inDialog(find.text('Save')));
      await settle(tester);
      expect((await tester.runAsync(env.connections.getAll))!.single.proxyId, 'px');
      await finish(tester, env);
    });
  });

  group('Settings → Integrations', () {
    testApp('a tool path is saved, and a relative one refused', (tester) async {
      final env = await pumpApp(tester, location: '/settings?section=integrations');
      expect(find.text('Azure CLI (az)'), findsOneWidget);
      final az = find.descendant(
        of: find.byWidgetPredicate((w) => w is SettingRow && w.title == 'Azure CLI (az)'),
        matching: find.byType(TextField),
      );
      await tester.enterText(az, 'bin/az');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
      expect(container.read(settingsProvider).toolPaths, isEmpty);
      expect(find.textContaining('Enter the full path'), findsWidgets);
      // A full path on the system the test runs on, naming nothing.
      final missing = Platform.isWindows ? r'C:\no\such\dir\az.cmd' : '/no/such/dir/az';
      await tester.enterText(az, missing);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(container.read(settingsProvider).toolPaths, {'az': missing});
      expect(find.textContaining('does not exist'), findsOneWidget);
      await tester.enterText(az, '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(container.read(settingsProvider).toolPaths, isEmpty);
      await finish(tester, env);
    });
  });

  group('confirmOwner', () {
    const passphrase = 'open sesame';

    // Shared: the host dialog's button stays the same between calls.
    bool? result;

    Future<bool?> ask(WidgetTester tester, Future<void> Function() answer) async {
      result = null;
      if (find.text('Do it').evaluate().isEmpty) {
        unawaited(
          showAppDialog<void>(
            rootNavigatorKey.currentContext!,
            (_) => Consumer(
              builder: (context, ref, _) => AppDialog(
                title: 'Host',
                child: PrimaryButton(
                  onPressed: () async => result = await confirmOwner(context, ref, reason: 'Show the saved password.'),
                  child: const Text('Do it'),
                ),
              ),
            ),
          ),
        );
      }
      await settle(tester);
      await tester.tap(find.text('Do it'));
      await settle(tester);
      await answer();
      return result;
    }

    Future<TestEnv> unlocked(
      WidgetTester tester, {
      AppSettings settings = const AppSettings(appLockEnabled: true),
    }) async {
      final env = await pumpApp(
        tester,
        settings: settings,
        before: (env) => AppLockVault(env.secrets).setPassphrase(passphrase),
      );
      final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
      await tester.runAsync(() => container.read(appLockProvider.notifier).unlock(passphrase));
      await settle(tester);
      return env;
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(inDialog(find.byType(TextField)).last, text);
      await tester.tap(find.text('Continue'));
      // The passphrase hash runs in an isolate.
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
      await settle(tester);
    }

    testApp('without an app lock there is nothing to ask', (tester) async {
      final env = await pumpApp(tester);
      expect(await ask(tester, () async {}), isTrue);
      expect(find.text('Enter your app passphrase'), findsNothing);
      await finish(tester, env);
    });

    testApp('with the app lock, the right passphrase confirms and a wrong one does not', (tester) async {
      final env = await unlocked(tester);
      final wrong = await ask(tester, () async {
        expect(find.text('Show the saved password.'), findsOneWidget);
        await type(tester, 'nope nope');
      });
      expect(wrong, isFalse);
      expect(find.text('Incorrect passphrase.'), findsOneWidget);
      final right = await ask(tester, () => type(tester, passphrase));
      expect(right, isTrue);
      await finish(tester, env);
    });

    testApp('a biometric check is tried first when turned on', (tester) async {
      final reasons = <String>[];
      final env = await pumpApp(
        tester,
        settings: const AppSettings(appLockEnabled: true, appLockBiometric: true),
        // The setting counts only with its wrapped key in the credential store.
        before: (env) async {
          await AppLockVault(env.secrets).setPassphrase(passphrase);
          await env.secrets.write(
            CredentialVault.appLockBiometricRef,
            await BiometricKeyWrap.seal(passphrase: passphrase, enrollment: null, deviceCredential: false),
          );
        },
        overrides: [
          biometricCheckProvider.overrideWithValue((reason) async {
            reasons.add(reason);
            return true;
          }),
        ],
      );
      final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
      await tester.runAsync(() => container.read(appLockProvider.notifier).unlock(passphrase));
      await settle(tester);
      expect(await ask(tester, () async {}), isTrue);
      expect(reasons, ['Show the saved password.']);
      expect(find.text('Enter your app passphrase'), findsNothing);
      await finish(tester, env);
    });
  });
}
