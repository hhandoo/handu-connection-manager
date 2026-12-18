import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/app/theme/app_theme.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/sftp/directory_size.dart';
import 'package:handu_connection_manager/features/sftp/ui/directory_size_panel.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/fonts.dart';

DirectorySizeResult _result(DirectorySizeStatus status, {bool cached = false, List<String> unreadable = const []}) =>
    DirectorySizeResult(
      path: '/var/log',
      name: 'log',
      status: status,
      bytes: 5 * 1024 * 1024,
      files: 120,
      directories: 7,
      symlinks: 2,
      unreadable: unreadable,
      elapsed: const Duration(seconds: 3),
      startedAt: DateTime.now().subtract(const Duration(minutes: 5)),
      currentPath: status == DirectorySizeStatus.running ? '/var/log/journal' : null,
      error: status == DirectorySizeStatus.failed ? 'Permission denied' : null,
      cached: cached,
    );

void main() {
  setUpAll(loadAppFonts);

  Future<List<String>> pump(WidgetTester tester, DirectorySizeResult r) async {
    final calls = <String>[];
    await tester.pumpWidget(
      ShadcnApp(
        theme: AppTheme.build(const AppSettings(), Brightness.dark),
        home: Align(
          alignment: Alignment.bottomCenter,
          child: DirectorySizePanel(
            result: r,
            onCancel: () => calls.add('cancel'),
            onRecalculate: () => calls.add('recalculate'),
            onDismiss: () => calls.add('dismiss'),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    return calls;
  }

  testWidgets('while running: progress, current folder and Cancel', (tester) async {
    final calls = await pump(tester, _result(DirectorySizeStatus.running));
    expect(find.text('/var/log/journal'), findsOneWidget);
    expect(find.textContaining('Calculating'), findsOneWidget);
    expect(find.textContaining('≥ '), findsOneWidget, reason: 'a running total is a lower bound');
    await tester.tap(find.text('Cancel'));
    expect(calls, ['cancel']);
  });

  testWidgets('complete: exact total, counts and duration', (tester) async {
    final calls = await pump(tester, _result(DirectorySizeStatus.complete));
    expect(find.text('5.0 MB'), findsOneWidget);
    expect(find.textContaining('120 files · 7 folders · 2 links not followed'), findsOneWidget);
    expect(find.text('Complete in 3s'), findsOneWidget);
    expect(find.text('Cached'), findsNothing);
    await tester.tap(find.text('Recalculate'));
    expect(calls, ['recalculate']);
  });

  testWidgets('incomplete is never shown as complete', (tester) async {
    await pump(tester, _result(DirectorySizeStatus.incomplete, unreadable: ['/var/log/private']));
    expect(find.text('≥ 5.0 MB'), findsOneWidget);
    expect(find.textContaining('Incomplete: 1 folder could not be read'), findsOneWidget);
    expect(find.textContaining('Complete in'), findsNothing);
  });

  testWidgets('a cached result is labelled with its age', (tester) async {
    await pump(tester, _result(DirectorySizeStatus.complete, cached: true));
    expect(find.text('Cached'), findsOneWidget);
    expect(find.textContaining('measured 5m ago'), findsOneWidget);
  });

  testWidgets('failed shows the reason', (tester) async {
    await pump(tester, _result(DirectorySizeStatus.failed));
    expect(find.text('Permission denied'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
  });
}
