import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/security/private_files.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/activity/activity_page.dart';
import 'package:handu_link/shared/shell/app_shell.dart' show Sidebar;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/saving_file_picker.dart';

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

    // The category filter offers only what the app records: no Jobs (removed
    // after 0.3.0) and no categories of modules that don't exist yet.
    await tester.tap(find.text('All categories'));
    await settle(tester);
    expect(find.text('File transfers'), findsOneWidget);
    for (final unused in ['Jobs', 'Commands', 'Services', 'Containers', 'Databases', 'Automation']) {
      // The sidebar has an Automation group of its own; only the menu counts.
      final inSidebar = find.descendant(of: find.byType(Sidebar), matching: find.text(unused));
      expect(find.text(unused).evaluate().length, inSidebar.evaluate().length, reason: unused);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(activityFilterCategories, isNot(contains(ActivityCategory.job)));
    expect(activityFilterCategories, contains(ActivityCategory.system));
    await settle(tester);

    // Turning recording off says so on the page.
    final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
    await container.read(settingsProvider.notifier).update((s) => s.copyWith(recordActivity: false));
    await settle(tester);
    expect(find.textContaining('Recording is turned off'), findsOneWidget);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('an export is saved readable by this user only', (tester) async {
    final picker = SavingFilePicker.install(tester);
    final env = await pumpApp(tester, data: true, location: '/activity');
    await tester.tap(find.text('Export…'));
    await settle(tester);
    await tester.tap(find.widgetWithText(PrimaryButton, 'CSV'));
    await settle(tester);
    expect(picker.saved.single, endsWith('.csv'));
    // It names hosts, users and paths, like the app's other files.
    if (PrivateFiles.applies) expect(await picker.modeOfSaved(tester), 0x180);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
