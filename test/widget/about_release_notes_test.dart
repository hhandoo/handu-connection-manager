import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/updates/update_model.dart';
import 'package:handu_link/features/updates/update_service.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

class _Releases implements ReleaseSource {
  int asked = 0;

  @override
  Future<List<ReleaseInfo>> recent({int count = 10}) async {
    asked++;
    return ReleaseInfo.listFromJson([
      {
        'tag_name': 'v0.3.4',
        'html_url': 'https://github.com/hhandoo/handu-link/releases/tag/v0.3.4',
        'published_at': '2026-12-20T21:09:34Z',
        'body': File('test/fixtures/release_v0.3.4.md').readAsStringSync(),
      },
    ]);
  }

  @override
  Future<ReleaseInfo?> latest() async => null;
  @override
  Future<void> download(Uri url, File file, {required int limit, void Function(int received)? onProgress}) =>
      throw UnsupportedError('no downloads');
  @override
  Future<String> text(Uri url) => throw UnsupportedError('no downloads');
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('About shows the logo and each release\'s notes, without the screenshots', (tester) async {
    final source = _Releases();
    final env = await pumpApp(tester, location: '/settings?section=about', releases: source);
    await settle(tester);
    expect(find.bySemanticsLabel('handuLINK logo'), findsOneWidget);
    expect(find.text("What's new"), findsOneWidget);
    expect(find.text('v0.3.4'), findsOneWidget);
    expect(find.text('Release 0.3.4: security, transfers, licensing and packaging'), findsOneWidget);
    expect(find.textContaining('Run anyway'), findsNothing);
    expect(source.asked, 1);
    expectNoOverflow(tester);
    await finish(tester, env);
  });

  testWidgets('with update checks off, GitHub is asked only on request', (tester) async {
    final source = _Releases();
    final env = await pumpApp(
      tester,
      location: '/settings?section=about',
      releases: source,
      settings: const AppSettings(checkForUpdates: false),
    );
    await settle(tester);
    expect(source.asked, 0);
    await tester.ensureVisible(find.text('Show release notes'));
    await tester.tap(find.text('Show release notes'));
    await settle(tester);
    expect(source.asked, 1);
    expect(find.text('v0.3.4'), findsOneWidget);
    await finish(tester, env);
  });
}
