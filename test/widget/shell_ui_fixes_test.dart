// The shell and overview fixes from the UX and accessibility audits: a failed
// read is an error, not a welcome page; the palette always opens again and
// lists only commands that do something; the top bar's launcher and tab chips
// are reachable from the keyboard; the status bar shows nothing decorative.

import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/data/repositories/drift_repositories.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/shared/shell/app_shell.dart';
import 'package:handu_link/shared/shell/app_shortcuts.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fake_terminal.dart';
import '../support/fonts.dart';

/// Fails the palette's first read of the snippets, as a locked or damaged
/// database would.
class _FailsOnce extends DriftSnippetRepository {
  _FailsOnce(super.db);
  bool failed = false;

  @override
  Future<List<CommandSnippet>> getAll() async {
    if (!failed) {
      failed = true;
      throw StateError('database is locked');
    }
    return super.getAll();
  }
}

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  group('commands', () {
    test('duplicating a tab has one name', () {
      expect(AppCommand.duplicateTab.label, 'Duplicate tab');
    });

    test('terminal commands need a terminal; full screen a window; the sidebar a sidebar', () {
      bool available(AppCommand c, {bool terminal = false, bool window = true, bool sidebar = true}) =>
          c.isAvailable(hasTerminal: terminal, desktopWindow: window, sidebarToggles: sidebar);
      for (final c in AppCommand.terminalCommands) {
        expect(available(c), isFalse, reason: c.name);
        expect(available(c, terminal: true), isTrue, reason: c.name);
      }
      expect(available(AppCommand.toggleFullscreen, window: false), isFalse);
      expect(available(AppCommand.toggleFullscreen), isTrue);
      expect(available(AppCommand.toggleSidebar, sidebar: false), isFalse);
      for (final c in [AppCommand.quickConnect, AppCommand.newConnection, AppCommand.openSettings]) {
        expect(available(c, window: false, sidebar: false), isTrue, reason: c.name);
      }
    });
  });

  testApp('a failed read of the saved connections shows an error with Retry, not the welcome page', (tester) async {
    final env = await pumpApp(
      tester,
      overrides: [connectionsProvider.overrideWith((ref) => Stream.error(StateError('disk I/O error')))],
    );
    expect(find.text('Welcome to handuLINK'), findsNothing);
    expect(find.text('Could not read your saved connections.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('the palette opens again after a read fails, and says why it did not open', (tester) async {
    final env = await pumpApp(
      tester,
      overrides: [snippetRepositoryProvider.overrideWith((ref) => _FailsOnce(ref.watch(databaseProvider)))],
    );
    final dispatcher = ProviderScope.containerOf(rootNavigatorKey.currentContext!).read(commandDispatcherProvider);
    dispatcher.run(AppCommand.commandPalette);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await settle(tester);
    expect(find.textContaining('Could not open the command palette'), findsOneWidget);
    expect(find.text('Type a command, connection or snippet…'), findsNothing);

    dispatcher.run(AppCommand.commandPalette);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await settle(tester);
    expect(find.text('Type a command, connection or snippet…'), findsOneWidget, reason: 'not stuck shut');
    await finish(tester, env);
  });

  testApp('without a terminal, the palette leaves out terminal commands', (tester) async {
    final env = await pumpApp(tester);
    await tester.tap(find.text('Search or run a command…'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await settle(tester);
    expect(find.text('Quick connect'), findsWidgets);
    expect(find.text('Find in terminal'), findsNothing);
    expect(find.text('Clear terminal'), findsNothing);
    expect(find.text('Duplicate tab'), findsNothing);
    await finish(tester, env);
  });

  testApp('the search launcher is a focusable button that Enter opens', (tester) async {
    final env = await pumpApp(tester);
    final handle = tester.ensureSemantics();
    final launcher = find.bySemanticsLabel('Search or run a command');
    expect(launcher, findsOneWidget);
    expect(tester.getSemantics(launcher).flagsCollection.isButton, isTrue);

    // It takes keyboard focus, and Enter opens the palette.
    final node = Focus.of(tester.element(find.text('Search or run a command…')));
    expect(node.canRequestFocus, isTrue);
    node.requestFocus();
    await tester.pump();
    expect(node.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await settle(tester);
    expect(find.text('Type a command, connection or snippet…'), findsOneWidget);
    handle.dispose();
    await finish(tester, env);
  });

  testApp('tab chips say which is selected, and their close buttons are named, focusable and 24 px', (tester) async {
    final connector = FakeConnector();
    final env = await pumpApp(tester, overrides: [sshConnectorProvider.overrideWithValue(connector)]);
    final handle = tester.ensureSemantics();
    final ws = ProviderScope.containerOf(rootNavigatorKey.currentContext!).read(workspaceProvider.notifier);
    ws.openTarget(const SshTarget(label: 'alpha', host: 'alpha.example.com', username: 'u'));
    ws.openTarget(const SshTarget(label: 'beta', host: 'beta.example.com', username: 'u'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);

    final close = find.bySemanticsLabel(RegExp(r'^Close tab '));
    expect(close, findsNWidgets(2), reason: 'desktop: every tab can be closed');
    for (final e in close.evaluate()) {
      final size = (e.renderObject! as RenderBox).size;
      expect(size.width, greaterThanOrEqualTo(24));
      expect(size.height, greaterThanOrEqualTo(24));
    }
    expect(
      find.descendant(of: find.byType(TopBar), matching: find.byType(Tooltip)),
      findsWidgets,
      reason: 'close buttons have a tooltip',
    );

    final betaTab = find.ancestor(of: find.text('beta'), matching: find.byType(Semantics)).first;
    final alphaTab = find.ancestor(of: find.text('alpha'), matching: find.byType(Semantics)).first;
    SemanticsNode node(Finder f) {
      var n = tester.getSemantics(f);
      while (!n.flagsCollection.isButton && n.parent != null) {
        n = n.parent!;
      }
      return n;
    }

    expect(node(betaTab).flagsCollection.isSelected, Tristate.isTrue, reason: 'the last opened tab is active');
    expect(node(alphaTab).flagsCollection.isSelected, Tristate.isFalse);

    for (final t in [...ws.state.tabs]) {
      ws.closeTab(t.id);
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    handle.dispose();
    await finish(tester, env);
  });

  testApp('the status bar shows no fixed encoding and no empty latency', (tester) async {
    final env = await pumpApp(tester);
    expect(find.descendant(of: find.byType(StatusBar), matching: find.text('UTF-8')), findsNothing);
    expect(find.textContaining('latency'), findsNothing);
    await finish(tester, env);
  });

  testApp('an SFTP favorite star is muted, not the staging colour', (tester) async {
    final at = DateTime(2026);
    final env = await pumpApp(
      tester,
      before: (env) => env.sftpProfiles.upsert(
        SftpProfile(
          id: 's',
          name: 'Media',
          host: 'nas.local',
          username: 'me',
          favorite: true,
          createdAt: at,
          updatedAt: at,
        ),
      ),
    );
    final stars = tester.widgetList<Icon>(find.byIcon(LucideIcons.star));
    expect(stars, isNotEmpty);
    for (final s in stars) {
      expect(s.color, isNot(StatusColors.staging));
    }
    await finish(tester, env);
  });
}
