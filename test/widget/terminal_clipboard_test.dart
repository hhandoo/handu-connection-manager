import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons;
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/domain/entities/app_settings.dart';
import 'package:handu_connection_manager/features/ssh/ssh_connection.dart';
import 'package:handu_connection_manager/features/ssh/ssh_connector.dart';
import 'package:handu_connection_manager/features/ssh/ssh_interaction.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';
import 'package:handu_connection_manager/features/terminal/terminal_session.dart';
import 'package:handu_connection_manager/features/terminal/ui/terminal_toolbar.dart';
import 'package:handu_connection_manager/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_connection_manager/features/terminal/workspace_controller.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

class _PendingConnector extends Fake implements SshConnector {
  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) => Completer<SshConnection>().future;
}

/// Keys go through the real terminal pane: the clipboard decision is made
/// before xterm and the shell see the key.
void main() {
  setUpAll(loadAppFonts);

  late String? clipboard;
  late List<String> sent;

  Future<(TestEnv, TerminalSession)> open(WidgetTester tester, {AppSettings settings = const AppSettings()}) async {
    clipboard = null;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
      } else if (call.method == 'Clipboard.getData') {
        return clipboard == null ? null : {'text': clipboard};
      } else if (call.method == 'Clipboard.hasStrings') {
        return {'value': clipboard != null};
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final env = await pumpApp(
      tester,
      location: '/terminal',
      settings: settings,
      overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    final workspace = container.read(workspaceProvider.notifier);
    final session = workspace.openTarget(const SshTarget(label: 'server', host: 'server.example.com', username: 'u'));
    await settle(tester);
    sent = [];
    session.terminal.onOutput = sent.add;
    session.terminal.write('\x1b[2J\x1b[Huser@server:~\$ make test');
    await settle(tester);
    return (env, session);
  }

  void selectFirstLine(TerminalSession s) {
    final buffer = s.terminal.buffer;
    s.controller.setSelection(buffer.createAnchor(0, 0), buffer.createAnchor(s.terminal.viewWidth, 0));
  }

  Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key, {bool shift = false}) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
  }

  testWidgets('Ctrl+C copies a selection, then interrupts', (tester) async {
    final (env, s) = await open(tester);
    expect(find.byType(TerminalToolbar), findsOneWidget);

    selectFirstLine(s);
    await ctrl(tester, LogicalKeyboardKey.keyC);
    expect(clipboard, r'user@server:~$ make test');
    expect(s.controller.selection, isNull, reason: 'the copy clears the selection');
    expect(sent, isEmpty, reason: 'a copy is not an interrupt');

    await ctrl(tester, LogicalKeyboardKey.keyC);
    expect(sent, ['\x03']);

    s.terminal.onOutput = null;
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('Ctrl+V pastes one line and holds it for Enter', (tester) async {
    final (env, s) = await open(tester);
    clipboard = 'echo héllo 🌍\n';
    await ctrl(tester, LogicalKeyboardKey.keyV);
    expect(sent.join(), 'echo héllo 🌍');

    s.terminal.onOutput = null;
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('Ctrl+V goes to the shell when the setting is off', (tester) async {
    final (env, s) = await open(tester, settings: const AppSettings(ctrlVPastes: false));
    clipboard = 'ls';
    await ctrl(tester, LogicalKeyboardKey.keyV);
    expect(sent, ['\x16']);
    sent.clear();
    await ctrl(tester, LogicalKeyboardKey.keyV, shift: true);
    expect(sent.join(), 'ls');

    s.terminal.onOutput = null;
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a multi-line paste asks first and sends nothing when cancelled', (tester) async {
    final (env, s) = await open(tester);
    clipboard = 'rm -rf a\nrm -rf b';
    await ctrl(tester, LogicalKeyboardKey.keyV);
    expect(find.text('Paste 2 lines?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(sent, isEmpty);

    await ctrl(tester, LogicalKeyboardKey.keyV);
    await tester.tap(find.text('Paste').last);
    await settle(tester);
    expect(sent.join(), 'rm -rf a\rrm -rf b');

    s.terminal.onOutput = null;
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('the toolbar copies the selection and disconnects', (tester) async {
    final (env, s) = await open(tester);
    selectFirstLine(s);
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(TerminalToolbar), matching: find.byIcon(LucideIcons.copy)));
    await settle(tester);
    expect(clipboard, r'user@server:~$ make test');

    await tester.tap(find.descendant(of: find.byType(TerminalToolbar), matching: find.byIcon(LucideIcons.unplug)));
    await settle(tester);
    expect(s.status, TerminalStatus.exited);
    expect(s.statusMessage, 'Disconnected');

    s.terminal.onOutput = null;
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
