import 'dart:async';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_link/app/app.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/connections/ui/connection_actions.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/shared/shell/app_shortcuts.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/shell/app_shell.dart';
import 'package:handu_link/shared/widgets/common.dart';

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

void main() {
  setUpAll(loadAppFonts);

  // Tests default to Android, where shadcn_flutter scales everything up.
  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Finder iconAction(String tooltip) => find.byWidgetPredicate((w) => w is IconAction && w.tooltip == tooltip);

  /// Gives keyboard focus to the first focusable control in [f].
  Future<void> focusOn(WidgetTester tester, Finder f) async {
    final focus = find.descendant(of: f, matching: find.byWidgetPredicate((w) => w is Focus && w.focusNode != null));
    tester.widget<Focus>(focus.first).focusNode!.requestFocus();
    await tester.pump();
  }

  testApp('forgetting a saved passphrase asks first, then says it is done', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/keys',
      before: (env) async {
        await env.keys.upsert(
          SshKeyMetadata(
            id: 'k',
            label: 'deploy key',
            algorithm: 'ssh-ed25519',
            publicKey: 'ssh-ed25519 AAAA',
            fingerprint: 'SHA256:AAAA',
            encrypted: true,
            privateKeyRef: 'key.k.private',
            passphraseRef: 'key.k.passphrase',
            createdAt: at,
            updatedAt: at,
          ),
        );
        await env.secrets.write('key.k.passphrase', 'correct horse');
      },
    );
    Future<SshKeyMetadata> stored() async => (await tester.runAsync(() => env.keys.getById('k')))!;

    await tester.tap(iconAction('Forget saved passphrase'));
    await settle(tester);
    expect(find.text('Forget the saved passphrase?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect((await stored()).passphraseRef, 'key.k.passphrase');
    expect(await tester.runAsync(() => env.secrets.read('key.k.passphrase')), 'correct horse');

    await tester.tap(iconAction('Forget saved passphrase'));
    await settle(tester);
    await tester.tap(find.descendant(of: find.byType(AppDialog), matching: find.text('Forget')));
    await settle(tester);
    expect((await stored()).passphraseRef, isNull);
    expect(find.text('Passphrase forgotten'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('closing the other tabs asks first while their sessions are live', (tester) async {
    final env = await pumpApp(tester, overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())]);
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    final workspace = container.read(workspaceProvider.notifier);
    for (final name in ['one', 'two', 'three']) {
      workspace.openTarget(SshTarget(label: name, host: '$name.example.com', username: 'u'));
    }
    await settle(tester);
    expect(workspace.state.tabs, hasLength(3));

    Future<void> closeOthers() async {
      await tester.tap(find.text('one'), buttons: kSecondaryButton);
      await settle(tester);
      await tester.tap(find.text('Close other tabs'));
      await settle(tester);
    }

    await closeOthers();
    expect(find.text('Close 2 other tabs?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(workspace.state.tabs, hasLength(3));

    await closeOthers();
    await tester.tap(find.text('Close tabs'));
    await settle(tester);
    expect(workspace.state.tabs, hasLength(1));
    workspace.closeAll();
    await settle(tester);
    await finish(tester, env);
  });

  testApp('locking the app before a passphrase is set says how to set one', (tester) async {
    final env = await pumpApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    container.read(commandDispatcherProvider).run(AppCommand.lockApp);
    await settle(tester);
    expect(container.read(appLockProvider).locked, isFalse);
    expect(find.text('To lock the app, first set an app passphrase in Security settings.'), findsOneWidget);
    expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.toString(), '/settings?section=security');
    await finish(tester, env);
  });

  testApp('a new connection starts in the Host field', (tester) async {
    final env = await pumpApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    container.read(commandDispatcherProvider).run(AppCommand.newConnection);
    await settle(tester);
    final host = find.descendant(
      of: find.byWidgetPredicate((w) => w is LabeledField && w.label == 'Host'),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(host).focusNode.hasFocus, isTrue);
    await finish(tester, env);
  });

  testApp('settings switches and form checkboxes tell screen readers their name and state', (tester) async {
    final env = await pumpApp(tester, location: '/settings?section=terminal');
    final copyOnSelect = find.descendant(
      of: find.byWidgetPredicate((w) => w is SettingRow && w.title == 'Copy on select'),
      matching: find.byType(Switch),
    );
    expect(
      tester.getSemantics(copyOnSelect),
      isSemantics(
        label: 'Copy on select\nSelected text goes to the clipboard as soon as the selection stops changing.',
        hasToggledState: true,
        isToggled: const AppSettings().copyOnSelect,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
      ),
    );
    await tester.ensureVisible(copyOnSelect);
    await settle(tester);
    await tester.tap(copyOnSelect);
    await settle(tester);
    expect(tester.getSemantics(copyOnSelect), isSemantics(isToggled: !const AppSettings().copyOnSelect));

    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    container.read(commandDispatcherProvider).run(AppCommand.newConnection);
    await settle(tester);
    final favorite = find.ancestor(of: find.text('Favorite'), matching: find.byType(Checkbox));
    expect(
      tester.getSemantics(favorite),
      isSemantics(label: 'Favorite', hasCheckedState: true, isChecked: false, hasEnabledState: true, isEnabled: true),
    );
    await finish(tester, env);
  });

  testApp('icon-only buttons have names: dialog close, menus and tab close', (tester) async {
    final env = await pumpApp(
      tester,
      data: true,
      overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
    );
    unawaited(confirmDialog(rootNavigatorKey.currentContext!, title: 'Sure?', message: 'Really.'));
    await settle(tester);
    final close = find.descendant(of: find.byType(AppDialog), matching: find.bySemanticsLabel('Close'));
    expect(tester.getSemantics(close), isSemantics(isButton: true, hasTapAction: true));
    await tester.tap(close);
    await settle(tester);
    expect(find.byType(AppDialog), findsNothing);

    // Every icon button reads as a button, not as a bare label.
    expect(
      tester.getSemantics(find.descendant(of: find.byType(TopBar), matching: find.bySemanticsLabel('Settings'))),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );

    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    final workspace = container.read(workspaceProvider.notifier);
    workspace.openTarget(const SshTarget(label: 'one', host: 'one.example.com', username: 'u'));
    await settle(tester);
    expect(tester.getSemantics(find.bySemanticsLabel('Close tab one')), isSemantics(isButton: true));
    workspace.closeAll();
    await settle(tester);

    // The phone layout puts a connection's actions behind a menu button.
    tester.view.physicalSize = const Size(400, 800);
    rootNavigatorKey.currentContext!.go('/connections?id=c1');
    await settle(tester);
    // Named after the connection, so a list of buttons tells them apart.
    expect(tester.getSemantics(find.bySemanticsLabel('More actions for server-1')), isSemantics(isButton: true));
    await finish(tester, env);
  });

  testApp('a connection row says whether it is connected, not only by colour', (tester) async {
    final env = await pumpApp(tester, data: true, location: '/connections');
    // server-1 has a failed attempt in the seeded history.
    final failed = find.bySemanticsLabel(RegExp(r'^server-1, Last attempt failed, '));
    expect(tester.getSemantics(failed.first), isSemantics(isButton: true, isFocusable: true, hasTapAction: true));
    expect(find.bySemanticsLabel(RegExp(r'^server-2, Not connected, ')), findsWidgets);
    await finish(tester, env);
  });

  testApp('the sidebar works from the keyboard and tells screen readers which page is open', (tester) async {
    final env = await pumpApp(tester);
    Finder tile(String label) =>
        find.descendant(of: find.byType(Sidebar), matching: find.bySemanticsLabel(label)).first;
    expect(
      tester.getSemantics(tile('Overview')),
      isSemantics(isButton: true, isFocusable: true, hasSelectedState: true, isSelected: true, hasTapAction: true),
    );
    expect(tester.getSemantics(tile('SSH keys')), isSemantics(isButton: true, isFocusable: true, isSelected: false));

    await focusOn(tester, find.ancestor(of: find.text('SSH keys'), matching: find.byType(Clickable)).first);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.path, '/keys');
    await finish(tester, env);
  });

  testApp('a connection row opens from the keyboard and its menu opens with Shift+F10', (tester) async {
    final env = await pumpApp(tester, data: true, location: '/connections');
    final row = find.ancestor(of: find.text('server-2'), matching: find.byType(ConnectionRow));
    await focusOn(tester, row);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    // The details pane shows the connection with its own buttons.
    expect(find.text('Health'), findsOneWidget);
    expect(tester.widget<ConnectionRow>(row).selected, isTrue);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await settle(tester);
    expect(find.text('Copy ssh command'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('a double click on a connection row still connects, at a human pace', (tester) async {
    final env = await pumpApp(
      tester,
      data: true,
      location: '/connections',
      overrides: [sshConnectorProvider.overrideWithValue(_PendingConnector())],
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    final name = find.descendant(of: find.byType(ConnectionRow), matching: find.text('server-2')).first;
    await tester.tap(name);
    await tester.pump(const Duration(milliseconds: 100));
    // Real time passes as well: a double click is never within 40 ms.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.tap(name);
    await settle(tester);
    expect(container.read(workspaceProvider).tabs, hasLength(1));
    container.read(workspaceProvider.notifier).closeAll();
    await settle(tester);
    await finish(tester, env);
  });

  testApp('every settings section can be opened from the command palette', (tester) async {
    final env = await pumpApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    container.read(commandDispatcherProvider).run(AppCommand.commandPalette);
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'settings: backup');
    await settle(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.toString(), '/settings?section=data');
    await finish(tester, env);
  });

  testApp('error toasts are announced to screen readers and can be dismissed by name', (tester) async {
    final env = await pumpApp(tester);
    showError(
      rootNavigatorKey.currentContext!,
      AppException(FailureKind.validation, 'Bad name', hint: 'Use letters and digits.'),
    );
    await settle(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Bad name. Use letters and digits.')),
      isSemantics(isLiveRegion: true),
    );
    final dismiss = find.bySemanticsLabel('Dismiss');
    expect(tester.getSemantics(dismiss), isSemantics(isButton: true, hasTapAction: true));
    await tester.tap(dismiss);
    await settle(tester);
    expect(find.text('Bad name'), findsNothing);
    await finish(tester, env);
  });

  testApp('a connection list that cannot be read says so plainly and can be retried', (tester) async {
    var reads = 0;
    final env = await pumpApp(
      tester,
      location: '/connections',
      overrides: [
        connectionsProvider.overrideWith((ref) {
          reads++;
          return Stream<List<ConnectionProfile>>.error(AppException(FailureKind.storage, 'database is locked'));
        }),
      ],
    );
    expect(find.text('Could not read the connections.'), findsOneWidget);
    expect(find.text('database is locked'), findsOneWidget);
    final before = reads;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(reads, greaterThan(before));
    await finish(tester, env);
  });
}
