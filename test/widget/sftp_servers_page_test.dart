import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);

  testApp('an SFTP server is added on its own page, with no SSH connection made for it', (tester) async {
    final env = await pumpApp(tester, location: '/sftp/servers');
    expect(find.text('No SFTP connections yet'), findsOneWidget);

    await tester.tap(find.text('New SFTP connection').first);
    await settle(tester);
    expect(find.text('TRANSFER PREFERENCES'), findsOneWidget);
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);
    expect(find.byType(AppDialog), findsOneWidget, reason: 'a host is required');
    expect(await tester.runAsync(env.sftpProfiles.getAll), isEmpty);

    final fields = inDialog(find.byType(TextField));
    await tester.enterText(fields.at(0), 'Backups');
    final host = find.ancestor(of: find.text('files.example.com or 10.0.0.5'), matching: find.byType(TextField));
    await tester.enterText(host, 'nas.example.com');
    await settle(tester);
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);

    expect(find.byType(AppDialog), findsNothing);
    final saved = (await tester.runAsync(env.sftpProfiles.getAll))!.single;
    expect((saved.name, saved.host, saved.port), ('Backups', 'nas.example.com', 22));
    expect(await tester.runAsync(env.connections.getAll), isEmpty, reason: 'SSH and SFTP records stay separate');
    expect(find.text('Backups'), findsOneWidget);
    expectNoOverflow(tester);
    await finish(tester, env);
  });

  testApp('searching and the favorites filter narrow the list', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/sftp/servers',
      before: (env) async {
        for (final (id, name, fav) in [('a', 'Media', true), ('b', 'Archive', false)]) {
          await env.sftpProfiles.upsert(
            SftpProfile(
              id: id,
              name: name,
              host: '$id.example.com',
              username: 'u',
              favorite: fav,
              createdAt: at,
              updatedAt: at,
            ),
          );
        }
      },
    );
    expect(find.text('Media'), findsOneWidget);
    expect(find.text('Archive'), findsOneWidget);

    await tester.tap(find.widgetWithText(Toggle, 'Favorites'));
    await settle(tester);
    expect(find.text('Archive'), findsNothing);
    expect(find.text('Media'), findsOneWidget);

    await tester.tap(find.widgetWithText(Toggle, 'All'));
    await tester.enterText(find.byType(TextField).first, 'b.example');
    await settle(tester);
    expect(find.text('Media'), findsNothing);
    expect(find.text('Archive'), findsOneWidget);
    await finish(tester, env);
  });
}
