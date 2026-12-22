import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/settings/backup_service.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// A read that fails until [_Disk.fixed] is set, as a broken database would.
class _Disk {
  bool fixed = false;

  Stream<List<T>> Function(Ref) read<T>() =>
      (ref) => fixed ? Stream.value(<T>[]) : Stream<List<T>>.error(StateError('open failed: password=hunter2'));
}

void main() {
  setUpAll(loadAppFonts);

  Future<void> failThenRetry(
    WidgetTester tester, {
    required String location,
    required Override Function(_Disk disk) override,
    required String error,
    required String empty,
  }) async {
    final disk = _Disk();
    final env = await pumpApp(tester, location: location, overrides: [override(disk)]);
    expect(find.text(error), findsOneWidget);
    expect(find.text(empty), findsNothing, reason: 'a failed read must not look like an empty list');
    expect(find.textContaining('hunter2'), findsNothing, reason: 'the cause is redacted, not raw');
    disk.fixed = true;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text(error), findsNothing);
    expect(find.text(empty), findsOneWidget);
    await finish(tester, env);
  }

  testWidgets('snippets: a failed read shows an error with Retry, not "No snippets yet"', (tester) async {
    await failThenRetry(
      tester,
      location: '/snippets',
      override: (disk) => snippetsProvider.overrideWith(disk.read<CommandSnippet>()),
      error: 'Could not read your snippets.',
      empty: 'No snippets yet',
    );
  });

  testWidgets('forwarding: a failed read shows an error with Retry, not "No forwarding rules"', (tester) async {
    await failThenRetry(
      tester,
      location: '/forwarding',
      override: (disk) => forwardRulesProvider.overrideWith(disk.read<PortForwardRule>()),
      error: 'Could not read your forwarding rules.',
      empty: 'No forwarding rules',
    );
  });

  testWidgets('endpoints: a failed read offers Retry', (tester) async {
    await failThenRetry(
      tester,
      location: '/endpoints',
      override: (disk) => endpointsProvider.overrideWith(disk.read<Endpoint>()),
      error: 'Could not read the endpoints.',
      empty: 'No endpoints yet',
    );
  });

  testWidgets('copying an event\'s details says so', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final env = await pumpApp(tester, data: true, location: '/activity');
    await tester.tap(find.textContaining('Could not connect to').first);
    await settle(tester);
    await tester.tap(find.text('Copy'));
    await settle(tester);
    expect(copied, hasLength(1));
    expect(find.text('Event details copied'), findsOneWidget);
    await finish(tester, env);
  });

  test('an import summary uses real plurals', () {
    final s = ImportSummary()
      ..connections = 1
      ..groups = 2
      ..keys = 1
      ..proxies = 1;
    expect(s.toString(), startsWith('1 connection, 2 groups, 0 credentials, 1 key, 0 snippets'));
    expect(s.toString(), endsWith(', 1 proxy'));
  });
}
