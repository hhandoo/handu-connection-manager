import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/app/startup_failure.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/sftp/file_source.dart';
import 'package:handu_link/features/sftp/ui/file_pane.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/lock_fakes.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  const passphrase = 'open sesame';
  const lockOn = AppSettings(appLockEnabled: true);
  Future<void> setPassphrase(TestEnv env) => AppLockVault(env.secrets).setPassphrase(passphrase);
  final locked = find.textContaining('is locked');
  final missing = find.textContaining('passphrase is missing');

  ProviderContainer containerOf(WidgetTester tester) => ProviderScope.containerOf(rootNavigatorKey.currentContext!);

  Future<void> attempt(WidgetTester tester, String pass) async {
    await tester.enterText(find.byType(TextField).last, pass);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await settle(tester);
  }

  testApp('a missing passphrase opens nothing; turning the lock off asks first', (tester) async {
    final env = await pumpApp(tester, settings: lockOn);
    expect(locked, findsOneWidget);
    expect(missing, findsOneWidget);
    expect(find.text('Unlock'), findsNothing, reason: 'nothing to type a passphrase into');
    expect(find.text('Quit'), findsOneWidget);

    await tester.tap(find.text('Turn off lock'));
    await settle(tester);
    expect(find.textContaining('Anyone using this device'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(missing, findsOneWidget);
    expect(containerOf(tester).read(settingsProvider).appLockEnabled, isTrue);

    await tester.tap(find.text('Turn off lock'));
    await settle(tester);
    await tester.tap(find.text('Turn off'));
    await settle(tester);
    expect(locked, findsNothing);
    expect(containerOf(tester).read(settingsProvider).appLockEnabled, isFalse);
    expect(await env.settings.read(settingsKey), contains('"appLockEnabled":false'), reason: 'saved');
    await finish(tester, env);
  });

  testApp('with a session open, a missing passphrase only offers to quit', (tester) async {
    final env = await pumpApp(tester, settings: lockOn, overrides: [workspaceProvider.overrideWith(OneTabOpen.new)]);
    expect(missing, findsOneWidget);
    expect(find.textContaining('Quit to close the open sessions'), findsOneWidget);
    expect(find.text('Quit'), findsOneWidget);
    expect(find.text('Turn off lock'), findsNothing);
    await finish(tester, env);
  });

  testApp('a credential store error does not leave the lock screen stuck', (tester) async {
    final store = FlakySecretStore()..failing = true;
    final env = await pumpApp(
      tester,
      settings: lockOn,
      before: (_) => AppLockVault(store.inner).setPassphrase(passphrase),
      overrides: [appLockVaultProvider.overrideWithValue(AppLockVault(store))],
    );
    expect(locked, findsOneWidget);
    expect(missing, findsNothing, reason: 'unreadable is not missing');

    await attempt(tester, passphrase);
    expect(find.text('Could not read the credential store. Try again.'), findsOneWidget);
    expect(locked, findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField).last).enabled, isTrue);
    expect(find.text('Unlock'), findsOneWidget, reason: 'not stuck on "Checking…"');

    store.failing = false;
    await attempt(tester, passphrase);
    expect(locked, findsNothing);
    await finish(tester, env);
  });

  testApp('a passphrase found missing only once the store answers opens nothing', (tester) async {
    final store = FlakySecretStore()..failing = true;
    final env = await pumpApp(
      tester,
      settings: lockOn,
      overrides: [appLockVaultProvider.overrideWithValue(AppLockVault(store))],
    );
    expect(missing, findsNothing);
    store.failing = false;
    await attempt(tester, 'anything');
    expect(missing, findsOneWidget);
    expect(find.text('Incorrect passphrase.'), findsNothing);
    expect(locked, findsOneWidget);
    await finish(tester, env);
  });

  testApp('toasts wait while the app is locked', (tester) async {
    final env = await pumpApp(tester, settings: lockOn, before: setPassphrase);
    final context = rootNavigatorKey.currentContext!;
    const news = 'SFTP disconnected: host-1.example.com';
    showError(context, AppException(FailureKind.disconnected, news));
    await settle(tester);
    expect(locked, findsOneWidget);
    expect(find.text(news), findsNothing);

    await tester.runAsync(() => containerOf(tester).read(appLockProvider.notifier).unlock(passphrase));
    await settle(tester);
    expect(locked, findsNothing);
    expect(find.text(news), findsOneWidget, reason: 'shown once unlocked');

    // One on screen is hidden when the app locks.
    containerOf(tester).read(appLockProvider.notifier).lock();
    await settle(tester);
    expect(locked, findsOneWidget);
    expect(find.text(news), findsNothing);
    await finish(tester, env);
  });

  testApp('nothing under the lock screen is drawn or animated, and it is all there once unlocked', (tester) async {
    final env = await pumpApp(tester, settings: lockOn, before: setPassphrase);
    await tester.runAsync(() => containerOf(tester).read(appLockProvider.notifier).unlock(passphrase));
    await settle(tester);
    final page = find.byType(Navigator).first;
    final before = tester.state(page);
    expect(TickerMode.valuesOf(tester.element(page)).enabled, isTrue);

    containerOf(tester).read(appLockProvider.notifier).lock();
    await settle(tester);
    expect(locked, findsOneWidget);
    expect(find.byType(Navigator), findsNothing, reason: 'not drawn');
    expect(find.byType(Navigator, skipOffstage: false), findsWidgets, reason: 'but kept');
    final under = tester.element(find.byType(Navigator, skipOffstage: false).first);
    expect(TickerMode.valuesOf(under).enabled, isFalse, reason: 'and not animated');

    await tester.runAsync(() => containerOf(tester).read(appLockProvider.notifier).unlock(passphrase));
    await settle(tester);
    expect(tester.state(page), same(before));
    expect(TickerMode.valuesOf(tester.element(page)).enabled, isTrue);
    await finish(tester, env);
  });

  Future<void> leaveAndReturn(WidgetTester tester) async {
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
  }

  testApp('a desktop does not lock when minimized', (tester) async {
    final env = await pumpApp(tester, settings: lockOn, before: setPassphrase);
    await attempt(tester, passphrase);
    expect(locked, findsNothing);
    await leaveAndReturn(tester);
    expect(locked, findsNothing);
    await finish(tester, env);
  });

  testWidgets('a phone locks as soon as the app leaves the screen', (tester) async {
    PlatformInfo.debugIsAndroid = true;
    addTearDown(() => PlatformInfo.debugIsAndroid = null);
    final env = await pumpApp(
      tester,
      size: const Size(360, 740),
      pixelRatio: 3,
      settings: lockOn,
      before: setPassphrase,
    );
    await attempt(tester, passphrase);
    expect(locked, findsNothing);
    await leaveAndReturn(tester);
    expect(locked, findsOneWidget);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testApp('secret prompts keep the keyboard from learning what is typed', (tester) async {
    final env = await pumpApp(tester);
    final context = rootNavigatorKey.currentContext!;
    Future<EditableText> prompt({required bool obscure}) async {
      final answer = promptText(context, title: 'Prompt', label: 'Value', obscure: obscure);
      await settle(tester);
      final field = tester.widget<EditableText>(find.byType(EditableText).last);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(await answer, isNull);
      return field;
    }

    final secret = await prompt(obscure: true);
    expect(secret.obscureText, isTrue);
    expect(secret.autocorrect, isFalse);
    expect(secret.enableSuggestions, isFalse);
    expect(secret.enableIMEPersonalizedLearning, isFalse);

    final plain = await prompt(obscure: false);
    expect(plain.autocorrect, isTrue);
    expect(plain.enableSuggestions, isTrue);
    expect(plain.enableIMEPersonalizedLearning, isTrue);
    await finish(tester, env);
  });

  testApp('files dropped on a locked window do not reach the SFTP pane', (tester) async {
    final dir = Directory.systemTemp.createTempSync('drop_target');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/a.txt').writeAsStringSync('a');
    final env = TestEnv();
    final dropped = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(env.db), secretStoreProvider.overrideWithValue(env.secrets)],
        child: ShadcnApp(
          theme: AppTheme.build(const AppSettings(), Brightness.dark),
          home: Scaffold(
            child: FilePane(
              title: 'REMOTE',
              source: LocalFileSource(startPath: dir.path),
              onTransfer: (_) async {},
              onOsDrop: (paths, _) async => dropped.addAll(paths),
            ),
          ),
        ),
      ),
    );
    // The folder is read with real file I/O.
    for (var i = 0; i < 20 && find.text('a.txt').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.text('a.txt'), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(find.byType(FilePane)));

    Future<void> drop(String path) async {
      final at = tester.getCenter(find.byType(DropTarget));
      Future<void> send(String method, Object? args) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'desktop_drop',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
      await send('entered', [at.dx, at.dy]);
      await send('performOperation', [path]);
      await tester.pump();
    }

    await drop('/tmp/unlocked.txt');
    expect(dropped, ['/tmp/unlocked.txt']);

    await container.read(settingsProvider.notifier).update((s) => s.copyWith(appLockEnabled: true));
    container.read(appLockProvider.notifier).lock();
    await tester.pump();
    expect(tester.widget<DropTarget>(find.byType(DropTarget)).enable, isFalse);
    await drop('/tmp/locked.txt');
    expect(dropped, ['/tmp/unlocked.txt'], reason: 'nothing dropped while locked');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(env.dispose);
  });

  testApp('without a keyring, the startup failure screen says what to install', (tester) async {
    const message = 'No system keyring is available. Install and start GNOME Keyring or KWallet.';
    await tester.pumpWidget(StartupFailureApp(error: AppException(FailureKind.secureStorageUnavailable, message)));
    await tester.pump();
    expect(find.text(message), findsOneWidget);
    expect(find.text('Your data has not been changed.'), findsOneWidget);
    expect(find.textContaining('older version'), findsNothing);
  });
}
