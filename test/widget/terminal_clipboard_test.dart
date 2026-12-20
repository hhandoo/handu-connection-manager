import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show State, StatefulWidget, Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show LucideIcons, TextField;
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/terminal_session.dart';
import 'package:handu_link/features/terminal/ui/terminal_toolbar.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:xterm2/xterm.dart' show TerminalView;
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/features/terminal/workspace_model.dart';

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
  // These tests use the Ctrl conventions of Windows and Linux, also when
  // they run on a Mac (the macOS CI job).
  setUp(() => PlatformInfo.debugIsMacOS = false);
  tearDown(() => PlatformInfo.debugIsMacOS = null);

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

  testWidgets('a paste ending in a lone carriage return is held for Enter', (tester) async {
    final (env, s) = await open(tester);
    clipboard = 'rm -rf ~\r';
    await ctrl(tester, LogicalKeyboardKey.keyV);
    expect(find.textContaining(RegExp(r'^Paste \d')), findsNothing, reason: 'nothing would run');
    expect(sent.join(), 'rm -rf ~');

    sent.clear();
    clipboard = 'cd /\rrm -rf ~';
    await ctrl(tester, LogicalKeyboardKey.keyV);
    expect(find.text('Paste 2 lines?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(sent, isEmpty);

    s.terminal.onOutput = null;
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('without trimming, any line break asks first', (tester) async {
    final (env, s) = await open(tester, settings: const AppSettings(trimPasteTrailingNewline: false));
    clipboard = 'rm -rf ~\r';
    await ctrl(tester, LogicalKeyboardKey.keyV);
    expect(find.text('Paste 1 line?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(sent, isEmpty);

    await ctrl(tester, LogicalKeyboardKey.keyV);
    await tester.tap(find.text('Paste').last);
    await settle(tester);
    expect(sent.join(), 'rm -rf ~\r');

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

  testWidgets('a terminal survives the window turning into the phone layout and back', (tester) async {
    final (env, session) = await open(tester);
    final handle = tester.ensureSemantics();
    State<StatefulWidget> view() => tester.state(find.byType(TerminalView).first);
    final before = view();
    expect(find.byType(TerminalToolbar), findsOneWidget);

    tester.view.physicalSize = const Size(420, 860);
    await settle(tester);
    expect(find.byType(TerminalToolbar), findsNothing, reason: 'a phone has the key bar instead');
    expect(view(), same(before), reason: 'the terminal is not rebuilt');

    tester.view.physicalSize = const Size(1360, 860);
    await settle(tester);
    expect(find.byType(TerminalToolbar), findsOneWidget);
    expect(view(), same(before));
    expect(tester.takeException(), isNull);
    expect(session.terminal.buffer.lines[0].getText(), contains('make test'));
    handle.dispose();
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('closing a split pane while another page is open, then going to phone size', (tester) async {
    final (env, session) = await open(tester);
    final handle = tester.ensureSemantics();
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    final workspace = container.read(workspaceProvider.notifier);
    workspace.splitFocused(SplitAxis.horizontal);
    await settle(tester);
    expect(find.byType(TerminalView), findsNWidgets(2));
    final second = workspace.focusedSession!;
    expect(second.id, isNot(session.id));

    rootNavigatorKey.currentContext!.go('/connections');
    await settle(tester);
    workspace.closeSession(second.id);
    await settle(tester);
    expect(tester.takeException(), isNull, reason: 'closing the pane');
    expect(find.byType(TerminalView, skipOffstage: false), findsOneWidget, reason: 'the closed pane is gone');
    tester.view.physicalSize = const Size(412, 892);
    await settle(tester);
    expect(tester.takeException(), isNull, reason: 'phone size');
    rootNavigatorKey.currentContext!.go('/terminal');
    await settle(tester);
    expect(tester.takeException(), isNull, reason: 'back to the terminal');
    expect(find.byType(TerminalView), findsOneWidget);
    await tester.pump();
    expect(() => second.controller.addListener(() {}), throwsA(anything), reason: 'disposed once its view is gone');
    handle.dispose();
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a selected web address can be opened; a large selection is not read to find one', (tester) async {
    final (env, s) = await open(tester);
    final buffer = s.terminal.buffer;
    s.terminal.write('\r\nhttps://example.com/docs\r\n');
    await settle(tester);
    final row = buffer.absoluteCursorY - 1;
    s.controller.setSelection(buffer.createAnchor(0, row), buffer.createAnchor(24, row));
    expect(selectedLink(s), 'https://example.com/docs');

    // Thousands of lines selected while dragging: not read out for the menu.
    for (var i = 0; i < 2000; i++) {
      s.terminal.write('line $i\r\n');
    }
    s.controller.setSelection(buffer.createAnchor(0, 0), buffer.createAnchor(10, buffer.absoluteCursorY));
    expect(selectedLink(s), isNull);
    // A long signed address wraps over many lines, and is still a link.
    final long = 'https://example.com/${'a' * (s.terminal.viewWidth * 12)}';
    s.terminal.write('$long\r\n');
    final end = buffer.absoluteCursorY - 1;
    s.controller.setSelection(buffer.createAnchor(0, end - 12), buffer.createAnchor(s.terminal.viewWidth, end));
    expect(selectedLink(s), long);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('find searches as you type, and a long scrollback once typing pauses', (tester) async {
    final (env, s) = await open(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    container.read(terminalViewStateProvider.notifier).toggleFind(s.id);
    await settle(tester);
    final field = find.descendant(of: find.byType(TerminalPane), matching: find.byType(TextField));

    // A short scrollback: every key searches.
    await tester.enterText(field, 'make');
    await tester.pump();
    expect(s.controller.searchHighlights, hasLength(1));

    for (var i = 0; i < 3000; i++) {
      s.terminal.write('line $i\r\n');
    }
    await tester.enterText(field, 'line 29');
    await tester.pump();
    expect(s.controller.searchHighlights, hasLength(1), reason: 'still the earlier query while typing');
    await tester.pump(const Duration(milliseconds: 200));
    expect(s.controller.searchHighlights, hasLength(111));
    expect(find.text('111 of 111'), findsOneWidget);

    // Enter right after typing steps through the new query's matches.
    await tester.enterText(field, 'line 2999');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(s.controller.searchHighlights, hasLength(1));
    expect(find.text('1 of 1'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
