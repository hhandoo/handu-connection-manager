import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/data/repositories/drift_repositories.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:handu_link/shared/widgets/responsive.dart';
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
    expect(find.text('Transfer preferences'), findsOneWidget);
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

  testApp('editing an SFTP server keeps its proxy and agent key, and shows the proxy', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/sftp/servers',
      before: (env) async {
        await env.proxies.upsert(
          NetworkProxy(id: 'px', name: 'Tor', host: '127.0.0.1', port: 9050, createdAt: at, updatedAt: at),
        );
        await env.sftpProfiles.upsert(
          SftpProfile(
            id: 'a',
            name: 'Media',
            host: 'a.example.com',
            username: 'u',
            authMethod: AuthMethod.agent,
            proxyId: 'px',
            agentKeyFingerprint: 'SHA256:abc',
            createdAt: at,
            updatedAt: at,
          ),
        );
      },
    );
    await tester.tap(find.byType(MenuIconButton).last);
    await settle(tester);
    await tester.tap(find.text('Edit…'));
    await settle(tester);
    expect(inDialog(find.text('Proxy')), findsOneWidget);
    expect(inDialog(find.text('Tor (socks5://127.0.0.1:9050)')), findsOneWidget);
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);
    expect(find.byType(AppDialog), findsNothing);
    final saved = (await tester.runAsync(env.sftpProfiles.getAll))!.single;
    expect((saved.proxyId, saved.agentKeyFingerprint), ('px', 'SHA256:abc'));
    await finish(tester, env);
  });

  testApp('the empty page\'s two buttons are stacked, centred and the same width', (tester) async {
    final env = await pumpApp(tester, location: '/sftp/servers');
    Rect button<T extends Widget>(String label) => tester.getRect(
      find.ancestor(
        of: find.descendant(of: find.byType(EmptyState), matching: find.text(label)),
        matching: find.byType(T),
      ),
    );
    final add = button<PrimaryButton>('New SFTP connection');
    final copy = button<OutlineButton>('Copy from SSH connection…');
    final empty = tester.getRect(find.byType(EmptyState));
    expect(add.center.dx, closeTo(empty.center.dx, 1));
    expect(copy.center.dx, closeTo(add.center.dx, 1));
    expect(copy.width, closeTo(add.width, 1));
    expect(copy.top - add.bottom, greaterThanOrEqualTo(Space.sm - 1), reason: 'a gap between them');
    // Each label is centred in its button.
    expect(tester.getCenter(find.text('Copy from SSH connection…')).dx, closeTo(copy.center.dx, 1));
    expectNoOverflow(tester);
    await finish(tester, env);
  });

  testApp('a delete or favorite that fails says so', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/sftp/servers',
      overrides: [sftpProfileRepositoryProvider.overrideWith((ref) => _Failing(ref.watch(databaseProvider)))],
      before: (env) => env.sftpProfiles.upsert(
        SftpProfile(id: 'a', name: 'Media', host: 'a.example.com', username: 'u', createdAt: at, updatedAt: at),
      ),
    );
    await tester.tap(find.byType(MenuIconButton).last);
    await settle(tester);
    await tester.tap(find.text('Delete…'));
    await settle(tester);
    await tester.tap(inDialog(find.text('Delete')));
    await settle(tester);
    expect(find.text('The database is locked.'), findsOneWidget);
    expect(find.text('Media'), findsOneWidget);
    await tester.pump(ToastDurations.error + const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.widgetWithIcon(IconAction, LucideIcons.star));
    await settle(tester);
    expect(find.text('The database is locked.'), findsOneWidget);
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

/// Saved SFTP servers that cannot be deleted or starred.
class _Failing extends DriftSftpProfileRepository {
  _Failing(super.db);

  @override
  Future<void> delete(String id) => throw AppException(FailureKind.storage, 'The database is locked.');

  @override
  Future<void> setFavorite(String id, bool favorite) =>
      throw AppException(FailureKind.storage, 'The database is locked.');
}
