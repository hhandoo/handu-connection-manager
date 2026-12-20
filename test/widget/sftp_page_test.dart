import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/features/sftp/file_source.dart';
import 'package:handu_link/features/sftp/transfer_queue.dart';
import 'package:handu_link/features/sftp/ui/file_pane.dart';
import 'package:handu_link/features/sftp/ui/sftp_page.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/common.dart';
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

  testApp('going to another page and back opens each pane where it was left', (tester) async {
    final dir = Directory.systemTemp.createTempSync('sftp-visit-');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/start.txt').writeAsStringSync('x');
    Directory('${dir.path}/logs').createSync();
    File('${dir.path}/logs/today.log').writeAsStringSync('x');
    Directory('${dir.path}/old').createSync();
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
    expect(find.text('start.txt'), findsOneWidget);
    FilePaneState local() =>
        tester.state<FilePaneState>(find.byWidgetPredicate((w) => w is FilePane && w.title == 'LOCAL'));
    Future<void> openFolder(String path) async {
      final field = find.descendant(
        of: find.byWidgetPredicate((w) => w is FilePane && w.title == 'LOCAL'),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, path);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settleFiles(tester);
    }

    await openFolder('${dir.path}/logs');
    expect(find.text('today.log'), findsOneWidget);
    rootNavigatorKey.currentContext!.go('/settings');
    await settle(tester);
    expect(find.byType(FilePane), findsNothing);

    // Back: the folder and its listing are there in the first frame.
    rootNavigatorKey.currentContext!.go('/sftp');
    await tester.pump();
    expect(local().currentDir, '${dir.path}/logs');
    expect(find.text('today.log'), findsOneWidget);
    expect(find.byType(LoadingState), findsNothing);
    await settleFiles(tester);
    expect(find.text('today.log'), findsOneWidget);

    // Home still goes to the start folder.
    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate((w) => w is FilePane && w.title == 'LOCAL'),
        matching: find.byIcon(LucideIcons.house),
      ),
    );
    await settleFiles(tester);
    expect(local().currentDir, dir.path);

    // A folder that is gone by the next visit: the start folder instead.
    await openFolder('${dir.path}/old');
    rootNavigatorKey.currentContext!.go('/settings');
    await settle(tester);
    Directory('${dir.path}/old').deleteSync();
    rootNavigatorKey.currentContext!.go('/sftp');
    await settleFiles(tester);
    expect(local().currentDir, dir.path);
    expect(find.text('start.txt'), findsOneWidget);
    expect(find.byType(ErrorPanel), findsNothing);
    await finish(tester, env);
  });

  testApp('finished transfers refresh only the side they changed, a few times a second at most', (tester) async {
    final dir = Directory.systemTemp.createTempSync('sftp-refresh-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final queue = _ReportingQueue();
    final env = await pumpApp(
      tester,
      location: '/sftp',
      overrides: [
        sftpSessionProvider.overrideWith(
          (ref) => SftpSessionState(serverId: 's', server: server(dir.path), label: 'Files'),
        ),
        transferQueueProvider.overrideWith((ref) => queue),
      ],
    );
    await settleFiles(tester);
    int token(String title) =>
        tester.widget<FilePane>(find.byWidgetPredicate((w) => w is FilePane && w.title == title)).refreshToken;
    final local0 = token('LOCAL'), remote0 = token('REMOTE');

    // A folder of small files comes down: 40 downloads in 0.4 s, more still running.
    queue.running = 3;
    for (var i = 0; i < 40; i++) {
      queue.finish(TransferDirection.download);
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump(SftpPage.refreshEvery);
    expect(token('LOCAL') - local0, inInclusiveRange(1, 2), reason: 'read again a few times, not 40');
    expect(token('REMOTE'), remote0, reason: 'a download changes nothing on the server');

    // The last one ends: the local side is read at once.
    final local1 = token('LOCAL');
    queue.running = 0;
    queue.finish(TransferDirection.download);
    await tester.pump();
    expect(token('LOCAL'), local1 + 1);

    // An upload changes the server's side only.
    queue.finish(TransferDirection.upload);
    await tester.pump();
    expect(token('REMOTE'), remote0 + 1);
    expect(token('LOCAL'), local1 + 1);

    // Progress alone reads nothing again.
    queue.running = 1;
    for (var i = 0; i < 10; i++) {
      queue.progress();
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(token('REMOTE'), remote0 + 1);
    expect(token('LOCAL'), local1 + 1);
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

/// Reports finished transfers without moving any bytes.
class _ReportingQueue extends TransferQueue {
  int running = 0;
  int _uploads = 0;
  int _downloads = 0;

  void finish(TransferDirection direction) {
    direction == TransferDirection.upload ? _uploads++ : _downloads++;
    notifyListeners();
  }

  void progress() => notifyListeners();

  @override
  int get activeCount => running;
  @override
  int get uploadsCompleted => _uploads;
  @override
  int get downloadsCompleted => _downloads;
}
