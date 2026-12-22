import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/features/terminal/workspace_model.dart';
import 'package:handu_link/shared/shell/app_shell.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// Never finishes connecting, so tabs stay open without a server.
class _PendingConnector extends Fake implements SshConnector {
  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) => Completer<SshConnection>().future;
}

/// A terminal tab carries the environment rail of the most severe server in
/// it, says so to screen readers, and the status bar names production and
/// staging beside the state.
void main() {
  setUpAll(loadAppFonts);
  final at = DateTime(2026);

  ConnectionProfile profile(String id, EnvironmentTag environment) => ConnectionProfile(
    id: id,
    name: id,
    host: '$id.lan',
    username: 'u',
    environment: environment,
    createdAt: at,
    updatedAt: at,
  );

  testWidgets('tabs and the status bar show the environment', (tester) async {
    final semantics = tester.ensureSemantics();
    final env = await pumpApp(
      tester,
      location: '/terminal',
      overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
      before: (env) async {
        await env.connections.upsert(profile('db', EnvironmentTag.production));
        await env.connections.upsert(profile('web', EnvironmentTag.development));
      },
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(TerminalWorkspace, skipOffstage: false)));
    final workspace = container.read(workspaceProvider.notifier);
    // The connections are read before an environment can be known.
    container.listen(effectiveConnectionsProvider, (_, _) {});
    await settle(tester);

    workspace.openTarget(const SshTarget(label: 'web', host: 'web.lan', username: 'u', profileId: 'web'));
    await settle(tester);
    Finder inTabs(Finder f) => find.descendant(of: find.byType(WorkspaceTabStrip), matching: f);
    Finder inStatus(Finder f) => find.descendant(of: find.byType(StatusBar), matching: f);

    // Development: a rail, named for screen readers, but not in the status bar.
    expect(
      tester.widget<EnvironmentRail>(inTabs(find.byType(EnvironmentRail))).environment,
      EnvironmentTag.development,
    );
    expect(find.bySemanticsLabel(RegExp('web, development environment')), findsOneWidget);
    expect(inStatus(find.text('Development')), findsNothing);

    workspace.openTarget(const SshTarget(label: 'db', host: 'db.lan', username: 'u', profileId: 'db'));
    await settle(tester);
    expect(find.bySemanticsLabel(RegExp('db, production environment')), findsOneWidget);
    expect(inStatus(find.text('Production')), findsOneWidget);
    expect(inStatus(find.text('u@db.lan')), findsOneWidget);

    // Back to the development tab: the status bar drops the name. Split, the
    // tab keeps one rail and shows how many panes it holds.
    workspace.activateTab(workspace.state.tabs.first.id);
    await settle(tester);
    expect(inStatus(find.text('Production')), findsNothing);
    workspace.splitFocused(SplitAxis.horizontal);
    await settle(tester);
    final rails = tester.widgetList<EnvironmentRail>(inTabs(find.byType(EnvironmentRail)));
    expect(rails.map((r) => r.environment), [EnvironmentTag.development, EnvironmentTag.production]);
    expect(find.text('×2'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'\b2 panes')), findsOneWidget);

    semantics.dispose();
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
