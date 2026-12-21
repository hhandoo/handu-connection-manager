import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/history/history_providers.dart';
import 'package:handu_link/features/terminal/terminal_session.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';

import '../support/app_harness.dart';
import '../support/fake_terminal.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

final _at = DateTime(2026, 1, 2);

const _historyOn = AppSettings(commandHistoryEnabled: true, commandHistoryServers: ['web']);

/// The terminal pane with autocomplete and history, through the real app.
void main() {
  setUpAll(loadAppFonts);
  setUp(() => PlatformInfo.debugIsMacOS = false);
  tearDown(() => PlatformInfo.debugIsMacOS = null);

  late FakeShell shell;
  var echoed = 0;

  /// The shell echoes what was typed since the last call, as a real one does.
  Future<void> echo(WidgetTester tester) async {
    final all = shell.sent.toString();
    final fresh = all.substring(echoed);
    echoed = all.length;
    final out = StringBuffer();
    for (final ch in fresh.split('')) {
      if (ch == '\r') {
        out.write('\r\n');
      } else if (ch == '\x7f') {
        out.write('\b \b');
      } else if (ch.codeUnitAt(0) >= 0x20) {
        out.write(ch);
      }
    }
    if (out.isNotEmpty) shell.print(out.toString());
    await settle(tester);
  }

  /// Lets work that needs real time finish (decrypting the history), then
  /// draws.
  Future<void> realWork(WidgetTester tester) async {
    await settle(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await settle(tester);
  }

  Future<void> typeText(WidgetTester tester, TerminalSession s, String text) async {
    for (final ch in text.split('')) {
      s.terminal.textInput(ch);
    }
    await settle(tester);
    await echo(tester);
    await realWork(tester);
  }

  Future<void> ctrlSpace(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await realWork(tester);
  }

  /// A terminal on the saved server "web", connected to a fake shell, at a
  /// prompt.
  Future<(TestEnv, ProviderContainer, TerminalSession)> open(
    WidgetTester tester, {
    AppSettings settings = _historyOn,
    List<String> remembered = const [],
  }) async {
    final env = await pumpApp(
      tester,
      location: '/terminal',
      settings: settings,
      overrides: [sshConnectorProvider.overrideWithValue(FakeConnector()..hold = true)],
      before: (env) async {
        await env.connections.upsert(
          ConnectionProfile(id: 'web', name: 'web', host: 'web.lan', username: 'u', createdAt: _at, updatedAt: _at),
        );
        await env.snippets.upsert(
          CommandSnippet(id: 'df', name: 'Disk usage', command: 'df -h', createdAt: _at, updatedAt: _at),
        );
      },
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    await tester.runAsync(() async {
      for (final c in remembered) {
        await container.read(commandHistoryProvider).record('web', c);
      }
    });
    final session = container
        .read(workspaceProvider.notifier)
        .openTarget(const SshTarget(profileId: 'web', label: 'web', host: 'web.lan', username: 'u'));
    await settle(tester);
    final conn = FakeConnection(const SshTarget(profileId: 'web', label: 'web', host: 'web.lan', username: 'u'));
    unawaited(session.start(reuse: conn));
    await settle(tester);
    expect(session.status, TerminalStatus.connected);
    shell = conn.shells.single;
    echoed = 0;
    shell.print(r'u@web:~$ ');
    await settle(tester);
    return (env, container, session);
  }

  String sent() => shell.sent.toString();

  group('autocomplete', () {
    testWidgets('Ctrl+Space, Down, Enter puts the suggestion on the line without running it', (tester) async {
      final (env, _, s) = await open(tester, remembered: ['git status', 'git pull']);
      await typeText(tester, s, 'git');
      expect(find.text('git pull'), findsNothing, reason: 'When I ask: nothing until asked');
      await ctrlSpace(tester);
      expect(find.text('git pull'), findsOneWidget);
      expect(find.text('git status'), findsOneWidget);
      expect(sent(), 'git', reason: 'showing suggestions sends nothing');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(sent(), anyOf('git status', 'git pull'));
      expect(sent(), isNot(contains('\r')));
      expect(find.text('git pull'), findsNothing, reason: 'the list closed');
      await finish(tester, env);
    });

    testWidgets('screen readers get each suggestion as a button and hear the chosen one', (tester) async {
      final semantics = tester.ensureSemantics();
      final announced = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
        message,
      ) async {
        final m = message! as Map;
        if (m['type'] == 'announce') announced.add((m['data'] as Map)['message'] as String);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility,
          null,
        ),
      );
      final (env, _, s) = await open(tester, remembered: ['git status', 'git pull']);
      await typeText(tester, s, 'git');
      await ctrlSpace(tester);
      final rows = ['git status', 'git pull'].map((t) => tester.getSemantics(find.bySemanticsLabel(t))).toList();
      for (final r in rows) {
        expect(r.flagsCollection.isButton, isTrue);
      }
      expect(rows.where((r) => r.flagsCollection.isSelected == Tristate.isTrue), hasLength(1));
      expect(announced, hasLength(1), reason: 'the first choice is read out when the list opens');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await settle(tester);
      expect(announced, hasLength(2));
      expect(announced.last, endsWith('2 of 2'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      semantics.dispose();
      await finish(tester, env);
    });

    testWidgets('Escape closes the list and sends nothing', (tester) async {
      final (env, _, s) = await open(tester, remembered: ['git status']);
      await typeText(tester, s, 'gi');
      await ctrlSpace(tester);
      expect(find.text('git status'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('git status'), findsNothing);
      expect(sent(), 'gi');
      await finish(tester, env);
    });

    testWidgets('while typing: Right at the end adds the rest; Up still goes to the shell', (tester) async {
      final (env, _, s) = await open(
        tester,
        settings: _historyOn.copyWith(autocompleteMode: AutocompleteMode.whileTyping),
        remembered: ['git status'],
      );
      await typeText(tester, s, 'git s');
      expect(find.text('git status'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await settle(tester);
      expect(sent(), endsWith('\x1b[A'), reason: 'a list that only follows typing does not take Up');
      shell.sent.clear();
      echoed = 0;
      await typeText(tester, s, 't');
      await settle(tester);
      expect(find.text('git status'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await settle(tester);
      expect(sent(), 'tatus');
      await finish(tester, env);
    });

    testWidgets('nothing shows in a full-screen program; Ctrl+Space goes to it', (tester) async {
      final (env, _, s) = await open(tester, remembered: ['vim notes']);
      await typeText(tester, s, 'vi');
      shell.print('\x1b[?1049h');
      await settle(tester);
      await ctrlSpace(tester);
      expect(find.text('vim notes'), findsNothing);
      expect(sent(), 'vi\x00');
      await finish(tester, env);
    });

    testWidgets('snippets are suggested when history is off', (tester) async {
      final (env, _, s) = await open(tester, settings: const AppSettings());
      await typeText(tester, s, 'df');
      await ctrlSpace(tester);
      expect(find.text('Disk usage'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(sent(), 'df -h');
      await finish(tester, env);
    });
  });

  group('history', () {
    testWidgets('remembers a command, but not a password typed at a sudo prompt', (tester) async {
      final (env, container, s) = await open(tester);
      expect(find.text('Recording'), findsOneWidget);
      await typeText(tester, s, 'echo hi');
      await typeText(tester, s, '\r');
      shell.print('hi\r\nu@web:~\$ ');
      await settle(tester);
      await typeText(tester, s, 'sudo ls');
      await typeText(tester, s, '\r');
      shell.print('[sudo] password for u: ');
      await settle(tester);
      // Not echoed.
      for (final ch in 'wrong-password'.split('')) {
        s.terminal.textInput(ch);
      }
      s.terminal.textInput('\r');
      echoed = shell.sent.length;
      shell.print('\r\nSorry, try again.\r\n[sudo] password for u: ');
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      final commands = await tester.runAsync(() async {
        final list = await container.read(commandHistoryProvider).load('web');
        return [for (final e in list) e.command];
      });
      expect(commands, isNot(contains('wrong-password')));
      expect(commands, contains('echo hi'));
      final raw = await tester.runAsync(() => env.db.customSelect('SELECT * FROM command_history').get());
      expect(raw.toString(), isNot(contains('echo hi')));
      await finish(tester, env);
    });

    testWidgets('nothing is remembered while history is off for the server', (tester) async {
      final (env, container, s) = await open(tester, settings: const AppSettings(commandHistoryEnabled: true));
      expect(find.text('History off'), findsOneWidget);
      await typeText(tester, s, 'echo hi');
      await typeText(tester, s, '\r');
      shell.print('hi\r\nu@web:~\$ ');
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      final n = await tester.runAsync(() => container.read(commandHistoryProvider).count());
      expect(n, 0);
      await finish(tester, env);
    });

    testWidgets('quick connect sessions are never recorded', (tester) async {
      final env = await pumpApp(
        tester,
        location: '/terminal',
        settings: _historyOn,
        overrides: [sshConnectorProvider.overrideWithValue(FakeConnector()..hold = true)],
      );
      final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
      final s = container
          .read(workspaceProvider.notifier)
          .openTarget(const SshTarget(label: 'quick', host: 'q.lan', username: 'u'));
      await settle(tester);
      expect(historyConnectionId(s), isNull);
      expect(find.text('Recording'), findsNothing);
      await finish(tester, env);
    });
  });
}
