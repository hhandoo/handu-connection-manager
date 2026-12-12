import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_connection_manager/shared/dialogs/app_dialogs.dart';
import 'package:handu_connection_manager/app/app.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/core/platform/platform_info.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/domain/services/known_hosts.dart';
import 'package:handu_connection_manager/features/settings/app_lock.dart';
import 'package:handu_connection_manager/features/ssh/ssh_interaction.dart';
import 'package:handu_connection_manager/features/ssh/ui/dialog_ssh_interaction.dart';
import 'package:handu_connection_manager/features/terminal/workspace_controller.dart';
import 'package:handu_connection_manager/shared/widgets/common.dart';

import '../support/fonts.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(loadAppFonts);

  // Tests default to Android, where shadcn_flutter scales everything up.
  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  final at = DateTime(2026, 1, 2);

  Future<void> seed(TestEnv env) async {
    await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Production'));
    final cred = await env.vault.savePassword(
      label: 'Deploy password',
      username: 'deploy',
      password: 'S3cret-Passw0rd',
    );
    for (var i = 0; i < 30; i++) {
      await env.connections.upsert(
        ConnectionProfile(
          id: 'c$i',
          name: i == 0
              ? 'A very long connection name that must be ellipsised instead of overflowing its row'
              : 'server-$i',
          host: 'host-$i.example.com',
          username: 'deploy',
          groupId: i.isEven ? 'g' : null,
          credentialId: cred.id,
          tags: const ['web', 'eu', 'long-tag-name-number-three'],
          favorite: i < 3,
          environment: EnvironmentTag.values[i % EnvironmentTag.values.length],
          createdAt: at,
          updatedAt: at,
          lastConnectedAt: at,
        ),
      );
    }
    await env.history.add(
      SessionHistoryEntry(
        id: 'h',
        connectionId: 'c1',
        host: 'host-1',
        port: 22,
        username: 'u',
        startedAt: at,
        outcome: SessionOutcome.failed,
        errorMessage: 'Timed out',
      ),
    );
    await env.forwards.upsert(
      PortForwardRule(
        id: 'f',
        connectionId: 'c1',
        type: ForwardType.local,
        bindPort: 8080,
        targetHost: 'db.internal',
        targetPort: 5432,
        createdAt: at,
      ),
    );
    await env.snippets.upsert(
      CommandSnippet(
        id: 's',
        name: 'Disk usage',
        command: 'df -h {{path:/}}',
        folder: 'Ops',
        createdAt: at,
        updatedAt: at,
      ),
    );
    await env.knownHosts.add(
      KnownHost(
        id: 'k',
        hostPattern: 'host-1.example.com',
        keyType: 'ssh-ed25519',
        fingerprint: 'SHA256:AAAA',
        createdAt: at,
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<TestEnv> pumpApp(
    WidgetTester tester, {
    bool data = false,
    Size size = const Size(1360, 860),
    String location = '/dashboard',
    AppSettings settings = const AppSettings(),
    Future<void> Function(TestEnv env)? before,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final env = TestEnv();
    await tester.runAsync(() async {
      if (data) await seed(env);
      await before?.call(env);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          secretStoreProvider.overrideWithValue(env.secrets),
          initialSettingsProvider.overrideWithValue(settings),
          sshInteractionProvider.overrideWithValue(DialogSshInteraction(rootNavigatorKey)),
          startupInfoProvider.overrideWithValue(const StartupInfo(databasePath: '/tmp/x.sqlite', version: '1.0.0')),
        ],
        child: HanduConnectionManagerApp(initialLocation: location),
      ),
    );
    await settle(tester);
    return env;
  }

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

  Future<void> finish(WidgetTester tester, TestEnv env) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(env.dispose);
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
        }
        for (final s in [
          'general',
          'appearance',
          'terminal',
          'ssh',
          'security',
          'data',
          'diagnostics',
          'shortcuts',
          'about',
        ]) {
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
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduConnectionManagerApp)));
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
    expect(find.text('Developed by Harsh Handoo'), findsOneWidget);
    expect(find.text('github.com/hhandoo'), findsOneWidget);
    expect(find.text('handoo.harsh@gmail.com'), findsOneWidget);
    await tester.tap(find.text('Open-source licences'));
    await settle(tester);
    expect(find.byType(AppDialog), findsOneWidget);
    expect(find.descendant(of: find.byType(AppDialog), matching: find.text('Copyright Sample')), findsOneWidget);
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
      previous: status == HostKeyStatus.changed
          ? [
              KnownHost(
                id: 'k',
                hostPattern: '[h.example]:2222',
                keyType: 'ssh-ed25519',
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
      expect(find.textContaining('WARNING'), findsOneWidget);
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
