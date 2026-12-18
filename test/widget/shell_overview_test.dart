import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/sftp/transfer_queue.dart';
import 'package:handu_connection_manager/shared/shell/app_shell.dart';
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
    expect(find.text('Welcome to Handu Connection Manager'), findsNothing);
    expectNoOverflow(tester);
    await finish(tester, env);
  });
}
