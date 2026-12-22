import 'dart:async';

import 'package:flutter/services.dart';

import 'dart:ui' show Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' show TextField;
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/features/connections/ui/quick_connect.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/features/terminal/autocomplete/completion_popup.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

class _PendingConnector extends Fake implements SshConnector {
  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) => Completer<SshConnection>().future;
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() => PlatformInfo.debugIsMacOS = false);
  tearDown(() => PlatformInfo.debugIsMacOS = null);

  testWidgets('the empty terminals page offers quick connect and the SSH connections', (tester) async {
    final env = await pumpApp(tester, location: '/terminal');
    expect(find.text('No open terminals'), findsOneWidget);

    await tester.tap(find.text('Quick connect').last);
    await settle(tester);
    expect(find.byType(QuickConnectForm), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);

    await tester.tap(find.text('Open SSH connections'));
    await settle(tester);
    expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.path, '/connections');
    await finish(tester, env);
  });

  testWidgets('the find options are reachable with the keyboard and say whether they are on', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/terminal',
      overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    final s = container
        .read(workspaceProvider.notifier)
        .openTarget(const SshTarget(label: 'server', host: 'server.example.com', username: 'u'));
    await settle(tester);
    s.terminal.write('\x1b[2J\x1b[Huser@server:~\$ make test');
    container.read(terminalViewStateProvider.notifier).toggleFind(s.id);
    await settle(tester);

    final field = find.descendant(of: find.byType(TerminalPane), matching: find.byType(TextField));
    await tester.enterText(field, 'MAKE');
    await tester.pump();
    expect(s.controller.searchHighlights, hasLength(1), reason: 'case is ignored by default');

    final handle = tester.ensureSemantics();
    final matchCase = find.bySemanticsLabel('Match case');
    expect(tester.getSemantics(matchCase).flagsCollection.isToggled, Tristate.isFalse);
    expect(tester.getSize(matchCase).height, greaterThanOrEqualTo(24));

    // Tab leaves the field for the first option; Space turns it on.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(tester);
    expect(tester.getSemantics(matchCase).flagsCollection.isToggled, Tristate.isTrue);
    expect(s.controller.searchHighlights, isEmpty, reason: 'MAKE does not match make with Match case on');
    handle.dispose();
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  test('the suggestion shortcut is written the platform\'s way', () {
    PlatformInfo.debugIsMacOS = true;
    expect(completionShortcutLabel(), '⌃Space');
    PlatformInfo.debugIsMacOS = false;
    expect(completionShortcutLabel(), 'Ctrl+Space');
  });
}
