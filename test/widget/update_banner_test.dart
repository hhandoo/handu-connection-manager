import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/app/app.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/domain/entities/app_settings.dart';
import 'package:handu_connection_manager/features/updates/update_model.dart';
import 'package:handu_connection_manager/features/updates/update_providers.dart';
import 'package:handu_connection_manager/features/updates/update_service.dart';

import '../support/app_harness.dart';

class _Newer implements ReleaseSource {
  int checks = 0;
  @override
  Future<ReleaseInfo?> latest() async {
    checks++;
    return ReleaseInfo.fromJson({
      'tag_name': 'v9.0.0',
      'html_url': 'https://github.com/hhandoo/handu-connection-manager/releases/tag/v9.0.0',
      'assets': <Object?>[],
    });
  }

  @override
  Future<void> download(Uri url, File file, {void Function(int received)? onProgress}) => throw UnimplementedError();
  @override
  Future<String> text(Uri url) => throw UnimplementedError();
}

void main() {
  testWidgets('a newer release is announced a minute after start, and can be put off or skipped', (tester) async {
    final source = _Newer();
    final env = await pumpApp(tester, releases: source);
    expect(source.checks, 0, reason: 'starting the app asks nothing of GitHub');
    expect(find.textContaining('is available'), findsNothing);

    await tester.runAsync(() async {
      final c = ProviderScope.containerOf(tester.element(find.byType(HanduConnectionManagerApp)));
      await c.read(updateProvider.notifier).check(manual: false);
    });
    await settle(tester);
    expect(source.checks, 1);
    expect(find.text('Version 9.0.0 is available.'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget, reason: 'a copy run from source cannot replace itself');

    await tester.tap(find.text('Later'));
    await settle(tester);
    expect(find.textContaining('is available'), findsNothing);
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
    expect(find.byType(HanduConnectionManagerApp), findsOneWidget);
    expect(
      ProviderScope.containerOf(tester.element(find.byType(HanduConnectionManagerApp)))
          .read(settingsProvider)
          .lastUpdateCheckMs,
      greaterThan(0),
    );
    await finish(tester, env);
  });
}
