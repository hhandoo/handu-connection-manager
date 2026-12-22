import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/sftp/file_source.dart';
import 'package:handu_link/features/sftp/ui/file_pane.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/fonts.dart';
import '../support/test_env.dart';

/// A server whose listings come back when the test says so.
class _SlowSource implements FileSource {
  _SlowSource(this.folders, {this.isRemote = true});

  final Map<String, List<String>> folders;

  /// While set, reading [heldDir] waits for it.
  Completer<void>? hold;
  String? heldDir;
  int reads = 0;

  @override
  Future<List<FileEntry>> list(String dir) async {
    reads++;
    if (dir == heldDir) await hold?.future;
    final names = folders[dir];
    if (names == null) throw const FileSystemException('No such folder');
    return [for (final n in names) FileEntry(name: n, path: p.posix.join(dir, n), isDirectory: !n.contains('.'))];
  }

  @override
  Future<String> home() async => '/';
  @override
  final bool isRemote;
  @override
  p.Context get pathContext => p.posix;
  @override
  String? get root => null;
  @override
  bool get hasPermissions => false;
  @override
  String get cacheId => isRemote ? 'slow' : 'slow-local';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A folder that records what it is asked to rename or create.
class _RecordingSource implements FileSource {
  _RecordingSource({this.isRemote = true, p.Context? pathContext}) : pathContext = pathContext ?? p.posix;

  @override
  final bool isRemote;
  @override
  final p.Context pathContext;
  String get dir => pathContext.separator;
  final renamed = <(String, String)>[];
  final made = <String>[];

  @override
  Future<List<FileEntry>> list(String dir) async => [
    FileEntry(name: 'a.txt', path: pathContext.join(dir, 'a.txt'), isDirectory: false),
  ];
  @override
  Future<void> rename(String from, String to) async => renamed.add((from, to));
  @override
  Future<void> mkdir(String path) async => made.add(path);
  @override
  Future<String> home() async => dir;
  @override
  String? get root => null;
  @override
  bool get hasPermissions => false;
  @override
  String get cacheId => 'recording-$isRemote';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(loadAppFonts);

