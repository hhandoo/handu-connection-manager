import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/app/app.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/features/settings/ui/settings_page.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/known_hosts.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ui/dialog_ssh_interaction.dart';
import 'package:handu_link/shared/widgets/common.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  // Tests default to Android, where shadcn_flutter scales everything up.
  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  /// Cmd+key on macOS, Ctrl+Shift+key (or Ctrl+key) elsewhere. The key map
  /// follows the machine the tests run on, not the test's target platform.
  Future<void> pressShortcut(WidgetTester tester, LogicalKeyboardKey key, {bool shift = true}) async {
    final modifiers = PlatformInfo.isMacOS
        ? [LogicalKeyboardKey.metaLeft]
        : [LogicalKeyboardKey.controlLeft, if (shift) LogicalKeyboardKey.shiftLeft];
    for (final m in modifiers) {
      await tester.sendKeyDownEvent(m);
    }
    await tester.sendKeyEvent(key);
    for (final m in modifiers.reversed) {
      await tester.sendKeyUpEvent(m);
    }
  }

  for (final (name, size) in [('default', const Size(1360, 860)), ('minimum', const Size(960, 600))]) {
    for (final data in [false, true]) {
      testApp('every page renders at $name size ${data ? 'with data' : 'empty'}', (tester) async {
        final theme = data ? ThemePreference.light : ThemePreference.dark;
        final env = await pumpApp(
          tester,
          data: data,
          size: size,
          settings: AppSettings(themePreference: theme),
        );
        for (final d in AppDestination.values) {
          rootNavigatorKey.currentContext!.go(d.path);
          await settle(tester);
          final error = tester.takeException();
          expect(error, isNull, reason: '${d.path} at $size: $error');
          expectNoOverflow(tester, reason: '${d.path} at $size');
        }
        for (final s in SettingsSection.values.map((s) => s.name)) {
          rootNavigatorKey.currentContext!.go('/settings?section=$s');
          await settle(tester);
          final error = tester.takeException();
          expect(error, isNull, reason: 'settings/$s at $size: $error');
        }
        await finish(tester, env);
      });
    }
  }

  test('the sidebar highlights the page that is open', () {
    for (final d in AppDestination.values) {
      expect(AppDestination.fromLocation(d.path), d);
      expect(AppDestination.fromLocation('${d.path}?x=1'), d);
    }
    expect(AppDestination.fromLocation('/nowhere'), AppDestination.dashboard);
  });

  testApp('connections list can be searched', (tester) async {
    final env = await pumpApp(tester, data: true, location: '/connections');
    expect(find.text('server-1'), findsWidgets);
    final search = find.descendant(of: find.byType(Navigator).last, matching: find.byType(TextField)).first;
    await tester.enterText(search, 'server-17');
    await settle(tester);
    expect(find.text('server-17'), findsWidgets);
    expect(find.text('server-1'), findsNothing);
    await finish(tester, env);
  });

  testApp('a connection can be created from the editor and is validated', (tester) async {
    final env = await pumpApp(tester, location: '/connections');
    await pressShortcut(tester, LogicalKeyboardKey.keyN);
    await settle(tester);
    Finder field(String label) => find.descendant(
      of: find.ancestor(of: find.textContaining(label), matching: find.byType(LabeledField)).first,
      matching: find.byType(TextField),
    );
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Host is required.'), findsOneWidget);
    // A pattern would become a Known Hosts entry that matches other hosts.
    await tester.enterText(field('Host').first, '*,x.attacker.tld');
    await tester.enterText(field('Username').first, 'alice');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.textContaining('is not a valid host name or address'), findsOneWidget);
    expect(await tester.runAsync(env.connections.getAll), isEmpty);
    await tester.enterText(field('Host').first, 'new.example.com');
    await tester.enterText(field('Username').first, 'alice');
    await tester.tap(find.text('Save'));
    await settle(tester);
    final saved = (await tester.runAsync(env.connections.getAll))!.single;
    expect((saved.host, saved.username, saved.name, saved.port), ('new.example.com', 'alice', 'new.example.com', 22));
    expect(find.text('new.example.com'), findsWidgets);
    expect(tester.takeException(), isNull);
    await finish(tester, env);
  });

  testApp('forwards that listen on all interfaces are marked in the list', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/forwarding',
      before: (env) async {
        await env.connections.upsert(
          ConnectionProfile(id: 'c', name: 'srv', host: 'srv.example', username: 'u', createdAt: at, updatedAt: at),
        );
        for (final (id, bind) in [('open', '0.0.0.0'), ('closed', '127.0.0.1')]) {
          await env.forwards.upsert(
            PortForwardRule(
              id: id,
              connectionId: 'c',
              name: id,
              type: ForwardType.dynamic,
              bindHost: bind,
              bindPort: id == 'open' ? 1080 : 1081,
              createdAt: at,
            ),
          );
        }
      },
    );
    expect(find.text('open'), findsOneWidget);
    expect(find.text('closed'), findsOneWidget);
    expect(find.text('All interfaces'), findsOneWidget);
    expectNoOverflow(tester);
    await finish(tester, env);
  });

  testApp('the editor sets which commands the app may run on a server', (tester) async {
    final env = await pumpApp(tester, data: true, location: '/connections?id=c1');
    expect(find.text('App commands'), findsOneWidget);
    expect(find.text('Ask before changes'), findsOneWidget, reason: 'the standard for saved connections');
    await tester.tap(find.widgetWithText(OutlineButton, 'Edit'));
    await settle(tester);

    final inDialog = find.descendant(of: find.byType(AppDialog), matching: find.text('Ask before changes'));
    await tester.ensureVisible(inDialog);
    await settle(tester);
    await tester.tap(inDialog);
    await settle(tester);
    await tester.tap(find.text('Read-only').last);
    await settle(tester);
    expect(find.textContaining('Only commands known to be read-only run'), findsOneWidget);
    expectNoOverflow(tester);
    await tester.tap(find.text('Save'));
    await settle(tester);

    final saved = (await tester.runAsync(() => env.connections.getById('c1')))!;
    expect(saved.executionPolicy, ExecutionPolicy.readOnly);
    expect(find.text('Read-only'), findsOneWidget, reason: 'the details show the new policy');
    await finish(tester, env);
  });

  testApp('terminal profiles can be created and edited separately from the default', (tester) async {
    final env = await pumpApp(tester, location: '/settings?section=terminal');
    await tester.tap(find.text('New profile'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Big text');
    await tester.tap(find.text('Create'));
    await settle(tester);
    expect(find.text('Big text'), findsWidgets);
    final row = find.ancestor(of: find.text('Font size'), matching: find.byType(SettingRow));
    final size = find.descendant(of: row, matching: find.byType(TextField));
    await tester.enterText(size, '20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    final profile = (await tester.runAsync(env.terminalProfiles.getAll))!.single;
    expect((profile.name, profile.fontSize), ('Big text', 20));
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    expect(container.read(settingsProvider).terminal.fontSize, const AppSettings().terminal.fontSize);
    expect(tester.takeException(), isNull);
    await finish(tester, env);
  });

  testApp('about page credits the developer and lists licences', (tester) async {
    // Flutter leaves the real notices out of widget tests.
    LicenseRegistry.addLicense(
      () => Stream.value(const LicenseEntryWithLineBreaks(['sample_package'], 'Copyright Sample')),
    );
    addTearDown(LicenseRegistry.reset);
    final env = await pumpApp(tester, location: '/settings?section=about');
    expect(find.text('handuLINK'), findsWidgets);
    expect(find.textContaining('Version 1.0.0'), findsOneWidget);
    expect(find.text('Licensed under the Apache License 2.0'), findsOneWidget);
    expect(find.text('github.com/hhandoo/handu-link'), findsOneWidget);
    expect(find.text('Licence'), findsOneWidget);
    expect(find.text('github.com/hhandoo/handu-link/blob/main/LICENSE'), findsOneWidget);
    expect(find.text('Developed by Harsh Handoo'), findsOneWidget);
    expect(find.text('github.com/hhandoo'), findsOneWidget);
    expect(find.text('handoo.harsh@gmail.com'), findsOneWidget);
    await tester.ensureVisible(find.text('Open-source licences'));
    await settle(tester);
    await tester.tap(find.text('Open-source licences'));
    await settle(tester);
    expect(find.byType(AppDialog), findsOneWidget);
    expect(find.descendant(of: find.byType(AppDialog), matching: find.text('Copyright Sample')), findsOneWidget);
    // The app's own licence comes first.
    expect(find.descendant(of: find.byType(AppDialog), matching: find.text('handuLINK')), findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppDialog), matching: find.textContaining('Apache License, Version 2.0')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await finish(tester, env);
  });

  testApp('command palette opens from the keyboard, filters and navigates', (tester) async {
    final env = await pumpApp(tester, data: true);
    await pressShortcut(tester, LogicalKeyboardKey.keyK, shift: false);
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'known hosts');
    await settle(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.path, '/known-hosts');
    await finish(tester, env);
  });

  group('host key dialog', () {
    HostKeyPromptRequest request(HostKeyStatus status) => HostKeyPromptRequest(
      host: 'h.example',
      port: 2222,
      keyType: 'ssh-ed25519',
      fingerprint: 'SHA256:NEW',
      status: status,
      previous: status != HostKeyStatus.unknown
          ? [
              KnownHost(
                id: 'k',
                hostPattern: '[h.example]:2222',
                keyType: status == HostKeyStatus.changed ? 'ssh-ed25519' : 'ecdsa-sha2-nistp256',
                fingerprint: 'SHA256:OLD',
                createdAt: at,
              ),
            ]
          : const [],
    );

    testApp('changed key: prominent warning, both fingerprints, no connect-once', (tester) async {
      final env = await pumpApp(tester);
      final answer = DialogSshInteraction(rootNavigatorKey).confirmHostKey(request(HostKeyStatus.changed));
      await settle(tester);
      expect(find.textContaining('Warning:'), findsOneWidget);
      expect(find.textContaining('SHA256:OLD'), findsOneWidget);
      expect(find.textContaining('SHA256:NEW'), findsOneWidget);
      expect(find.text('Connect once'), findsNothing);
      // Enter/Escape must never accept the new key.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      if (find.text('Abort connection').evaluate().isNotEmpty) await tester.tap(find.text('Abort connection'));
      await settle(tester);
      expect(await answer, HostKeyDecision.reject);
      await finish(tester, env);
    });

    testApp('new key type: the same warning as a changed key, no connect-once, no default trust', (tester) async {
      final env = await pumpApp(tester);
      final answer = DialogSshInteraction(rootNavigatorKey).confirmHostKey(request(HostKeyStatus.newKeyType));
      await settle(tester);
      expect(find.textContaining('Warning:'), findsOneWidget);
      expect(find.textContaining('SHA256:OLD'), findsOneWidget);
      expect(find.textContaining('SHA256:NEW'), findsOneWidget);
      expect(find.text('Connect once'), findsNothing);
      expect(find.text('Trust & connect'), findsNothing);
      expect(
        find.ancestor(of: find.text('Trust new key & connect'), matching: find.byType(PrimaryButton)),
        findsNothing,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      if (find.text('Abort connection').evaluate().isNotEmpty) await tester.tap(find.text('Abort connection'));
      await settle(tester);
      expect(await answer, HostKeyDecision.reject);
      await finish(tester, env);
    });

    testApp('new key type can still be trusted deliberately', (tester) async {
      final env = await pumpApp(tester);
      final answer = DialogSshInteraction(rootNavigatorKey).confirmHostKey(request(HostKeyStatus.newKeyType));
      await settle(tester);
      await tester.tap(find.text('Trust new key & connect'));
      await settle(tester);
      expect(await answer, HostKeyDecision.trust);
      await finish(tester, env);
    });

    testApp('unknown key can be trusted explicitly', (tester) async {
      final env = await pumpApp(tester);
      final answer = DialogSshInteraction(rootNavigatorKey).confirmHostKey(request(HostKeyStatus.unknown));
      await settle(tester);
      await tester.tap(find.text('Trust & connect'));
      await settle(tester);
      expect(await answer, HostKeyDecision.trust);
      await finish(tester, env);
    });
  });

  testApp('app lock covers the app and opens only with the passphrase', (tester) async {
    final env = await pumpApp(
      tester,
      settings: const AppSettings(appLockEnabled: true),
      before: (env) => AppLockVault(env.secrets).setPassphrase('open sesame'),
    );
    expect(find.textContaining('is locked'), findsOneWidget);
    Future<void> attempt(String pass) async {
      await tester.enterText(find.byType(TextField).last, pass);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
      await settle(tester);
    }

    await attempt('wrong');
    expect(find.text('Incorrect passphrase.'), findsOneWidget);
    expect(find.textContaining('is locked'), findsOneWidget);
    await attempt('open sesame');
    expect(find.textContaining('is locked'), findsNothing);
    await finish(tester, env);
  });
}
