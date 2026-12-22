import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/sftp/transfer_queue.dart';
import 'package:handu_link/features/sftp/ui/sftp_page.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/fonts.dart';
import '../support/test_env.dart';

/// A connection that is up or down as the test says.
class _Connection implements SshConnection {
  _Connection({this.isConnected = true});
  @override
  bool isConnected;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A queue that shows the tasks it is given and retries by queueing again.
class _Queue extends TransferQueue {
  _Queue(this.items);
  final List<TransferTask> items;
  @override
  List<TransferTask> get tasks => List.unmodifiable(items);
  @override
  TransferTask? retry(TransferTask task) {
    task.status = TransferStatus.queued;
    notifyListeners();
    return task;
  }
}

TransferTask _task(String name, TransferStatus status, {String? error, bool connected = true}) =>
    TransferTask(
        id: name,
        direction: TransferDirection.upload,
        localPath: '/tmp/$name',
        remotePath: '/srv/$name',
        isDirectory: false,
        connection: _Connection(isConnected: connected),
      )
      ..status = status
      ..error = error;

void main() {
  setUpAll(loadAppFonts);

  Future<TestEnv> pumpPanel(WidgetTester tester, TransferQueue queue) async {
    final env = TestEnv();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          secretStoreProvider.overrideWithValue(env.secrets),
          transferQueueProvider.overrideWith((ref) => queue),
        ],
        child: ShadcnApp(
          theme: AppTheme.build(const AppSettings(), Brightness.dark),
          home: const Scaffold(
            child: Align(alignment: Alignment.bottomCenter, child: TransferPanel()),
          ),
        ),
      ),
    );
    await tester.pump();
    return env;
  }

  testWidgets('the header counts transfers by outcome, and failed and cancelled are separate filters', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final queue = _Queue([
      _task('a.txt', TransferStatus.completed),
      _task('b.txt', TransferStatus.failed, error: 'Permission denied'),
      _task('c.txt', TransferStatus.cancelled),
    ]);
    await pumpPanel(tester, queue);
    expect(find.text('1 completed'), findsOneWidget);
    expect(find.text('1 failed'), findsOneWidget);
    expect(find.text('1 cancelled'), findsOneWidget);
    expect(find.text('3 finished'), findsNothing);

    await tester.tap(find.text('Failed 1'));
    await tester.pump();
    expect(find.text('b.txt'), findsOneWidget);
    expect(find.text('c.txt'), findsNothing, reason: 'cancelled transfers have their own filter');
  });

  testWidgets('a filter whose transfers are retried falls back to all of them', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final queue = _Queue([
      _task('a.txt', TransferStatus.completed),
      _task('b.txt', TransferStatus.failed, error: 'Permission denied'),
    ]);
    await pumpPanel(tester, queue);
    await tester.tap(find.text('Failed 1'));
    await tester.pump();
    expect(find.text('a.txt'), findsNothing);

    await tester.tap(find.text('Retry failed'));
    await tester.pump();
    expect(find.text('a.txt'), findsOneWidget, reason: 'the list shows all transfers again');
    expect(find.text('b.txt'), findsOneWidget);
    final all = tester.widget<Toggle>(find.ancestor(of: find.text('All'), matching: find.byType(Toggle)));
    expect(all.value, isTrue, reason: 'and says so');
  });

  testWidgets('the full error of a failed transfer can be read, and a lost connection says how to retry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const error = 'Upload failed: permission denied on /var/www/html/assets/images/a-very-long-name.png';
    final queue = _Queue([_task('b.txt', TransferStatus.failed, error: error, connected: false)]);
    await pumpPanel(tester, queue);
    expect(find.text('Reconnect to retry'), findsOneWidget);
    expect(find.byIcon(LucideIcons.rotateCw), findsNothing);

    await tester.tap(find.byIcon(LucideIcons.info));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: find.byType(AppDialog), matching: find.text(error)), findsOneWidget);
    expect(find.text('Reconnect to the server to retry.'), findsOneWidget);
  });
}
