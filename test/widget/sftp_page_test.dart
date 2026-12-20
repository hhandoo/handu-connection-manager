import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/sftp/file_source.dart';
import 'package:handu_link/features/sftp/ui/file_pane.dart';
import 'package:handu_link/features/sftp/ui/sftp_page.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Future<void> settleFiles(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  SftpProfile server(String localPath) => SftpProfile(
    id: 's',
    name: 'Files',
    host: 'files.example.com',
    username: 'u',
    localPath: localPath,
    createdAt: at,
    updatedAt: at,
  );

  LocalFileSource localSource(WidgetTester tester) =>
      tester.widget<FilePane>(find.byWidgetPredicate((w) => w is FilePane && w.title == 'LOCAL')).source!
          as LocalFileSource;

  testApp('a network path as the local start folder is not opened', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/sftp',
      overrides: [
        sftpSessionProvider.overrideWith(
          (ref) => SftpSessionState(serverId: 's', server: server(r'\\attacker\share'), label: 'Files'),
        ),
      ],
    );
    await settleFiles(tester);
    expect(localSource(tester).startPath, isEmpty, reason: 'the home folder is shown instead');
    expect(find.text('The local start folder is a network path, so the home folder is shown.'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('the local start folder opens and stays put when the page rebuilds', (tester) async {
    final dir = Directory.systemTemp.createTempSync('sftp-local-');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/marker.txt').writeAsStringSync('x');
    final env = await pumpApp(
      tester,
      location: '/sftp',
      overrides: [
        sftpSessionProvider.overrideWith(
          (ref) => SftpSessionState(serverId: 's', server: server(dir.path), label: 'Files'),
        ),
      ],
    );
    await settleFiles(tester);
    final source = localSource(tester);
    expect(source.startPath, dir.path);
    expect(find.text('marker.txt'), findsOneWidget);

    // The session changes (as on disconnecting) but the server stays: the
    // local side is the same source, so the pane keeps its folder.
    final container = ProviderScope.containerOf(tester.element(find.byType(SftpPage)));
    container.read(sftpSessionProvider.notifier).state = container.read(sftpSessionProvider).disconnected();
    await settleFiles(tester);
    expect(identical(localSource(tester), source), isTrue);
    await finish(tester, env);
  });

  testApp('the SFTP editor refuses a network path as the local start folder', (tester) async {
    final env = await pumpApp(tester, location: '/sftp/servers');
    Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);
    await tester.tap(find.text('New SFTP connection').first);
    await settle(tester);
    final host = find.ancestor(of: find.text('files.example.com or 10.0.0.5'), matching: find.byType(TextField));
    await tester.enterText(host, 'nas.example.com');
    final local = find.ancestor(of: find.text('Home folder'), matching: find.byType(TextField));
    await tester.enterText(local, r'\\attacker\share');
    await settle(tester);
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);
    expect(find.byType(AppDialog), findsOneWidget);
    expect(find.text('Use a folder on this computer, not a network path.'), findsOneWidget);
    expect(await tester.runAsync(env.sftpProfiles.getAll), isEmpty);

    await tester.enterText(local, '/srv/files');
    await settle(tester);
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);
    expect(find.byType(AppDialog), findsNothing);
    expect((await tester.runAsync(env.sftpProfiles.getAll))!.single.localPath, '/srv/files');
    await finish(tester, env);
  });
}
