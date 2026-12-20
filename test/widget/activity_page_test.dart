import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('activity is searched, filtered and shows an event\'s details', (tester) async {
    final env = await pumpApp(tester, data: true, location: '/activity');
    final rows = find.textContaining('Could not connect to');
    expect(rows, findsNWidgets(ActivityOutcome.values.length));
    expectNoOverflow(tester);

    await tester.enterText(find.byType(TextField).first, 'no event says this');
    await settle(tester);
    expect(rows, findsNothing);
    expect(find.text('Nothing matches'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '');
    await settle(tester);
    expect(rows, findsNWidgets(ActivityOutcome.values.length));

    await tester.tap(rows.first);
    await settle(tester);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Open job'), findsNothing);
    await tester.tap(find.text('Close'));
    await settle(tester);
    expect(find.text('Copy'), findsNothing);

    // Turning recording off says so on the page.
    final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
    await container.read(settingsProvider.notifier).update((s) => s.copyWith(recordActivity: false));
    await settle(tester);
    expect(find.textContaining('Recording is turned off'), findsOneWidget);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