  Future<TestEnv> pumpPane(WidgetTester tester, FileSource src) async {
    final env = TestEnv();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(env.db), secretStoreProvider.overrideWithValue(env.secrets)],
        child: ShadcnApp(
          theme: AppTheme.build(const AppSettings(), Brightness.dark),
          home: Scaffold(
            child: FilePane(title: 'Remote', source: src, onTransfer: (_) async {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return env;
  }

  Future<void> answer(WidgetTester tester, String text, String button) async {
    await tester.enterText(find.descendant(of: find.byType(AppDialog), matching: find.byType(TextField)), text);
    await tester.tap(find.widgetWithText(PrimaryButton, button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> rename(WidgetTester tester, String name) async {
    await tester.tap(find.text('a.txt'));
    // A row also takes double taps, so a single one counts once that time is up.
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pump();
    await answer(tester, name, 'Rename');
  }

  Future<void> newFolder(WidgetTester tester, String name) async {
    await tester.tap(find.byIcon(LucideIcons.folderPlus));
    await tester.pump();
    await answer(tester, name, 'Create');
  }

  // An error stays for 7 seconds, then fades.
  Future<void> toastsGone(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(seconds: 1));
  }

  const moveHint = 'Names cannot contain path separators; use Move to… to put it in another folder.';

  testWidgets('rename and new folder take a name, not a path', (tester) async {
    for (final src in [_RecordingSource(), _RecordingSource(isRemote: false, pathContext: p.windows)]) {
      final env = await pumpPane(tester, src);
      final dir = src.dir;
      final refused = [
        'sub/x',
        '/etc/x',
        '..',
        ' . ',
        if (src.pathContext == p.windows) ...[r'sub\x', r'C:\x', r'\x', r'\\host\share\x'],
      ];
      for (final name in refused) {
        final dots = name.trim() == '.' || name.trim() == '..';
        final notAName = '"${name.trim()}" is not a name.';
        await rename(tester, name);
        expect(find.text(dots ? notAName : moveHint), findsOneWidget, reason: name);
        await toastsGone(tester);
        await newFolder(tester, name);
        expect(
          find.text(dots ? notAName : 'Folder names cannot contain path separators.'),
          findsOneWidget,
          reason: name,
        );
        await toastsGone(tester);
      }
      expect(src.renamed, isEmpty);
      expect(src.made, isEmpty);

      await rename(tester, ' b.txt ');
      expect(src.renamed, [(src.pathContext.join(dir, 'a.txt'), src.pathContext.join(dir, 'b.txt'))]);
      await newFolder(tester, ' logs ');
      expect(src.made, [src.pathContext.join(dir, 'logs')]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 8));
      await env.dispose();
    }
  });

  testWidgets('a refresh never replaces the folder opened since, nor reads the one being left', (tester) async {
    final env = TestEnv();
    addTearDown(env.dispose);
    final src = _SlowSource({
      '/': ['a', 'b'],
      '/a': ['in-a.txt'],
      '/b': ['in-b.txt'],
    });
    final token = ValueNotifier(0);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(env.db), secretStoreProvider.overrideWithValue(env.secrets)],
        child: ShadcnApp(
          theme: AppTheme.build(const AppSettings(), Brightness.dark),
          home: Scaffold(
            child: ValueListenableBuilder<int>(
              valueListenable: token,
              builder: (_, t, _) => FilePane(title: 'Remote', source: src, refreshToken: t, onTransfer: (_) async {}),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    FilePaneState pane() => tester.state<FilePaneState>(find.byType(FilePane));
    Future<void> open(String dir) async {
      await tester.enterText(find.descendant(of: find.byType(FilePane), matching: find.byType(TextField)), dir);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }

    await open('/a');
    expect(pane().currentDir, '/a');
    expect(find.text('in-a.txt'), findsOneWidget);

    // A transfer finishes: /a is read again, slowly. Meanwhile the user opens /b.
    src
      ..heldDir = '/a'
      ..hold = Completer<void>();
    token.value++;
    await tester.pump();
    await open('/b');
    expect(pane().currentDir, '/b');
    expect(find.text('in-b.txt'), findsOneWidget);

    src.hold!.complete();
    await tester.pump();
    await tester.pump();
    expect(pane().currentDir, '/b', reason: 'the late answer for /a is dropped');
    expect(find.text('in-b.txt'), findsOneWidget);
    expect(find.text('in-a.txt'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing, reason: 'nothing is left loading');

    // The other way round: the user opens /a, which is slow, and a transfer
    // finishes meanwhile. The refresh reads /a, not the folder being left.
    src
      ..heldDir = '/a'
      ..hold = Completer<void>();
    await open('/a');
    token.value++;
    await tester.pump();
    src.hold!.complete();
    await tester.pump();
    await tester.pump();
    expect(pane().currentDir, '/a', reason: 'the folder the user opened');
    expect(find.text('in-a.txt'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a file dropped on the other pane is sent that way, never back where it came from', (tester) async {
    final env = TestEnv();
    final remote = _SlowSource({
      '/': ['server.csv'],
    });
    final local = _SlowSource({
      '/': ['mine.txt'],
    }, isRemote: false);
    final received = <String>[];
    FilePane pane(String title, FileSource src) => FilePane(
      title: title,
      source: src,
      onTransfer: (e) async => received.add('$title sends ${e.map((x) => x.name)}'),
      onReceive: (e) async => received.add('$title receives ${e.map((x) => x.name)}'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(env.db), secretStoreProvider.overrideWithValue(env.secrets)],
        child: ShadcnApp(
          theme: AppTheme.build(const AppSettings(), Brightness.dark),
          home: Scaffold(
            child: Row(
              children: [
                Expanded(child: pane('Local', local)),
                Expanded(child: pane('Remote', remote)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    Future<void> drag(String name, Finder to) async {
      final g = await tester.startGesture(tester.getCenter(find.text(name)));
      await tester.pump(const Duration(milliseconds: 50));
      await g.moveTo(tester.getCenter(to));
      await tester.pump(const Duration(milliseconds: 50));
      await g.up();
      await tester.pump(const Duration(milliseconds: 100));
    }

    await drag('server.csv', find.text('mine.txt'));
    await drag('mine.txt', find.text('server.csv'));
    expect(received, ['Local receives (server.csv)', 'Remote receives (mine.txt)']);
    addTearDown(env.dispose);
  });
}
