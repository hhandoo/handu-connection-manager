import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/shared/shell/app_shortcuts.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/features/terminal/workspace_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'package:handu_link/shared/widgets/common.dart';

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

  testWidgets('a production terminal is railed, framed and named; staging only railed', (tester) async {
    final env = await pumpApp(
      tester,
      size: desktop,
      location: '/terminal',
      overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
      before: (env) async {
        for (final (id, tag) in [('prod', EnvironmentTag.production), ('stage', EnvironmentTag.staging)]) {
          await env.connections.upsert(
            ConnectionProfile(
              id: id,
              name: id,
              host: '$id.example.com',
              username: 'u',
              environment: tag,
              createdAt: at,
              updatedAt: at,
            ),
          );
        }
      },
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    final workspace = container.read(workspaceProvider.notifier);
    workspace.openTarget(const SshTarget(label: 'stage', host: 'stage.example.com', username: 'u', profileId: 'stage'));
    await settle(tester);
    rootNavigatorKey.currentContext!.go('/terminal');
    await settle(tester);
    // The pane's own rail; the tab in the title bar has one too.
    expect(find.descendant(of: find.byType(TerminalWorkspace), matching: find.byType(EnvironmentRail)), findsOneWidget);
    expect(find.text('Production'), findsNothing);

    workspace.openTarget(const SshTarget(label: 'prod', host: 'prod.example.com', username: 'u', profileId: 'prod'));
    await settle(tester);
    // The toolbar names the focused pane's environment, and so does the
    // status bar, which shows it on every page.
    expect(find.text('Production'), findsNWidgets(2));
    workspace.splitFocused(SplitAxis.horizontal);
    await settle(tester);
    // Both panes' headers and the status bar; the toolbar leaves it to the
    // headers.
    expect(find.text('Production'), findsNWidgets(3));
    final frames = tester.widgetList<Container>(find.byType(Container)).where((c) {
      final d = c.decoration;
      return d is BoxDecoration && d.border is Border && (d.border! as Border).top.color == StatusColors.production;
    });
    expect(frames, hasLength(2));

    workspace.closeAll();
    await settle(tester);
    await finish(tester, env);
  });

  testWidgets('only terminals on screen follow the window\'s size; the others catch up once shown', (tester) async {
    final env = await pumpApp(
      tester,
      size: desktop,
      location: '/terminal',
      overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    final workspace = container.read(workspaceProvider.notifier);
    const target = SshTarget(label: 'server', host: 'server.example.com', username: 'u');
    final behind = workspace.openTarget(target);
    final behindTab = workspace.state.activeTabId!;
    await settle(tester);
    rootNavigatorKey.currentContext!.go('/terminal');
    await settle(tester);
    final front = workspace.openTarget(target);
    await settle(tester);
    final (behindWidth, _) = behind.size;
    final (frontWidth, _) = front.size;
    expect(behindWidth, frontWidth);

    // Dragging the window narrower over several frames.
    final sizes = <(int, int)>{};
    for (var width = 1300.0; width >= 1000; width -= 60) {
      await tester.binding.setSurfaceSize(Size(width, desktop.height));
      tester.view.physicalSize = Size(width, desktop.height);
      await tester.pump();
      sizes.add(behind.size);
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await settle(tester);
    expect(front.size.$1, lessThan(frontWidth), reason: 'the terminal on screen follows');
    expect(sizes, {(behindWidth, behind.size.$2)}, reason: 'the one behind it is not laid out meanwhile');

    // Shown again, it takes the window's size at once.
    workspace.activateTab(behindTab);
    await tester.pump();
    expect(behind.size, front.size);

    // While another page covers the terminals, none of them is resized.
    rootNavigatorKey.currentContext!.go('/settings');
    await settle(tester);
    final covered = behind.size;
    await tester.binding.setSurfaceSize(desktop);
    tester.view.physicalSize = desktop;
    await settle(tester);
    expect(behind.size, covered);
    rootNavigatorKey.currentContext!.go('/terminal');
    await tester.pump();
    expect(behind.size.$1, frontWidth);

    workspace.closeAll();
    await settle(tester);
    expect(tester.takeException(), isNull);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a terminal takes its new size once the sidebar has slid, not on every frame', (tester) async {
    final env = await pumpApp(
      tester,
      size: desktop,
      location: '/terminal',
      overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace)));
    final session = container
        .read(workspaceProvider.notifier)
        .openTarget(const SshTarget(label: 'server', host: 'server.example.com', username: 'u'));
    await settle(tester);
    rootNavigatorKey.currentContext!.go('/terminal');
    await settle(tester);
    final (width, _) = session.size;

    final sizes = <int>{};
    container.read(commandDispatcherProvider).run(AppCommand.toggleSidebar);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      sizes.add(session.size.$1);
    }
    expect(sizes, {width}, reason: 'held while the sidebar slides');
    await settle(tester);
    expect(session.size.$1, greaterThan(width), reason: 'wider once it has slid shut');

    container.read(workspaceProvider.notifier).closeAll();
    await settle(tester);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('restoring the workspace connects to every server at once', (tester) async {
    final connector = _RecordingConnector();
    final env = await pumpApp(
      tester,
      data: true,
      overrides: [sshConnectorProvider.overrideWithValue(connector)],
      before: (env) async {
        Map<String, Object?> tab(String profile) => {
          'root': PaneLeaf('p-$profile', 's-$profile', profileId: profile).toJson(),
        };
        // Two panes on one server, one on another.
        await env.settings.write(
          'workspace.layout',
          jsonEncode({
            'tabs': [tab('c1'), tab('c1'), tab('c2')],
          }),
        );
      },
    );
    final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
    unawaited(container.read(workspaceProvider.notifier).restore());
    await settle(tester);
    // The first server never answers; the second is asked all the same.
    expect(connector.hosts, ['host-1.example.com', 'host-2.example.com']);
    container.read(workspaceProvider.notifier).closeAll();
    await settle(tester);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}

/// Records which servers it is asked to connect to; none ever answers.
class _RecordingConnector extends Fake implements SshConnector {
  final hosts = <String>[];

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) {
    hosts.add(target.host);
    return Completer<SshConnection>().future;
  }
}
