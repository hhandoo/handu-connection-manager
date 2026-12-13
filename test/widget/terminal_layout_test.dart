import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/features/ssh/ssh_connection.dart';
import 'package:handu_connection_manager/features/ssh/ssh_connector.dart';
import 'package:handu_connection_manager/features/ssh/ssh_interaction.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';
import 'package:handu_connection_manager/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_connection_manager/features/terminal/workspace_controller.dart';
import 'package:handu_connection_manager/features/terminal/workspace_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// Never finishes connecting, so panes stay open without a server.
class _PendingConnector extends Fake implements SshConnector {
  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) => Completer<SshConnection>().future;
}

/// The shell keeps the terminal workspace alive across the desktop and phone
/// layouts by moving it. A pane closed in the same frame is moved with it
/// before the rebuild that removes it, and must still have a usable
/// terminal controller then.
void main() {
  setUpAll(loadAppFonts);

  const desktop = Size(1360, 860);
  const phone = Size(412, 892);

  for (final closing in ['pane', 'tab']) {
    for (final (from, to) in [('desktop', 'phone'), ('phone', 'desktop')]) {
      testWidgets('closing a $closing in the same frame as a switch from the $from to the $to layout', (tester) async {
        final end = from == 'desktop' ? phone : desktop;
        final env = await pumpApp(
          tester,
          size: from == 'desktop' ? desktop : phone,
          location: '/terminal',
          overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
        );
        final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
        final workspace = container.read(workspaceProvider.notifier);
        const target = SshTarget(label: 'server', host: 'server.example.com', username: 'u');

        final first = workspace.openTarget(target);
        await settle(tester);
        rootNavigatorKey.currentContext!.go('/terminal');
        await settle(tester);
        if (closing == 'pane') {
          workspace.splitFocused(SplitAxis.horizontal);
        } else {
          workspace.openTarget(target);
        }
        await settle(tester);
        final second = workspace.focusedSession!;
        expect(second, isNot(same(first)));
        expect(find.byType(TerminalPane, skipOffstage: false), findsNWidgets(2));

        // The same frame: the pane or tab closes and the layout changes.
        if (closing == 'pane') {
          workspace.closeSession(second.id);
        } else {
          workspace.closeTab(workspace.state.activeTabId!);
        }
        tester.view.physicalSize = end;
        await tester.binding.setSurfaceSize(end);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.byType(TerminalPane, skipOffstage: false), findsOneWidget);
        expect(workspace.focusedSession, same(first));

        // The remaining pane still works.
        first.sendText('x');
        await settle(tester);
        expect(tester.takeException(), isNull);

        workspace.closeAll();
        await settle(tester);
        expect(tester.takeException(), isNull);
        await finish(tester, env);
      }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
    }
  }
}
