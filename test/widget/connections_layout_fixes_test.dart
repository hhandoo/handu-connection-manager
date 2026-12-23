// Fixes from the review of the overview, connections and settings pages: a
// failed SFTP read keeps the SSH side of the overview; the group chooser shows
// when the tree steps aside; the details buttons wrap at larger text; Quick
// Connect names its fields; the About links shrink their address.

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testApp('a failed SFTP read keeps the saved SSH connections on the overview', (tester) async {
    final env = await pumpApp(
      tester,
      before: (env) => env.connections.upsert(
        ConnectionProfile(
          id: 'web',
          name: 'web-1',
          host: 'web-1.example.com',
          username: 'deploy',
          createdAt: at,
          updatedAt: at,
          lastConnectedAt: at,
        ),
      ),
      overrides: [sftpProfilesProvider.overrideWith((ref) => Stream.error(StateError('disk I/O error')))],
    );
    expect(find.text('Could not read your saved connections.'), findsNothing);
    expect(find.text('Welcome to handuLINK'), findsNothing);
    expect(find.text('web-1'), findsWidgets, reason: 'the SSH connection still shows');
    expect(find.text('Could not read your SFTP connections.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Save a file server to browse and transfer files.'), findsNothing);
    await finish(tester, env);
  });

  testApp('a failed SFTP read with no SSH connections still shows the error, not the welcome page', (tester) async {
    final env = await pumpApp(
      tester,
      overrides: [sftpProfilesProvider.overrideWith((ref) => Stream.error(StateError('disk I/O error')))],
    );
    expect(find.text('Welcome to handuLINK'), findsNothing);
    expect(find.text('Could not read your saved connections.'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('with a connection open on a narrow page, a group chooser takes the tree\'s place', (tester) async {
    final env = await pumpApp(tester, data: true, size: const Size(1024, 720), location: '/connections');
    // The tree shows, so no chooser.
    expect(find.widgetWithText(OutlineButton, 'All groups'), findsNothing);
    await tester.tap(find.text('server-1').first);
    await settle(tester);
    final chooser = find.widgetWithText(OutlineButton, 'All groups');
    expect(chooser, findsOneWidget, reason: 'the tree is hidden, so the active group needs a control');
    expectNoOverflow(tester);
    await tester.tap(chooser);
    await settle(tester);
    await tester.tap(find.text('Production').last);
    await settle(tester);
    expect(find.widgetWithText(OutlineButton, 'Production'), findsOneWidget);
    // Closing the details brings the tree back and the chooser goes.
    await tester.tap(find.bySemanticsLabel('Close').first);
    await settle(tester);
    expect(find.widgetWithText(OutlineButton, 'Production'), findsNothing);
    await finish(tester, env);
  });

  for (final scale in [1.5, 2.0]) {
    testApp('the connection details buttons wrap at text x$scale', (tester) async {
      final env = await pumpApp(tester, data: true, size: const Size(960, 600), location: '/connections?id=c1');
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await settle(tester);
      expectNoOverflow(tester);
      final connect = find.widgetWithText(PrimaryButton, 'Connect');
      final label = find.descendant(of: connect, matching: find.text('Connect'));
      // The label keeps one line: as tall as a line, not a column of letters.
      expect(tester.getSize(label).height, lessThan(14 * scale * 2));
      expect(tester.getSize(connect).width, greaterThan(tester.getSize(label).width));
      expect(find.widgetWithText(OutlineButton, 'Edit'), findsOneWidget);
      await finish(tester, env);
    });
  }

  testApp('Quick Connect names its fields after text is typed', (tester) async {
    final semantics = tester.ensureSemantics();
    final env = await pumpApp(tester, data: true);
    final address = find.bySemanticsLabel(RegExp('^Address'));
    expect(address, findsOneWidget);
    await tester.enterText(address, 'root@x');
    await tester.pump();
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp('^Address')));
    expect(node.label, startsWith('Address'));
    expect(node.value, 'root@x');
    expect(node.flagsCollection.isTextField, isTrue);
    expect(find.bySemanticsLabel(RegExp('^Sign-in method')), findsOneWidget);
    semantics.dispose();
    await finish(tester, env);
  });

  testApp('the About links fit at text x2.0 on a 960 px window', (tester) async {
    final env = await pumpApp(tester, size: const Size(960, 600), location: '/settings?section=about');
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await settle(tester);
    expectNoOverflow(tester);
    await finish(tester, env);
  });
}
