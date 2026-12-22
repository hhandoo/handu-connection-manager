import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/connections/ui/connection_actions.dart';
import 'package:handu_link/features/connections/ui/connection_editor.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// The connections area: empty states that say why the list is empty, a
/// layout that keeps the list usable on a narrow page, row actions for the
/// keyboard, a Save that shows the field to fix, and pages that report a
/// failed read instead of claiming to be empty.
void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  final at = DateTime(2026);
  ConnectionProfile server(String id, {String? groupId}) => ConnectionProfile(
    id: id,
    name: id,
    host: '$id.example.com',
    username: 'deploy',
    groupId: groupId,
    createdAt: at,
    updatedAt: at,
  );

  testApp('a search that matches nothing offers to clear the filters', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/connections',
      before: (env) async => env.connections.upsert(server('web')),
    );
    await tester.enterText(find.byType(TextField).first, 'no-such-server');
    await settle(tester);
    expect(find.text('Nothing matches'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await settle(tester);
    expect(find.text('Nothing matches'), findsNothing);
    expect(find.byType(ConnectionRow), findsOneWidget);
    await finish(tester, env);
  });

  testApp('an empty group invites a connection there instead of a search', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/connections/groups?group=empty',
      before: (env) async {
        await env.groups.upsert(const ConnectionGroup(id: 'empty', name: 'Staging'));
        await env.connections.upsert(server('web'));
      },
    );
    expect(find.text('No connections in this group'), findsOneWidget);
    expect(find.text('Try another search, or clear the filters.'), findsNothing);
    await tester.tap(find.text('New connection here'));
    await settle(tester);
    expect(find.byType(ConnectionEditor), findsOneWidget);
    await finish(tester, env);
  });

  testApp('at the minimum window width an open connection leaves the list room', (tester) async {
    final env = await pumpApp(
      tester,
      size: const Size(960, 720),
      location: '/connections?id=web',
      before: (env) async {
        await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Production'));
        await env.connections.upsert(server('web', groupId: 'g'));
      },
    );
    // The group tree steps aside while the details are open.
    expect(find.text('All connections'), findsNothing);
    final row = tester.getSize(find.byType(ConnectionRow));
    expect(row.width, greaterThan(300));
    expectNoOverflow(tester);
    // Closing the details brings the tree back.
    await tester.tap(find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Close'));
    await settle(tester);
    expect(find.text('All connections'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('a row focused from the keyboard shows its actions', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/connections',
      before: (env) async => env.connections.upsert(server('web')),
    );
    final row = find.byType(ConnectionRow);
    expect(find.descendant(of: row, matching: find.text('Connect')), findsNothing);
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    final detector = tester.widget<FocusableActionDetector>(
      find.descendant(of: row, matching: find.byType(FocusableActionDetector)).first,
    );
    detector.focusNode!.requestFocus();
    await settle(tester);
    expect(find.descendant(of: row, matching: find.text('Connect')), findsOneWidget);
    // Tab moves on to the row's own buttons, which stay shown.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await settle(tester);
    expect(
      find.descendant(
        of: row,
        matching: find.byWidgetPredicate((w) => w is IconAction && w.tooltip == 'Browse files on web'),
      ),
      findsOneWidget,
    );
    await finish(tester, env);
  });

  testApp('a connection row grows with large text instead of clipping', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/connections',
      before: (env) async => env.connections.upsert(server('web')),
    );
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await settle(tester);
    expect(tester.getSize(find.byType(ConnectionRow)).height, greaterThan(48));
    final column = find.descendant(of: find.byType(ConnectionRow), matching: find.byType(Column)).first;
    expect(tester.getSize(column).height, lessThanOrEqualTo(tester.getSize(find.byType(ConnectionRow)).height));
    await finish(tester, env);
  });

  testApp('Save brings the first field with an error into view and focuses it', (tester) async {
    final env = await pumpApp(tester, location: '/connections');
    unawaited(
      showAppDialog<ConnectionProfile>(
        rootNavigatorKey.currentContext!,
        (_) => const ConnectionEditor(),
        dismissible: false,
      ),
    );
    await settle(tester);
    final host = find.descendant(of: find.byType(ConnectionEditor), matching: find.byType(TextField)).first;
    await tester.enterText(host, 'web.example.com');
    final user = find.descendant(
      of: find.byKey(const ValueKey('inheritable-username')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(user, 'deploy');
    final keepAlive = find.descendant(
      of: find.byKey(const ValueKey('inheritable-keepAlive')),
      matching: find.byType(EditableText),
    );
    await tester.ensureVisible(keepAlive);
    await tester.enterText(keepAlive, 'often');
    // Back to the top, so the error is out of view when Save is pressed.
    await tester.ensureVisible(host);
    await settle(tester);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.byType(ConnectionEditor), findsOneWidget);
    expect(tester.widget<EditableText>(keepAlive).focusNode.hasFocus, isTrue);
    final dialog = tester.getRect(find.byType(AppDialog));
    final field = tester.getRect(keepAlive);
    expect(field.top, greaterThanOrEqualTo(dialog.top));
    expect(field.bottom, lessThanOrEqualTo(dialog.bottom));
    await finish(tester, env);
  });

  Stream<List<T>> failing<T>(Ref ref) => Stream.error(StateError('disk I/O error'));
  for (final (path, override, message) in [
    ('/known-hosts', knownHostsProvider.overrideWith(failing), 'Could not read the trusted host keys.'),
    ('/keys', sshKeysProvider.overrideWith(failing), 'Could not read the SSH keys.'),
    ('/credentials', credentialsProvider.overrideWith(failing), 'Could not read the saved passwords.'),
  ]) {
    testApp('$path reports a failed read instead of an empty list', (tester) async {
      final env = await pumpApp(tester, location: path, overrides: [override]);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(EmptyState), findsNothing);
      await finish(tester, env);
    });
  }
}
