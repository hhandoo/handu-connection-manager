import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/sftp/file_source.dart';
import 'package:handu_link/features/sftp/ui/file_pane.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/fonts.dart';
import '../support/test_env.dart';

/// A server whose listings come back when the test says so.
class _SlowSource implements FileSource {
  _SlowSource(this.folders);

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
  bool get isRemote => true;
  @override
  p.Context get pathContext => p.posix;
  @override
  String? get root => null;
  @override
  bool get hasPermissions => false;
  @override
  String get cacheId => 'slow';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(loadAppFonts);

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
              builder: (_, t, _) => FilePane(title: 'REMOTE', source: src, refreshToken: t, onTransfer: (_) async {}),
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
}
