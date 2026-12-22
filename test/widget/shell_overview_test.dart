import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/configuration/app_identity.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/dashboard/dashboard_page.dart';
import 'package:handu_link/features/sftp/transfer_queue.dart';
import 'package:handu_link/shared/shell/app_shell.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  test('SFTP and transfer settings round-trip and fall back safely', () {
    const s = AppSettings(
      sftpConflictPolicy: TransferConflictPolicy.rename,
      sftpPreserveTimestamps: false,
      sftpShowHiddenFiles: true,
      transferConcurrency: 5,
    );
    final back = AppSettings.fromJson(s.toJson());
    expect(back.sftpConflictPolicy, TransferConflictPolicy.rename);
    expect(back.sftpPreserveTimestamps, isFalse);
    expect(back.sftpShowHiddenFiles, isTrue);
    expect(back.transferConcurrency, 5);

    final old = AppSettings.fromJson(const {'transferConcurrency': 99, 'sftpConflictPolicy': 'nonsense'});
    expect(old.transferConcurrency, 8);
    expect(old.sftpConflictPolicy, TransferConflictPolicy.ask);
    expect(AppSettings.fromJson(const {}).sftpPreserveTimestamps, isTrue);
  });

  test('the transfer queue limit is clamped and can change while it runs', () {
    final q = TransferQueue(maxConcurrent: 0);
    expect(q.maxConcurrent, 1);
    q.maxConcurrent = 20;
    expect(q.maxConcurrent, 8);
    q.dispose();
  });

  test('the update-check note is shown to older settings and stays dismissed', () {
    expect(AppSettings.fromJson(const {}).updateCheckNoticeSeen, isFalse);
    expect(AppSettings.fromJson(const AppSettings(updateCheckNoticeSeen: true).toJson()).updateCheckNoticeSeen, isTrue);
    expect(const AppSettings().checkForUpdates, isTrue, reason: 'the default is unchanged');
  });

  testApp('the overview says once that it checks GitHub for updates', (tester) async {
    // Tall enough that the note, at the end of the page, is built.
    final env = await pumpApp(tester, data: true, size: const Size(1360, 2400));
    final container = ProviderScope.containerOf(tester.element(find.byType(TopBar)));
    expect(find.text(UpdateCheckNote.message), findsOneWidget);
    expect(UpdateCheckNote.message, startsWith(AppIdentity.name));

    await tester.tap(find.descendant(of: find.byType(UpdateCheckNote), matching: find.byIcon(LucideIcons.x)));
    await settle(tester);
    expect(find.text(UpdateCheckNote.message), findsNothing);
    expect(container.read(settingsProvider).updateCheckNoticeSeen, isTrue);
    expect(container.read(settingsProvider).checkForUpdates, isTrue);
    await finish(tester, env);
  });

  testApp('the update-check note is not shown while the check is off', (tester) async {
    final env = await pumpApp(tester, settings: const AppSettings(checkForUpdates: false));
    expect(find.text('Quick connect'), findsOneWidget);
    expect(find.text(UpdateCheckNote.message), findsNothing);
    await finish(tester, env);
  });

  testApp('the top bar switches the theme', (tester) async {
    final env = await pumpApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(TopBar)));
    expect(container.read(settingsProvider).themePreference, ThemePreference.dark);

    await tester.tap(find.descendant(of: find.byType(ThemeMenuButton), matching: find.byIcon(LucideIcons.moon)));
    await settle(tester);
    await tester.tap(find.text('Light'));
    await settle(tester);
    expect(container.read(settingsProvider).themePreference, ThemePreference.light);
    expect(find.descendant(of: find.byType(ThemeMenuButton), matching: find.byIcon(LucideIcons.sun)), findsOneWidget);
    await finish(tester, env);
  });

  testApp('the overview counts SSH and SFTP connections separately', (tester) async {
    final env = await pumpApp(
      tester,
      before: (env) async {
        await env.sftpProfiles.upsert(
          SftpProfile(
            id: 's',
            name: 'Media library',
            host: 'nas.local',
            username: 'me',
            favorite: true,
            createdAt: at,
            updatedAt: at,
          ),
        );
      },
    );
    expect(find.text('Overview'), findsWidgets);
    expect(find.text('SFTP connections'), findsWidgets);
    expect(find.text('Media library'), findsOneWidget, reason: 'listed even with no SSH connections');
    expect(find.text('Welcome to handuLINK'), findsNothing);
    expectNoOverflow(tester);
    await finish(tester, env);
  });

  testApp('the welcome page shows only once the saved connections are read', (tester) async {
    final connections = StreamController<List<ConnectionProfile>>();
    addTearDown(connections.close);
    final env = await pumpApp(tester, overrides: [connectionsProvider.overrideWith((ref) => connections.stream)]);
    expect(find.text('Welcome to handuLINK'), findsNothing, reason: 'still reading them');
    connections.add(const []);
    await settle(tester);
    expect(find.text('Welcome to handuLINK'), findsOneWidget, reason: 'there are none');
    await finish(tester, env);
  });
}
