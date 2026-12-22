import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/app.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/features/port_forwarding/forwarding_service.dart';
import 'package:handu_link/features/updates/update_model.dart';
import 'package:handu_link/features/updates/update_providers.dart';
import 'package:handu_link/features/updates/update_service.dart';

import '../support/app_harness.dart';
import '../support/test_env.dart';

class _Newer implements ReleaseSource {
  _Newer({this.files = const []});

  /// The release's files, offered with a download address each.
  final List<String> files;
  int checks = 0;

  /// The release files asked for; the first is always `SHA256SUMS`.
  int fetched = 0;

  @override
  Future<List<ReleaseInfo>> recent({int count = 10}) async => const [];

  @override
  Future<ReleaseInfo?> latest() async {
    checks++;
    return ReleaseInfo.fromJson({
      'tag_name': 'v9.0.0',
      'html_url': 'https://github.com/hhandoo/handu-link/releases/tag/v9.0.0',
      'assets': [
        for (final f in files)
          {
            'name': f,
            'browser_download_url': 'https://github.com/hhandoo/handu-link/releases/download/v9.0.0/$f',
            'size': 4,
          },
      ],
    });
  }

  @override
  Future<void> download(Uri url, File file, {required int limit, void Function(int received)? onProgress}) =>
      throw UnimplementedError();
  @override
  Future<String> text(Uri url) async {
    fetched++;
    throw AppException(FailureKind.network, 'offline');
  }
}

/// A tunnel is open.
class _OneTunnel extends ForwardingService {
  @override
  int get activeCount => 1;
}

/// A copy of the app that can update itself from a release with its file.
Future<(TestEnv, _Newer)> _installable(WidgetTester tester, {bool tunnel = false}) async {
  final source = _Newer(files: ['handu-link-9.0.0-linux-x64.tar.gz', 'SHA256SUMS']);
  final env = await pumpApp(
    tester,
    releases: source,
    overrides: [
      installKindProvider.overrideWithValue(InstallKind.tarball),
      linuxArchProvider.overrideWithValue('x64'),
      updateInstallerProvider.overrideWithValue(const _NoInstaller()),
      if (tunnel) forwardingServiceProvider.overrideWith((ref) => _OneTunnel()),
    ],
  );
  await tester.runAsync(() async {
    final c = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    await c.read(updateProvider.notifier).check(manual: false);
  });
  await settle(tester);
  expect(find.text('Install update'), findsOneWidget);
  return (env, source);
}

class _NoInstaller implements UpdateInstaller {
  const _NoInstaller();
  @override
  Future<InstallOutcome> install(InstallKind kind, StagedUpdate update) => throw StateError('not in tests');
}

void main() {
  testWidgets('a newer release is announced a minute after start, and can be put off or skipped', (tester) async {
    final source = _Newer();
    final env = await pumpApp(tester, releases: source);
    expect(source.checks, 0, reason: 'starting the app asks nothing of GitHub');
    expect(find.textContaining('is available'), findsNothing);

    await tester.runAsync(() async {
      final c = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
      await c.read(updateProvider.notifier).check(manual: false);
    });
    await settle(tester);
    expect(source.checks, 1);
    expect(find.text('Version 9.0.0 is available.'), findsOneWidget);
    expect(find.text('Download update'), findsOneWidget, reason: 'a copy run from source cannot replace itself');

    await tester.tap(find.text('Later'));
    await settle(tester);
    expect(find.textContaining('is available'), findsNothing);
    await finish(tester, env);
  });

  testWidgets('Install update asks first while connections, transfers or tunnels are open', (tester) async {
    final (env, source) = await _installable(tester, tunnel: true);
    await tester.tap(find.text('Install update'));
    await settle(tester);
    expect(find.text('Close handuLINK to update?'), findsOneWidget);
    expect(find.textContaining('1 tunnel will end'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('Close handuLINK to update?'), findsNothing);
    expect(source.fetched, 0, reason: 'nothing is downloaded');
    expect(find.text('Version 9.0.0 is available.'), findsOneWidget);
    await finish(tester, env);
  });

  testWidgets('with nothing open, Install update starts at once', (tester) async {
    final (env, source) = await _installable(tester);
    await tester.tap(find.text('Install update'));
    await settle(tester);
    expect(find.text('Close handuLINK to update?'), findsNothing);
    expect(source.fetched, 1);
    expect(find.textContaining('Update failed'), findsOneWidget);
    await finish(tester, env);
  });

  testWidgets('an update that failed after the app closed is reported when it starts again', (tester) async {
    final dir = Directory.systemTemp.createTempSync('hcm-update-failed');
    addTearDown(() => dir.deleteSync(recursive: true));
    final marker = File('${dir.path}/update-failed')..writeAsStringSync('');
    final env = await pumpApp(tester, overrides: [updateFailureMarkerProvider.overrideWithValue(marker.path)]);
    expect(find.text('The last update could not be installed, so this version started again.'), findsOneWidget);
    expect(marker.existsSync(), isFalse);
    // Still there after the automatic check, until dismissed.
    await tester.pump(UpdateController.firstDelay + const Duration(seconds: 1));
    await settle(tester);
    expect(find.text('The last update could not be installed, so this version started again.'), findsOneWidget);

    await tester.tap(find.text('Dismiss'));
    await settle(tester);
    expect(find.textContaining('could not be installed'), findsNothing);
    await finish(tester, env);
  });

  testWidgets('with the setting off, nothing is asked', (tester) async {
    final source = _Newer();
    final env = await pumpApp(tester, settings: const AppSettings(checkForUpdates: false), releases: source);
    await tester.pump(UpdateController.firstDelay + const Duration(seconds: 1));
    await settle(tester);
    expect(source.checks, 0);
    await finish(tester, env);
  });

  testWidgets('Settings → About can check now', (tester) async {
    final source = _Newer();
    final env = await pumpApp(tester, location: '/settings?section=about', releases: source);
    expect(find.text('Check for new versions'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Check now'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await settle(tester);
    expect(source.checks, 1);
    expect(find.text('Version 9.0.0 is available.'), findsWidgets);
    expect(find.byType(HanduLinkApp), findsOneWidget);
    expect(
      ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp))).read(settingsProvider).lastUpdateCheckMs,
      greaterThan(0),
    );
    await finish(tester, env);
  });
}
