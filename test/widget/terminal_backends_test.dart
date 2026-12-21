import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/platform/android_bridge.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/terminal/backends/terminal_backend.dart';
import 'package:handu_link/features/terminal/session_origin.dart';
import 'package:handu_link/features/terminal/terminal_session.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/features/terminal/workspace_model.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show PrimaryButton;
import 'package:xterm2/xterm.dart' show TerminalKey;

import '../support/app_harness.dart';
import '../support/fake_terminal.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

final _telnet = Endpoint(
  id: 'tn',
  name: 'Switch console',
  protocol: 'telnet',
  host: 'switch.lan',
  port: 2323,
  options: const TelnetEndpointOptions().toJson(),
  createdAt: at,
  updatedAt: at,
);

final _serial = Endpoint(
  id: 'ser',
  name: 'Router console',
  protocol: 'serial',
  host: '/dev/ttyUSB0',
  options: const SerialEndpointOptions(baudRate: 115200).toJson(),
  createdAt: at,
  updatedAt: at,
);

Future<void> settleAll(WidgetTester tester) async {
  await settle(tester);
  // Stream cancellations finish on the real event loop.
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// Terminals that are not SSH shells, through a backend the test drives:
/// the workspace, the status bar and the saved layout treat them by their
/// origin.
void main() {
  setUpAll(loadAppFonts);

  late List<FakeBackend> backends;
  late bool canOpen;

  Future<(TestEnv, WorkspaceController)> open(
    WidgetTester tester, {
    AppSettings settings = const AppSettings(),
    Future<void> Function(TestEnv env)? before,
  }) async {
    backends = [];
    canOpen = true;
    final env = await pumpApp(
      tester,
      location: '/terminal',
      settings: settings,
      before: before,
      overrides: [
        sshConnectorProvider.overrideWithValue(FakeConnector()),
        endpointBackendsProvider.overrideWithValue((endpoint) => canOpen ? (FakeBackend()..also(backends)) : null),
      ],
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    return (env, container.read(workspaceProvider.notifier));
  }

  /// The backends the session actually opened (the workspace also makes
  /// one to ask whether it can).
  List<FakeBackend> opened() => backends.where((b) => b.opened).toList();

  testWidgets('a Telnet endpoint opens in a tab, shows its output and says it is not encrypted', (tester) async {
    final (env, ws) = await open(tester);
    final s = ws.openEndpoint(_telnet);
    await settleAll(tester);
    expect(s.status, TerminalStatus.connected);
    expect(s.target, isNull);
    expect(s.connection, isNull);
    expect(s.origin, isA<EndpointOrigin>());
    expect(s.title, 'Switch console');
    final backend = opened().single;
    expect(backend.openedWith, isNotNull);
    backend.print('login: ');
    await settleAll(tester);
    final screen = s.terminal.buffer.getText();
    expect(screen, contains('Connecting to switch.lan:2323'));
    expect(screen, contains('The line is not encrypted.'));
    expect(screen, contains('login: '));

    s.terminal.textInput('admin');
    expect(backend.sent.toString(), 'admin');
    expect(find.text('Telnet'), findsOneWidget);
    expect(find.text('Not encrypted'), findsOneWidget);
    expect(find.text('switch.lan:2323'), findsOneWidget);
    await finish(tester, env);
  });

  testWidgets('a split of a Telnet pane opens a second line of its own', (tester) async {
    final (env, ws) = await open(tester);
    final first = ws.openEndpoint(_telnet);
    await settleAll(tester);
    ws.splitFocused(SplitAxis.horizontal);
    await settleAll(tester);
    final second = ws.focusedSession!;
    expect(second, isNot(same(first)));
    expect(second.status, TerminalStatus.connected);
    expect(opened(), hasLength(2));
    final leaves = ws.state.tabs.single.leaves;
    expect(leaves.map((l) => l.kind), [PaneKind.endpoint, PaneKind.endpoint]);
    expect(leaves.map((l) => l.endpointId), ['tn', 'tn']);
    await finish(tester, env);
  });

  testWidgets('a serial port does not split or duplicate, and its buttons say so', (tester) async {
    final (env, ws) = await open(tester);
    final s = ws.openEndpoint(_serial);
    await settleAll(tester);
    expect(s.canSplit, isFalse);
    ws.splitFocused(SplitAxis.vertical);
    ws.duplicateFocused();
    await settleAll(tester);
    expect(ws.state.tabs.single.leaves, hasLength(1));
    expect(opened(), hasLength(1));
    expect(find.text('Serial'), findsOneWidget);
    expect(find.text('115200 8N1'), findsOneWidget);
    await finish(tester, env);
  });

  testWidgets('an ended line shows how it ended; a lost one reconnects with a new backend', (tester) async {
    final (env, ws) = await open(tester);
    final s = ws.openEndpoint(_telnet);
    await settleAll(tester);
    opened().single.end(Lost(AppException(FailureKind.disconnected, 'The switch went away.')));
    await settleAll(tester);
    expect(s.status, TerminalStatus.disconnected);
    expect(s.isReconnecting, isTrue);
    expect(s.terminal.buffer.getText(), contains('The switch went away.'));

    await tester.pump(const Duration(seconds: 3));
    await settleAll(tester);
    expect(s.status, TerminalStatus.connected);
    expect(opened(), hasLength(2));

    opened().last.end(const Exited(code: 0));
    await settleAll(tester);
    expect(s.status, TerminalStatus.exited);
    expect(s.statusMessage, 'Session exited with code 0');
    await finish(tester, env);
  });

  testWidgets('a backend that fails to open shows the error and closes', (tester) async {
    final (env, ws) = await open(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    expect(container.read(endpointBackendsProvider), isNotNull);
    final failing = FakeBackend(failWith: AppException(FailureKind.network, 'Port busy.'));
    final s = TerminalSession.withBackend(id: 'x', origin: EndpointOrigin(_serial), newBackend: (_) => failing);
    addTearDown(s.dispose);
    await s.start();
    expect(s.status, TerminalStatus.failed);
    expect(s.error?.message, 'Port busy.');
    expect(failing.closed, isTrue);
    expect(s.terminal.buffer.getText(), contains('Port busy.'));
    await finish(tester, env);
  });

  testWidgets('a build that cannot open the endpoint says so', (tester) async {
    final (env, ws) = await open(tester);
    canOpen = false;
    expect(
      () => ws.openEndpoint(_telnet),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.unsupported)),
    );
    expect(ws.state.isEmpty, isTrue);
    await finish(tester, env);
  });

  testWidgets('endpoint panes are saved and restored; ones this build cannot open are dropped', (tester) async {
    final (env, ws) = await open(
      tester,
      before: (env) async {
        await env.endpoints.upsert(_telnet);
        await env.endpoints.upsert(_serial);
      },
    );
    ws.openEndpoint(_telnet);
    ws.splitFocused(SplitAxis.horizontal);
    ws.openEndpoint(_serial);
    await settleAll(tester);
    await tester.runAsync(ws.persist);
    final raw = (await tester.runAsync(() => env.settings.read('workspace.layout')))!;
    final saved = jsonDecode(raw) as Map<String, Object?>;
    final leaf = ((saved['tabs']! as List).last as Map)['root'] as Map;
    expect(leaf['kind'], 'endpoint');
    expect(leaf['endpointId'], 'ser');

    ws.closeAll();
    await settleAll(tester);
    await tester.runAsync(() => env.settings.write('workspace.layout', raw));
    final before = opened().length;
    expect(await tester.runAsync(ws.restore), 3);
    await settleAll(tester);
    expect(ws.state.tabs, hasLength(2));
    expect(ws.state.tabs.first.root, isA<PaneSplit>());
    expect(opened().length - before, 2, reason: 'Telnet panes never share a line; the serial pane waits');
    final serial = ws.sessions.singleWhere((s) => (s.origin as EndpointOrigin).isSerial);
    expect(serial.awaitingConnect, isTrue);
    expect(serial.status, TerminalStatus.exited);
    expect(serial.terminal.buffer.getText(), contains('Not connected. Press Connect'));
    expect(ws.sessions.where((s) => s != serial).every((s) => s.status == TerminalStatus.connected), isTrue);
    ws.activateIndex(1);
    await settleAll(tester);
    expect(find.text('Not connected'), findsWidgets);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Connect'));
    await settleAll(tester);
    expect(serial.status, TerminalStatus.connected);
    expect(serial.awaitingConnect, isFalse);
    expect(opened().length - before, 3);

    ws.closeAll();
    await settleAll(tester);
    await tester.runAsync(() => env.settings.write('workspace.layout', raw));
    canOpen = false;
    expect(await tester.runAsync(ws.restore), 0);
    await finish(tester, env);
  });

  testWidgets('the Android service stays on while a Telnet line is connected', (tester) async {
    PlatformInfo.debugIsAndroid = true;
    addTearDown(() => PlatformInfo.debugIsAndroid = null);
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(AndroidBridge.channel, (call) async {
      calls.add(call.method == 'startSessions' ? 'start: ${(call.arguments as Map)['text']}' : call.method);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(AndroidBridge.channel, null));
    final (env, ws) = await open(tester, settings: const AppSettings(autoReconnect: false));
    ws.openEndpoint(_telnet);
    await settleAll(tester);
    expect(calls.last, 'start: Connected to Switch console');
    opened().single.end(const Exited(code: 0));
    await settleAll(tester);
    await tester.pump(const Duration(seconds: 4));
    expect(calls.last, 'stopSessions');
    await finish(tester, env);
  });

  testWidgets('what is typed in the pane reaches the command capture; nothing records without a listener', (
    tester,
  ) async {
    final (env, ws) = await open(tester);
    final s = ws.openEndpoint(_telnet);
    await settleAll(tester);
    final backend = opened().single;
    backend.print(r'router# ');
    await settleAll(tester);
    final recorded = <String>[];
    expect(s.capture.hasPrompt, isTrue);
    s.terminal.textInput('show');
    backend.print('show');
    await settleAll(tester);
    expect(s.capture.currentInput, 'show');
    s.capture.onCommand = recorded.add;
    s.terminal.keyInput(TerminalKey.enter);
    expect(backend.sent.toString(), 'show\r');
    expect(recorded, ['show']);
    await finish(tester, env);
  });
}

extension on FakeBackend {
  /// Adds this backend to [list] and returns it.
  FakeBackend also(List<FakeBackend> list) {
    list.add(this);
    return this;
  }
}
