import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/common.dart' show IconAction, SettingRow;
import 'package:handu_link/core/utilities/cancellation.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/remote/command_runner.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/settings/biometric_unlock.dart';
import 'package:handu_link/features/settings/confirm_owner.dart';
import 'package:handu_link/features/snippets/multi_run/multi_run_dialog.dart';
import 'package:handu_link/features/snippets/multi_run/multi_run_service.dart';
import 'package:handu_link/features/terminal/history/history_providers.dart';
import 'package:handu_link/features/terminal/history/ui/history_settings.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show DestructiveButton, PrimaryButton, Switch;

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

final _at = DateTime(2026, 1, 2);

ConnectionProfile _server(String id, {String? group, ExecutionPolicy policy = ExecutionPolicy.approval}) =>
    ConnectionProfile(
      id: id,
      name: 'server-$id',
      host: '$id.lan',
      username: 'ops',
      groupId: group,
      executionPolicy: policy,
      createdAt: _at,
      updatedAt: _at,
    );

class _Runner implements CommandRunner {
  @override
  String get label => 'fake';

  @override
  Future<CommandResult> run(
    String command, {
    Duration timeout = const Duration(seconds: 30),
    CancellationToken? cancel,
    Elevation elevation = Elevation.none,
    String? input,
    int maxOutputBytes = 4 << 20,
  }) async => CommandResult(
    command: command,
    exitCode: command.contains('fail') ? 1 : 0,
    stdout: 'output of $command',
    stderr: '',
    duration: Duration.zero,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(loadAppFonts);

  group('Run on several servers', () {
    Future<TestEnv> openSnippets(WidgetTester tester, String command, {List<ConnectionProfile>? servers}) => pumpApp(
      tester,
      location: '/snippets',
      before: (env) async {
        await env.groups.upsert(const ConnectionGroup(id: 'prod', name: 'Production'));
        for (final s
            in servers ??
                [_server('a', group: 'prod'), _server('b', group: 'prod'), _server('c', group: 'prod'), _server('d')]) {
          await env.connections.upsert(s);
        }
        await env.snippets.upsert(
          CommandSnippet(id: 's', name: 'Clean cache', command: command, createdAt: _at, updatedAt: _at),
        );
      },
    );

    testWidgets('pick a group, review, and type the server count for a destructive command', (tester) async {
      final env = await openSnippets(tester, 'rm -rf /var/cache/app');
      await tester.tap(find.text('Run on…'));
      await settle(tester);
      expect(find.text('Run "Clean cache" on…'), findsOneWidget);
      expect(find.text('0 servers chosen'), findsOneWidget);
      await tester.tap(find.text('Production').first); // The group's button, above the list.
      await settle(tester);
      expect(find.text('3 servers chosen'), findsOneWidget);
      await tester.tap(find.text('Review…'));
      await settle(tester);

      expect(find.text('Run "Clean cache" on 3 servers?'), findsOneWidget);
      expect(find.textContaining('Potentially destructive'), findsOneWidget);
      DestructiveButton run() => tester.widget<DestructiveButton>(find.widgetWithText(DestructiveButton, 'Run on 3'));
      expect(run().onPressed, isNull);
      await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('multi-run-count')), matching: find.byType(EditableText)),
        '2',
      );
      await settle(tester);
      expect(run().onPressed, isNull);
      await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('multi-run-count')), matching: find.byType(EditableText)),
        '3',
      );
      await settle(tester);
      expect(run().onPressed, isNotNull);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      // Nothing ran and nothing was recorded.
      final events = await tester.runAsync(() => env.activity.watch(const ActivityFilter()).first);
      expect(events!.where((e) => e.action == 'snippet.multiRun'), isEmpty);
      await finish(tester, env);
    });

    testWidgets('servers whose policy refuses are shown and not counted', (tester) async {
      final env = await openSnippets(
        tester,
        'systemctl restart app',
        servers: [
          _server('a'),
          _server('b', policy: ExecutionPolicy.readOnly),
        ],
      );
      await tester.tap(find.text('Run on…'));
      await settle(tester);
      await tester.tap(find.text('server-a'));
      await tester.tap(find.text('server-b'));
      await settle(tester);
      await tester.tap(find.text('Review…'));
      await settle(tester);
      expect(find.text('Run "Clean cache" on 1 server?'), findsOneWidget);
      expect(find.textContaining('Will not run'), findsOneWidget);
      expect(find.textContaining('confirming approves'), findsOneWidget);
      expect(find.byKey(const ValueKey('multi-run-count')), findsNothing, reason: 'not destructive');
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      await finish(tester, env);
    });

    testWidgets('a policy and user taken from the group are what the picker shows and the review checks', (
      tester,
    ) async {
      final env = await pumpApp(
        tester,
        location: '/snippets',
        before: (env) async {
          await env.groups.upsert(const ConnectionGroup(id: 'locked', name: 'Locked'));
          await env.groupSettings.save(
            const GroupDefaults(groupId: 'locked', username: 'deployer', executionPolicy: ExecutionPolicy.readOnly),
          );
          await env.connections.upsert(_server('a'));
          // Stores the most open policy and user ops; the group says
          // read-only and deployer.
          await env.connections.upsert(
            _server(
              'b',
              group: 'locked',
              policy: ExecutionPolicy.standard,
            ).copyWith(inheritedFields: const {InheritableField.username, InheritableField.executionPolicy}),
          );
          await env.snippets.upsert(
            CommandSnippet(
              id: 's',
              name: 'Clean cache',
              command: 'systemctl restart app',
              createdAt: _at,
              updatedAt: _at,
            ),
          );
        },
      );
      await tester.tap(find.text('Run on…'));
      await settle(tester);
      expect(find.text('Read-only'), findsOneWidget, reason: "the group's policy, not the stored one");
      expect(find.textContaining('deployer@b.lan'), findsOneWidget);
      await tester.tap(find.text('server-a'));
      await tester.tap(find.text('server-b'));
      await settle(tester);
      await tester.tap(find.text('Review…'));
      await settle(tester);
      expect(find.text('Run "Clean cache" on 1 server?'), findsOneWidget);
      expect(find.textContaining('Will not run'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      await finish(tester, env);
    });

    testWidgets('results show each server, a summary, output and Re-run failed', (tester) async {
      final env = await pumpApp(tester);
      final s = MultiRunService(
        snippetName: 'Check',
        template: 'echo {{@name}}',
        profiles: [_server('ok'), _server('fail')],
        loadProfile: (id) async => _server(id),
        connect: (p) async => MultiRunLink(_Runner(), () async {}),
      );
      addTearDown(s.dispose);
      unawaited(showAppDialog<void>(rootNavigatorKey.currentContext!, (_) => MultiRunResults(service: s)));
      await tester.runAsync(() => s.start(approved: true));
      await settle(tester);
      expect(find.text('1 succeeded, 1 failed'), findsOneWidget);
      expect(find.text('Re-run failed'), findsOneWidget);
      await tester.tap(find.text('server-ok'));
      await settle(tester);
      expect(find.text('output of echo server-ok'), findsOneWidget);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Close'));
      await settle(tester);
      expect(find.text('1 succeeded, 1 failed'), findsNothing);
      await finish(tester, env);
    });
  });

  group('history settings', () {
    Future<(TestEnv, ProviderContainer)> openSettings(WidgetTester tester, AppSettings settings) async {
      final env = await pumpApp(
        tester,
        location: '/settings?section=terminal',
        // The whole Terminal section on one screen.
        size: const Size(1360, 4000),
        settings: settings,
        before: (env) => env.connections.upsert(_server('web')),
      );
      final container = ProviderScope.containerOf(tester.element(find.byType(TerminalProductivitySettings)));
      await tester.runAsync(() => container.read(commandHistoryProvider).record('web', 'uptime'));
      await settle(tester);
      return (env, container);
    }

    testWidgets('turning history on asks first and is off by default', (tester) async {
      final (env, container) = await openSettings(tester, const AppSettings());
      expect(container.read(settingsProvider).commandHistoryEnabled, isFalse);
      await tester.tap(
        find.descendant(of: find.widgetWithText(SettingRow, 'Remember typed commands'), matching: find.byType(Switch)),
      );
      await settle(tester);
      expect(find.text('Turn on command history?'), findsOneWidget);
      await tester.tap(find.text('Turn on'));
      await settle(tester);
      expect(container.read(settingsProvider).commandHistoryEnabled, isTrue);
      await finish(tester, env);
    });

    testWidgets('Clear all deletes every command and the key, after saying so', (tester) async {
      final (env, container) = await openSettings(
        tester,
        const AppSettings(commandHistoryEnabled: true, commandHistoryServers: ['web']),
      );
      expect(await tester.runAsync(() => env.commandHistory.count()), 1);
      expect(find.text('server-web'), findsOneWidget, reason: 'listed with its count');
      await tester.tap(find.text('Clear all history…'));
      await settle(tester);
      expect(find.text(clearAllHistoryMessage), findsOneWidget);
      await tester.tap(find.text('Clear all'));
      await settle(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await settle(tester);
      expect(await tester.runAsync(() => env.commandHistory.count()), 0);
      expect(await tester.runAsync(() => env.secrets.read(CredentialVault.commandHistoryKeyRef)), isNull);
      await finish(tester, env);
    });

    for (final delete in [false, true]) {
      testWidgets('Stop remembering asks about the remembered commands and '
          '${delete ? 'deletes them' : 'keeps them reachable'}', (tester) async {
        final (env, container) = await openSettings(
          tester,
          const AppSettings(commandHistoryEnabled: true, commandHistoryServers: ['web']),
        );
        await tester.tap(find.text('Stop remembering'));
        await settle(tester);
        expect(find.text('Stop remembering commands on server-web?'), findsOneWidget);
        await tester.tap(find.text(delete ? 'Delete them' : 'Keep them'));
        await settle(tester);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await settle(tester);
        expect(container.read(settingsProvider).commandHistoryServers, isEmpty);
        expect(container.read(historyStateProvider('web')), HistoryState.off);
        expect(await tester.runAsync(() => env.commandHistory.count()), delete ? 0 : 1);
        if (!delete) {
          // Still listed, so it can be cleared on its own later.
          expect(find.text('1 remembered earlier · no longer remembering'), findsOneWidget);
          expect(find.text('Stop remembering'), findsNothing);
          await tester.tap(find.text('Clear'));
          await settle(tester);
          await tester.tap(find.text('Clear').last);
          await settle(tester);
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await settle(tester);
          expect(await tester.runAsync(() => env.commandHistory.count()), 0);
          expect(find.text('server-web'), findsNothing);
        }
        await finish(tester, env);
      });
    }

    testWidgets('with the app lock on, Clear all needs the passphrase; cancelling keeps the history', (tester) async {
      final (env, container) = await openSettings(
        tester,
        const AppSettings(commandHistoryEnabled: true, commandHistoryServers: ['web']),
      );
      // Turned on after start, so the app is not locked now.
      unawaited(container.read(settingsProvider.notifier).update((s) => s.copyWith(appLockEnabled: true)));
      await settle(tester);
      await tester.tap(find.text('Clear all history…'));
      await settle(tester);
      await tester.tap(find.text('Clear all'));
      await settle(tester);
      expect(find.text('Enter your app passphrase'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await settle(tester);
      expect(await tester.runAsync(() => env.commandHistory.count()), 1);
      expect(await tester.runAsync(() => env.secrets.read(CredentialVault.commandHistoryKeyRef)), isNotNull);
      await finish(tester, env);
    });

    for (final passes in [true, false]) {
      testWidgets('with biometric unlock on, Clear all asks for the biometric check '
          '${passes ? 'and clears' : 'first, then the passphrase'}', (tester) async {
        const passphrase = 'correct horse battery';
        final reasons = <String>[];
        final env = await pumpApp(
          tester,
          location: '/settings?section=terminal',
          size: const Size(1360, 4000),
          settings: const AppSettings(
            commandHistoryEnabled: true,
            commandHistoryServers: ['web'],
            appLockEnabled: true,
            appLockBiometric: true,
          ),
          before: (env) async {
            await env.connections.upsert(_server('web'));
            await AppLockVault(env.secrets).setPassphrase(passphrase);
            // The setting counts only with its wrapped key in the store.
            await env.secrets.write(
              CredentialVault.appLockBiometricRef,
              await BiometricKeyWrap.seal(passphrase: passphrase, enrollment: null, deviceCredential: false),
            );
          },
          overrides: [
            biometricCheckProvider.overrideWithValue((reason) async {
              reasons.add(reason);
              return passes;
            }),
          ],
        );
        final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
        await tester.runAsync(() => container.read(appLockProvider.notifier).unlock(passphrase));
        await settle(tester);
        await tester.runAsync(() => container.read(commandHistoryProvider).record('web', 'uptime'));
        await settle(tester);
        expect(await tester.runAsync(() => env.commandHistory.count()), 1);
        await tester.tap(find.text('Clear all history…'));
        await settle(tester);
        await tester.tap(find.text('Clear all'));
        await settle(tester);
        expect(reasons, ['Clear all command history']);
        if (passes) {
          expect(find.text('Enter your app passphrase'), findsNothing);
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await settle(tester);
          expect(await tester.runAsync(() => env.commandHistory.count()), 0);
        } else {
          // A failed check falls back to the passphrase; cancelling keeps
          // everything.
          expect(find.text('Enter your app passphrase'), findsOneWidget);
          await tester.tap(find.text('Cancel').last);
          await settle(tester);
          expect(await tester.runAsync(() => env.commandHistory.count()), 1);
        }
        await finish(tester, env);
      });
    }

    testWidgets('ignore patterns are added and removed', (tester) async {
      final (env, container) = await openSettings(tester, const AppSettings());
      final field = find.descendant(
        of: find.byKey(const ValueKey('history-pattern')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(field, 'mysql');
      await tester.tap(find.text('Add'));
      await settle(tester);
      expect(container.read(settingsProvider).commandHistoryIgnorePatterns, ['mysql']);
      await tester.tap(find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Remove mysql'));
      await settle(tester);
      expect(container.read(settingsProvider).commandHistoryIgnorePatterns, isEmpty);
      await finish(tester, env);
    });
  });

  test('the Clear all wording names what it does and what it cannot reach', () {
    expect(clearAllHistoryMessage, contains('key'));
    expect(clearAllHistoryMessage, contains('cannot be undone'));
    expect(clearAllHistoryMessage, contains('not touched'));
  });
}
