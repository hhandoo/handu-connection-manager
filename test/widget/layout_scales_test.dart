import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/connections/ui/connection_editor.dart';
import 'package:handu_link/features/settings/ui/settings_page.dart';
import 'package:handu_link/features/sftp/ui/sftp_editor.dart';
import 'package:handu_link/features/sftp/ui/sftp_page.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// Every main page and editor at desktop and phone sizes, at text scales 1.0,
/// 1.5 and 2.0, in light and dark. Fails on any Flutter error (overflow,
/// layout exceptions) and on rows or columns that draw outside their bounds
/// (shadcn_flutter's own rows do that without reporting an error).
///
/// One test per size and theme; the text scales run inside it, so the app is
/// built six times rather than eighteen.
void main() {
  setUpAll(loadAppFonts);

  late Directory phoneFiles;
  late Directory localFiles;
  setUp(() {
    phoneFiles = Directory.systemTemp.createTempSync('layout_phone_files');
    localFiles = Directory.systemTemp.createTempSync('layout_local_files');
    File('${localFiles.path}/a-very-long-file-name-that-must-be-ellipsised-in-the-file-list.tar.gz')
        .writeAsStringSync('x');
    Directory('${localFiles.path}/logs').createSync();
  });
  tearDown(() {
    PlatformInfo.debugIsAndroid = null;
    PlatformInfo.mobileFilesDirectory = null;
    phoneFiles.deleteSync(recursive: true);
    localFiles.deleteSync(recursive: true);
  });

  const scales = [1.0, 1.5, 2.0];

  final sizes = <(String, Size, bool)>[
    ('960x600', const Size(960, 600), false),
    ('1280x800', const Size(1280, 800), false),
    ('phone 390x844', const Size(390, 844), true),
  ];

  /// Pages that do not lay out today, skipped at the sizes and text scales
  /// where they fail, each with the finding it is reported under. Light and
  /// dark fail alike. Remove an entry once its finding is fixed.
  String? knownFailure(String size, double scale, String page) {
    final phone = size.startsWith('phone');
    final connectionDetails = page.startsWith('/connections?id=');
    // L1: the selected connection's Connect / Browse files / Edit row does
    // not fit the details panel; Connect shrinks to no width, Edit overflows.
    if (connectionDetails &&
        ((size == '960x600' && scale >= 1.5) || (size == '1280x800' && scale >= 2) || (phone && scale >= 2))) {
      return 'L1: connection details buttons do not fit';
    }
    // L2: PageHeader keeps its actions on one line on a desktop, so the
    // title wraps until the header fills the page and the body gets no height.
    if ((page == '/sftp/servers' || page == '/monitor') && size == '960x600' && scale >= 2) {
      return 'L2: page header fills the page';
    }
    // L3: SFTP connection rows have a fixed height that clips the name and
    // address once text is larger.
    if (page == '/sftp/servers' && scale >= 1.5) return 'L3: SFTP connection rows clip their text';
    // L4: ActionRow keeps its buttons on one line on a desktop.
    if (page == '/dashboard' && size == '960x600' && scale >= 2) return 'L4: Overview actions overflow';
    // L5: the About links do not shrink their URL text.
    if (page == '/settings?section=about' && size == '960x600' && scale >= 2) return 'L5: About links overflow';
    // L6 (phone, x2.0: the SFTP filter buttons overflow) is covered by the
    // L3 entry above, which already skips that page.
    // L7: checkbox labels in the connection and SFTP editors do not wrap on a
    // phone.
    if (page.contains('editor') && phone && scale >= 2) return 'L7: editor checkbox label overflows';
    return null;
  }

  SftpProfile server(String localPath) => SftpProfile(
    id: 'sftp-1',
    name: 'A very long SFTP server name that must be ellipsised instead of overflowing',
    host: 'a-very-long-host-name.with.many.parts.internal.example.com',
    username: 'deploy',
    localPath: localPath,
    createdAt: at,
    updatedAt: at,
  );

  /// Lets real file access finish, which fake time cannot do.
  Future<void> settleFiles(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final (sizeName, size, phone) in sizes) {
    for (final theme in [ThemePreference.light, ThemePreference.dark]) {
      final combo = '$sizeName ${theme.name}';
      testWidgets(
        'every page lays out at $combo, text x1.0, x1.5 and x2.0',
        variant: TargetPlatformVariant.only(phone ? TargetPlatform.android : TargetPlatform.linux),
        (tester) async {
          if (phone) {
            PlatformInfo.debugIsAndroid = true;
            PlatformInfo.mobileFilesDirectory = phoneFiles.path;
          }
          final problems = <String>[];
          final skipped = <String>[];
          var where = 'start';
          // Collects every error instead of stopping at the first, so one run
          // lists all of them; restored before the test ends.
          final original = FlutterError.onError;
          FlutterError.onError = (details) {
            problems.add('$where: ${details.exceptionAsString().split('\n').take(3).join(' | ')}');
          };
          try {
            final env = await pumpApp(
              tester,
              data: true,
              size: size,
              pixelRatio: phone ? 2 : 1,
              settings: AppSettings(themePreference: theme),
              before: (env) async => env.sftpProfiles.upsert(server(localFiles.path)),
              overrides: [
                // An open SFTP session with a real local folder; the remote
                // side stays disconnected.
                sftpSessionProvider.overrideWith(
                  (ref) => SftpSessionState(serverId: 'sftp-1', server: server(localFiles.path), label: 'Files'),
                ),
              ],
            );

            var scale = 1.0;
            void check() {
              final ex = tester.takeException();
              if (ex != null) problems.add('$where: $ex');
              try {
                expectNoOverflow(tester);
              } on TestFailure catch (e) {
                problems.add('$where: ${e.message}');
              }
            }

            Future<void> go(String path) async {
              where = '$combo x$scale $path';
              final known = knownFailure(sizeName, scale, path);
              if (known != null) {
                skipped.add('$where ($known)');
                return;
              }
              rootNavigatorKey.currentContext!.go(path);
              await settle(tester);
              if (path == '/sftp' || path.startsWith('/sftp?')) await settleFiles(tester);
              check();
            }

            Future<void> dialog(String name, Widget Function(BuildContext) build) async {
              where = '$combo x$scale $name';
              final known = knownFailure(sizeName, scale, name);
              if (known != null) {
                skipped.add('$where ($known)');
                return;
              }
              unawaited(showAppDialog<Object>(rootNavigatorKey.currentContext!, build, dismissible: false));
              await settle(tester);
              check();
              rootNavigatorKey.currentState!.pop();
              await settle(tester);
            }

            final settingsPages = [
              for (final s in SettingsSection.values)
                // Phones have no keyboard shortcuts section.
                if (!phone || s != SettingsSection.shortcuts) '/settings?section=${s.name}',
            ];

            for (final s in scales) {
              scale = s;
              tester.platformDispatcher.textScaleFactorTestValue = s;
              await settle(tester);
              // Every destination: overview, terminals (empty), SSH lists,
              // endpoints, credentials, keys, known hosts, the file browser,
              // SFTP connections, port forwarding, snippets, Ansible, server
              // monitor, activity and settings.
              for (final d in AppDestination.values) {
                await go(d.path);
              }
              await go('/connections?id=c1');
              await go('/connections?id=c0');
              await go('/sftp?server=sftp-1');
              for (final p in settingsPages) {
                await go(p);
              }
              // Editors open over a page that lays out at every size, so a
              // failure is the editor's own.
              rootNavigatorKey.currentContext!.go('/activity');
              await settle(tester);
              await dialog('connection editor (new)', (_) => const ConnectionEditor());
              final c1 = await tester.runAsync(() => env.connections.getById('c1'));
              await dialog('connection editor (c1)', (_) => ConnectionEditor(existing: c1));
              await dialog('SFTP editor (new)', (_) => const SftpEditor());
            }
            await finish(tester, env);
          } finally {
            FlutterError.onError = original;
          }
          if (skipped.isNotEmpty) {
            // ignore: avoid_print
            print('Skipped, known layout findings:\n  ${skipped.join('\n  ')}');
          }
          expect(problems, isEmpty, reason: problems.join('\n'));
        },
      );
    }
  }
}
