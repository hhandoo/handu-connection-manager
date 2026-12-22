// Linux without a Secret Service (no GNOME Keyring, KWallet or KeePassXC):
// the app opens with saving turned off, as on other systems whose store
// fails, instead of refusing to start.

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/app.dart';
import 'package:handu_link/app/bootstrap.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/ssh/ui/dialog_ssh_interaction.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/features/updates/update_providers.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show TextField;

import '../support/app_harness.dart';
import '../support/fake_releases.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  /// The app as bootstrap starts it when no Secret Service answers.
  Future<TestEnv> pumpWithoutKeyring(WidgetTester tester, {AppSettings settings = const AppSettings()}) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final env = TestEnv();
    final (store, status) = (await tester.runAsync(
      () => openCredentialStore(linux: true, secretServiceAvailable: () async => false),
    ))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          secretStoreProvider.overrideWithValue(store),
          secretStoreStatusProvider.overrideWithValue(status),
          initialSettingsProvider.overrideWithValue(settings),
          sshInteractionProvider.overrideWithValue(DialogSshInteraction(rootNavigatorKey)),
          startupInfoProvider.overrideWithValue(const StartupInfo(databasePath: '/tmp/x.sqlite', version: '1.0.0')),
          releaseSourceProvider.overrideWithValue(const NoReleases()),
        ],
        child: const HanduLinkApp(initialLocation: '/dashboard'),
      ),
    );
    await settle(tester);
    return env;
  }

  testApp('the app opens, and Settings says why nothing can be saved and how to fix it', (tester) async {
    final env = await pumpWithoutKeyring(tester);
    expect(find.textContaining('could not start'), findsNothing);
    expect(find.text('Passwords cannot be saved'), findsOneWidget);

    // The status bar warning opens the settings that explain it.
    await tester.tap(find.text('Passwords cannot be saved'));
    await settle(tester);
    expect(find.text('Credential store unavailable'), findsOneWidget);
    expect(find.textContaining('KeePassXC'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('with the app lock on, the lock stays closed and offers no way around the passphrase', (tester) async {
    final env = await pumpWithoutKeyring(tester, settings: const AppSettings(appLockEnabled: true));
    expect(find.textContaining('is locked'), findsOneWidget);
    expect(find.textContaining('passphrase is missing'), findsNothing);
    expect(find.text('Turn off lock'), findsNothing);

    await tester.enterText(find.byType(TextField).last, 'anything');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await settle(tester);
    expect(find.text('Could not read the credential store. Try again.'), findsOneWidget);
    expect(find.textContaining('is locked'), findsOneWidget);
    expect(find.text('Turn off lock'), findsNothing);
    expect(ProviderScope.containerOf(rootNavigatorKey.currentContext!).read(appLockProvider).locked, isTrue);
    await finish(tester, env);
  });
}
