import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/platform/android_bridge.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/terminal_session.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/features/terminal/workspace_model.dart';

import '../support/app_harness.dart';
import '../support/fake_terminal.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

const _target = SshTarget(label: 'server', host: 'server.example.com', username: 'u');

String _screen(TerminalSession s) => s.terminal.buffer.getText();

Future<void> settleAll(WidgetTester tester) async {
  await settle(tester);
  await flush(tester);
}

/// Lets the session's stream cancellations finish: they complete on the
/// real event loop, which fake time in widget tests does not run.
Future<void> flush(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 10));
  }
}

ConnectionProfile _profile(String id, String name) =>
    ConnectionProfile(id: id, name: name, host: '$id.example.com', username: 'deploy', createdAt: at, updatedAt: at);

/// What the terminal workspace does today with SSH sessions: tabs, splits,
/// exits, reconnects, the saved layout and the Android background service.
/// Written before the terminal backends were split out of the session, so a
/// change of behaviour shows here.
void main() {
  setUpAll(loadAppFonts);

  late FakeConnector connector;

  Future<(TestEnv, WorkspaceController)> open(
    WidgetTester tester, {
    AppSettings settings = const AppSettings(),
    Future<void> Function(TestEnv env)? before,
  }) async {
    connector = FakeConnector();
    final env = await pumpApp(
      tester,
      location: '/terminal',
      settings: settings,
      before: before,
      overrides: [sshConnectorProvider.overrideWithValue(connector)],
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    return (env, container.read(workspaceProvider.notifier));
  }

  group('tabs', () {
    testWidgets('each target opens in its own tab on its own connection', (tester) async {
      final (env, ws) = await open(tester);
      final a = ws.openTarget(_target);
      await settleAll(tester);
      expect(a.status, TerminalStatus.connected);
      expect(a.title, 'server');
      expect(_screen(a), contains('Connecting to u@server.example.com'));
      connector.last.shells.single.print('Welcome\r\n\$ ');
      await settleAll(tester);
      expect(_screen(a), contains('Welcome'));

      final b = ws.openTarget(const SshTarget(label: 'other', host: 'other.example.com', username: 'u'));
      await settleAll(tester);
      expect(ws.state.tabs, hasLength(2));
      expect(ws.state.activeTabId, ws.state.tabs.last.id);
      expect(ws.focusedSession, same(b));
      expect(connector.connections, hasLength(2));
      expect(b.connection, isNot(same(a.connection)));

      ws.cycleTab();
      expect(ws.focusedSession, same(a));
      ws.closeTab(ws.state.tabs.first.id);
      await settleAll(tester);
      expect(ws.state.tabs, hasLength(1));
      expect(ws.focusedSession, same(b));
      expect(connector.connections.first.isConnected, isFalse, reason: 'its last user closed');
      await finish(tester, env);
    });

    testWidgets('typing reaches the shell and the startup command runs once', (tester) async {
      final (env, ws) = await open(tester);
      final s = ws.openTarget(
        const SshTarget(label: 'server', host: 'server.example.com', username: 'u', startupCommand: '  uptime  '),
      );
      await settleAll(tester);
      final shell = connector.last.shells.single;
      expect(shell.sent.toString(), 'uptime\n');
      s.terminal.textInput('ls');
      s.sendText('\r');
      expect(shell.sent.toString(), 'uptime\nls\r');
      await finish(tester, env);
    });

    testWidgets('a split character from the server is put back together', (tester) async {
      final (env, ws) = await open(tester);
      final s = ws.openTarget(_target);
      await settleAll(tester);
      final bytes = utf8.encode('é€');
      final shell = connector.last.shells.single;
      shell.printBytes(bytes.sublist(0, 1));
      shell.printBytes(bytes.sublist(1, 3));
      shell.printBytes(bytes.sublist(3));
      await settleAll(tester);
      expect(_screen(s), contains('é€'));
      await finish(tester, env);
    });
  });

  group('splits', () {
    testWidgets('split and duplicate open more shells on the same connection', (tester) async {
      final (env, ws) = await open(tester);
      final first = ws.openTarget(_target);
      await settleAll(tester);
      ws.splitFocused(SplitAxis.horizontal);
      await settleAll(tester);
      final second = ws.focusedSession!;
      expect(second, isNot(same(first)));
      expect(second.connection, same(first.connection));
      expect(ws.state.tabs.single.leaves, hasLength(2));
      expect((ws.state.tabs.single.root as PaneSplit).axis, SplitAxis.horizontal);

      ws.duplicateFocused();
      await settleAll(tester);
      final third = ws.focusedSession!;
      expect(ws.state.tabs, hasLength(2));
      expect(third.connection, same(first.connection));
      expect(connector.connections, hasLength(1));
      expect(connector.last.shells, hasLength(3));
      expect(connector.last.users, 3);

      ws.closeSession(third.id);
      ws.activateIndex(0);
      ws.closeSession(second.id);
      await settleAll(tester);
      expect(ws.state.tabs.single.root, isA<PaneLeaf>());
      expect(ws.focusedSession, same(first));
      expect(connector.last.users, 1);
      expect(connector.last.isConnected, isTrue);
      await finish(tester, env);
    });

    testWidgets('a split of a pane that is not connected connects on its own', (tester) async {
      final (env, ws) = await open(tester);
      final first = ws.openTarget(_target);
      await settleAll(tester);
      unawaited(first.disconnect());
      await flush(tester);
      ws.splitFocused(SplitAxis.vertical);
      await settleAll(tester);
      expect(ws.focusedSession!.status, TerminalStatus.connected);
      expect(connector.connections, hasLength(2));
      await finish(tester, env);
    });
  });

  group('ending and reconnecting', () {
    testWidgets('an exit is shown with its code and the pane stays', (tester) async {
      final (env, ws) = await open(tester);
      final s = ws.openTarget(_target);
      await settleAll(tester);
      connector.last.shells.single.exit(3);
      await flush(tester);
      await settleAll(tester);
      expect(s.status, TerminalStatus.exited);
      expect(s.statusMessage, 'Session exited with code 3');
      expect(_screen(s), contains('Session exited with code 3.'));
      expect(connector.last.users, 0);
      expect(ws.state.tabs, hasLength(1));
      expect(find.text('Session ended'), findsOneWidget);
      await finish(tester, env);
    });

    testWidgets('a lost connection reconnects by itself and keeps the scrollback', (tester) async {
      final (env, ws) = await open(tester);
      final s = ws.openTarget(_target);
      await settleAll(tester);
      connector.last.shells.single.print('before the drop\r\n');
      await settleAll(tester);
      connector.last.drop();
      await flush(tester);
      expect(s.status, TerminalStatus.disconnected);
      expect(s.isReconnecting, isTrue);
      expect(s.error?.message, 'The server stopped answering.');
      expect(_screen(s), contains('Reconnecting in 2s (attempt 1 of 3)'));

      await tester.pump(const Duration(seconds: 3));
      await settleAll(tester);
      expect(s.status, TerminalStatus.connected);
      expect(connector.connections, hasLength(2));
      expect(_screen(s), contains('before the drop'));
      await finish(tester, env);
    });

    testWidgets('without automatic reconnect a lost connection waits for the user', (tester) async {
      final (env, ws) = await open(tester, settings: const AppSettings(autoReconnect: false));
      final s = ws.openTarget(_target);
      await settleAll(tester);
      connector.last.drop();
      await flush(tester);
      await settleAll(tester);
      expect(s.status, TerminalStatus.disconnected);
      expect(s.isReconnecting, isFalse);
      expect(find.text('Connection lost'), findsOneWidget);

      await tester.tap(find.text('Reconnect').last);
      await settleAll(tester);
      expect(s.status, TerminalStatus.connected);
      expect(connector.connections, hasLength(2));
      await finish(tester, env);
    });

    testWidgets('disconnect keeps the pane and its output', (tester) async {
      final (env, ws) = await open(tester);
      final s = ws.openTarget(_target);
      await settleAll(tester);
      connector.last.shells.single.print('kept\r\n');
      await settleAll(tester);
      unawaited(s.disconnect());
      await flush(tester);
      expect(s.status, TerminalStatus.exited);
      expect(s.statusMessage, 'Disconnected');
      expect(_screen(s), contains('kept'));
      expect(connector.last.shells.single.closed, isTrue);
      expect(connector.last.isConnected, isFalse);
      expect(ws.state.tabs, hasLength(1));

      unawaited(s.reconnect());
      await settleAll(tester);
      expect(s.status, TerminalStatus.connected);
      await finish(tester, env);
    });

    testWidgets('closing a pane while it connects leaves nothing open', (tester) async {
      final (env, ws) = await open(tester);
      connector.hold = true;
      final s = ws.openTarget(_target);
      await settleAll(tester);
      expect(s.status, TerminalStatus.connecting);
      ws.closeSession(s.id);
      await settleAll(tester);
      expect(ws.state.isEmpty, isTrue);
      await finish(tester, env);
    });

    testWidgets('the shell is told the final size after a resize settles', (tester) async {
      final (env, ws) = await open(tester);
      final s = ws.openTarget(_target);
      await settleAll(tester);
      final shell = connector.last.shells.single;
      s.terminal.resize(100, 30);
      s.terminal.resize(120, 40);
      await tester.pump(const Duration(milliseconds: 200));
      expect(shell.sizes.last, (120, 40));
      expect(s.size, (120, 40));
      await finish(tester, env);
    });
  });

  group('saved layout', () {
    Future<void> profiles(TestEnv env) async {
      await env.connections.upsert(_profile('web', 'Web'));
      await env.connections.upsert(_profile('db', 'Database'));
    }

    testWidgets('tabs and splits of saved connections come back, sharing a connection per server', (tester) async {
      final (env, ws) = await open(tester, before: profiles);
      final web = (await tester.runAsync(() => env.connections.getById('web')))!;
      final db = (await tester.runAsync(() => env.connections.getById('db')))!;
      await tester.runAsync(() => ws.openProfile(web));
      await settleAll(tester);
      ws.splitFocused(SplitAxis.vertical);
      await tester.runAsync(() => ws.openProfile(db));
      ws.openTarget(_target); // quick connect: not saved
      await settleAll(tester);
      ws.renameTab(ws.state.tabs.first.id, 'Mine');
      await tester.runAsync(ws.persist);

      final raw = (await tester.runAsync(() => env.settings.read('workspace.layout')))!;
      final json = jsonDecode(raw) as Map<String, Object?>;
      final tabs = json['tabs']! as List<Object?>;
      expect(tabs, hasLength(3));
      final firstRoot = (tabs.first! as Map<String, Object?>)['root']! as Map<String, Object?>;
      expect(firstRoot['type'], 'split');
      expect((firstRoot['first']! as Map)['profileId'], 'web');

      ws.closeAll();
      await settleAll(tester);
      expect(ws.state.isEmpty, isTrue);
      // As at the next start: closing saved the empty workspace.
      await tester.runAsync(() => env.settings.write('workspace.layout', raw));
      final before = connector.connections.length;

      final restored = await tester.runAsync(ws.restore);
      await settleAll(tester);
      expect(restored, 3, reason: 'two panes of Web and one of Database; the quick connect is dropped');
      expect(ws.state.tabs, hasLength(2));
      expect(ws.state.tabs.first.customTitle, 'Mine');
      expect(ws.state.tabs.first.root, isA<PaneSplit>());
      final panes = ws.state.tabs.first.leaves.map((l) => ws.session(l.sessionId)!).toList();
      expect(panes.map((p) => p.target!.profileId), ['web', 'web']);
      expect(panes.every((p) => p.status == TerminalStatus.connected), isTrue);
      expect(panes.last.connection, same(panes.first.connection));
      expect(connector.connections.length - before, 2, reason: 'one per server');
      await finish(tester, env);
    });

    testWidgets('a layout from an older version and one naming a deleted connection restore', (tester) async {
      final (env, ws) = await open(
        tester,
        before: (env) async {
          await profiles(env);
          await env.settings.write(
            'workspace.layout',
            jsonEncode({
              'tabs': [
                {
                  'id': 't1',
                  'root': {
                    'type': 'split',
                    'id': 'x',
                    'axis': 'horizontal',
                    'ratio': 0.3,
                    'first': {'type': 'leaf', 'id': 'l1', 'session': 's1', 'profileId': 'web'},
                    'second': {'type': 'leaf', 'id': 'l2', 'session': 's2', 'profileId': 'gone'},
                  },
                  'focused': 's1',
                  'title': null,
                },
                {
                  'id': 't2',
                  'root': {'type': 'leaf', 'id': 'l3', 'session': 's3', 'profileId': null},
                  'focused': 's3',
                },
              ],
              'active': 't1',
            }),
          );
        },
      );
      final restored = await tester.runAsync(ws.restore);
      await settleAll(tester);
      expect(restored, 1);
      expect(ws.state.tabs.single.root, isA<PaneLeaf>());
      expect(ws.focusedSession!.target!.profileId, 'web');
      await finish(tester, env);
    });
  });

  group('Android background service', () {
    testWidgets('runs while a terminal connects or is connected, and stops after', (tester) async {
      PlatformInfo.debugIsAndroid = true;
      addTearDown(() => PlatformInfo.debugIsAndroid = null);
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(AndroidBridge.channel, (call) async {
        calls.add(call.method == 'startSessions' ? 'start: ${(call.arguments as Map)['text']}' : call.method);
        return true;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(AndroidBridge.channel, null));

      final (env, ws) = await open(tester, settings: const AppSettings(autoReconnect: false));
      connector.hold = true;
      final s = ws.openTarget(_target);
      await settleAll(tester);
      expect(calls, ['start: Connecting to server']);

      ws.closeSession(s.id);
      connector.hold = false;
      ws.openTarget(_target);
      await settleAll(tester);
      expect(calls.last, 'start: Connected to server');

      connector.last.drop();
      await flush(tester);
      await tester.pump(const Duration(seconds: 4));
      expect(calls.last, 'stopSessions');
      await finish(tester, env);
    });
  });
}
