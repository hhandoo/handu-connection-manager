import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_connection_manager/app/app.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/features/settings/ui/settings_page.dart';
import 'package:handu_connection_manager/core/platform/platform_info.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/connections/ui/import_dialogs.dart';
import 'package:handu_connection_manager/shared/dialogs/app_dialogs.dart';
import 'package:handu_connection_manager/shared/shell/app_shell.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  late Directory phoneFiles;
  setUp(() {
    phoneFiles = Directory.systemTemp.createTempSync('phone_files');
    PlatformInfo.debugIsAndroid = true;
    PlatformInfo.mobileFilesDirectory = phoneFiles.path;
  });
  tearDown(() {
    PlatformInfo.debugIsAndroid = null;
    PlatformInfo.mobileFilesDirectory = null;
    phoneFiles.deleteSync(recursive: true);
  });

  void testPhone(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.android));

  const portrait = Size(360, 740);
  const landscape = Size(780, 360);

  /// Writes a picture of every screen to the given folder:
  ///
  ///   flutter test --update-goldens --dart-define=PHONE_SHOTS=/some/folder test/widget/phone_test.dart
  Future<void> shot(WidgetTester tester, String name) async {
    const dir = String.fromEnvironment('PHONE_SHOTS');
    if (dir.isEmpty) return;
    await expectLater(find.byType(HanduConnectionManagerApp), matchesGoldenFile('$dir/$name.png'));
  }

  /// Lets real file access finish, which fake time cannot do.
  Future<void> settleFiles(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  for (final (name, size) in [('portrait', portrait), ('landscape', landscape)]) {
    for (final data in [false, true]) {
      testPhone('every page fits a phone in $name ${data ? 'with data' : 'empty'}', (tester) async {
        final env = await pumpApp(tester, data: data, size: size, pixelRatio: 2);
        final tag = '$name-${data ? 'data' : 'empty'}';
        Future<void> check(String path) async {
          rootNavigatorKey.currentContext!.go(path);
          await settle(tester);
          expect(tester.takeException(), isNull, reason: path);
          expectNoOverflow(tester, reason: path);
          await shot(tester, '$tag-${path.replaceAll(RegExp('[^a-z]+'), '_')}');
        }

        for (final d in AppDestination.values) {
          await check(d.path);
        }
        for (final s in SettingsSection.values.where((s) => s != SettingsSection.shortcuts).map((s) => s.name)) {
          await check('/settings?section=$s');
        }
        if (data) await check('/connections?id=c1');
        await finish(tester, env);
      });
    }
  }

  testPhone('the menu reaches every destination and closes with back', (tester) async {
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2);
    await tester.tap(find.text('More'));
    await settle(tester);
    await shot(tester, 'menu');
    await tester.tap(find.descendant(of: find.byType(Sidebar), matching: find.text('Port forwarding')));
    await settle(tester);
    expect(find.byType(Sidebar), findsNothing);
    expect(find.text('New rule'), findsOneWidget);

    await tester.tap(find.text('More'));
    await settle(tester);
    expect(find.byType(Sidebar), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(Sidebar), findsNothing);
    expect(find.text('New rule'), findsOneWidget, reason: 'back only closed the menu');

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Active sessions'), findsOneWidget, reason: 'back goes to the home page');
    await finish(tester, env);
  });

  testPhone('back never closes the app behind the back of a session', (tester) async {
    // Android closes the app by itself whenever the last value is false.
    var handlesBack = false;
    var exits = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.setFrameworkHandlesBack') handlesBack = call.arguments as bool;
      if (call.method == 'SystemNavigator.pop') exits++;
      return null;
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2);
    expect(handlesBack, isTrue);
    for (final d in AppDestination.values) {
      if (d == AppDestination.dashboard) continue;
      rootNavigatorKey.currentContext!.go(d.path);
      await settle(tester);
      expect(handlesBack, isTrue, reason: d.path);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(exits, 0, reason: '${d.path}: back goes to the home page');
      expect(find.text('Overview'), findsOneWidget, reason: d.path);
    }
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(exits, 1, reason: 'nothing is connected, so the app may close');
    await finish(tester, env);
  });

  testPhone('connection details open on tap and close with back', (tester) async {
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2, location: '/connections');
    await tester.enterText(find.byType(TextField).first, 'host-1.example');
    await settle(tester);
    await tester.tap(find.text('server-1'));
    await settle(tester);
    expect(find.text('Configuration'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Configuration'), findsNothing);
    expect(find.text('server-1'), findsOneWidget);
    await finish(tester, env);
  });

  testPhone('a snippet can run in the background when the app opened on Snippets', (tester) async {
    // Nothing on this page lists connections, so the run must read them itself.
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2, location: '/snippets');
    final open = find.bySemanticsLabel('Run in the background on a server…').last;
    await tester.ensureVisible(open);
    await settle(tester);
    await tester.tap(open);
    await settle(tester);
    expect(find.text('Save a connection first.'), findsNothing);
    await tester.tap(find.text('Continue'));
    await settle(tester);
    expect(find.text('Run in the background'), findsOneWidget);
    await tester.tap(find.text('Choose a server…'));
    await settle(tester);
    expect(find.textContaining('server-1 (deploy@host-1.example.com)'), findsWidgets);
    expectNoOverflow(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await finish(tester, env);
  });

  testPhone('the command palette lists connections when the app opened on Settings', (tester) async {
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2, location: '/settings');
    await tester.tap(find.bySemanticsLabel('Search or run a command'));
    await settle(tester);
    expect(find.text('server-1'), findsWidgets);
    // The palette's own search field, on top of the page.
    await tester.enterText(find.byType(TextField).last, 'disk');
    await settle(tester);
    expect(find.text('Disk usage'), findsWidgets, reason: 'snippets too');
    await finish(tester, env);
  });

  testPhone('settings show a list, then one section', (tester) async {
    final env = await pumpApp(tester, size: portrait, pixelRatio: 2, location: '/settings');
    expect(find.text('Keyboard shortcuts'), findsNothing);
    await tester.tap(find.text('Security'));
    await settle(tester);
    expect(find.text('All settings'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Diagnostics'), findsOneWidget);
    await finish(tester, env);
  });

  testPhone('the connection form fits above the keyboard and hides ssh-agent', (tester) async {
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2, location: '/connections');
    await tester.tap(find.text('New'));
    await settle(tester);
    await shot(tester, 'editor');
    expectNoOverflow(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
    await settle(tester);
    expect(tester.takeException(), isNull);
    await shot(tester, 'editor-keyboard');
    final save = tester.getRect(find.text('Save'));
    expect(save.bottom, lessThanOrEqualTo(portrait.height - 300));
    tester.view.resetViewInsets();
    await settle(tester);
    expect(AuthMethod.available(includeAgent: PlatformInfo.hasSshAgent), isNot(contains(AuthMethod.agent)));
    await finish(tester, env);
  });

  testPhone('quick connect asks for a user name because the phone has none', (tester) async {
    final env = await pumpApp(tester, size: portrait, pixelRatio: 2);
    await tester.enterText(find.byType(TextField).first, 'example.com');
    await tester.tap(find.text('Connect'));
    await settle(tester);
    expect(find.textContaining('root@example.com'), findsOneWidget);
    await finish(tester, env);
  });

  testPhone('menus open on a page and in a dialog, and back closes only the menu', (tester) async {
    final env = await pumpApp(tester, size: portrait, pixelRatio: 2);
    Future<void> check(String value, String other, String shotName) async {
      await tester.tap(find.text(value));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text(other), findsOneWidget);
      await shot(tester, shotName);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(other), findsNothing);
      await tester.tap(find.text(value));
      await settle(tester);
      await tester.tap(find.text(other));
      await settle(tester);
      expect(find.text(value), findsNothing);
      expect(find.text(other), findsOneWidget);
    }

    await check(AuthMethod.password.label, AuthMethod.publicKey.label, 'select');
    await tester.tap(find.text('New SSH connection'));
    await settle(tester);
    await check('Not set', 'Production', 'select-dialog');
    expect(find.text('Save'), findsOneWidget, reason: 'the dialog is still open');
    await finish(tester, env);
  });

  testPhone('long names in the ssh_config import fit a phone', (tester) async {
    final config = File('${phoneFiles.path}/config')
      ..writeAsStringSync(
        'Host a-very-long-alias-that-must-not-push-its-row-off-the-screen\n'
        '  HostName host-0.example.com\n'
        '  User deploy\n',
      );
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2);
    final context = rootNavigatorKey.currentContext!;
    final importer = ProviderScope.containerOf(context, listen: false).read(sshConfigImporterProvider);
    final parsed = importer.parseFile(config.path);
    final candidates = (await tester.runAsync(() => importer.candidates(parsed)))!;
    expect(candidates.single.duplicateOf, isNotNull, reason: 'the row shows the long name it matches');
    if (!context.mounted) return;
    unawaited(
      showAppDialog<void>(
        context,
        (_) => SshConfigImportDialog(path: 'config', parsed: parsed, candidates: candidates),
      ),
    );
    await settle(tester);
    expect(find.textContaining('a-very-long-alias'), findsOneWidget);
    expectNoOverflow(tester);
    await shot(tester, 'dialog-ssh-config');
    await finish(tester, env);
  });

  testPhone('every dialog fits a phone', (tester) async {
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2);
    for (final (path, button) in [
      ('/connections', 'New'),
      ('/connections', 'Import'),
      ('/connections', 'Export'),
      ('/connections', 'All groups'),
      ('/credentials', 'Add password'),
      ('/keys', 'Import'),
      ('/keys', 'Generate'),
      ('/known-hosts', 'Import known_hosts'),
      ('/forwarding', 'New rule'),
      ('/snippets', 'New snippet'),
      ('/settings?section=terminal', 'New profile'),
      ('/settings?section=data', 'Export…'),
    ]) {
      rootNavigatorKey.currentContext!.go(path);
      await settle(tester);
      await tester.tap(find.text(button).first);
      await settle(tester);
      final name = '$path $button';
      expect(tester.takeException(), isNull, reason: name);
      await shot(tester, 'dialog-${name.replaceAll(RegExp('[^A-Za-z]+'), '_')}');
      expectNoOverflow(tester, reason: name);
      final cancel = find.text('Cancel');
      if (cancel.evaluate().isNotEmpty) {
        await tester.tap(cancel);
      } else {
        await tester.binding.handlePopRoute();
      }
      await settle(tester);
    }
    await finish(tester, env);
  });

  testPhone('the phone file list stays inside its folder', (tester) async {
    File('${phoneFiles.path}/notes.txt').writeAsStringSync('hello');
    Directory('${phoneFiles.path}/logs').createSync();
    final env = await pumpApp(tester, data: true, size: portrait, pixelRatio: 2, location: '/sftp');
    await settleFiles(tester);
    await tester.tap(find.text('This phone'));
    await settle(tester);
    expect(find.text('notes.txt'), findsOneWidget);
    await tester.tap(find.text('notes.txt'));
    await settle(tester);
    expect(find.text('1 selected'), findsOneWidget);
    await shot(tester, 'files-selected');
    await tester.tap(find.byIcon(LucideIcons.arrowUp));
    await settleFiles(tester);
    expect(find.text('notes.txt'), findsOneWidget, reason: 'there is no way above the app folder');
    expect(find.textContaining(phoneFiles.parent.path), findsNothing, reason: 'internal paths are not shown');
    await finish(tester, env);
  });
}
