@TestOn('!windows')
library;

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/core/platform/external_tool.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fake_cli.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  late FakeCli cli;
  setUp(() async => cli = await FakeCli.create());
  tearDown(() => cli.dispose());

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);

  // The tool runs as a real process; give it real time.
  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await settle(tester);
  }

  Override locator() => externalToolLocatorProvider.overrideWithValue(
    ExternalToolLocator(
      os: HostOs.linux,
      environment: {'PATH': '${cli.dir.path}:/usr/bin:/bin'},
      // Only the fake tools: a CI runner may have the real ones installed.
      fileExists: (path) => fakeOnly(cli.dir.path, path),
    ),
  );

  testApp('Settings → Integrations: sign-in shown, servers previewed and imported', (tester) async {
    await tester.runAsync(
      () => cli.install(
        'aws',
        responses: {
          'sts get-caller-identity': FakeCliResponse(fixture: FakeCli.fixture('aws_sts_get_caller_identity.json')),
          'ec2 describe-instances': FakeCliResponse(fixture: FakeCli.fixture('aws_ec2_describe_instances.json')),
        },
      ),
    );
    final env = await pumpApp(tester, location: '/settings?section=integrations', overrides: [locator()]);
    expect(find.text('Cloud import'), findsOneWidget);
    final awsRow = find.ancestor(of: find.text('AWS'), matching: find.byType(SettingRow));
    await tester.tap(find.descendant(of: awsRow, matching: find.text('Import servers…')));
    await settle(tester);
    expect(find.text('Import from a cloud'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byWidgetPredicate((w) => w is LabeledField && w.label == 'Profile'),
        matching: find.byType(TextField),
      ),
      'dev',
    );
    await tester.tap(inDialog(find.text('Check sign-in')));
    await wait(tester);
    expect(find.text('arn:aws:iam::123456789012:user/example'), findsOneWidget);
    await tester.tap(inDialog(find.text('List ec2 instances')));
    await wait(tester);
    expect(find.text('web-1'), findsOneWidget);
    expect(find.text('worker-1'), findsOneWidget);
    expect(find.text('New'), findsNWidgets(2));
    // Untick the worker.
    await tester.tap(find.bySemanticsLabel('Select worker-1'));
    await settle(tester);
    await tester.tap(inDialog(find.text('Import 1')));
    await wait(tester);
    expect(find.text('Import complete'), findsOneWidget);
    expect(find.textContaining('1 connection created in "AWS dev"'), findsOneWidget);
    final saved = (await tester.runAsync(env.connections.getAll))!;
    expect(saved.single.name, 'web-1');
    expect(saved.single.authMethod, AuthMethod.password);
    expect(cli.calls('aws').map((c) => c.take(2).join(' ')), ['sts get-caller-identity', 'ec2 describe-instances']);
    await tester.tap(find.text('Done'));
    await settle(tester);
    await finish(tester, env);
  });

  testApp('a sign-in failure shows the command to run yourself', (tester) async {
    await tester.runAsync(
      () => cli.install(
        'doctl',
        fallback: const FakeCliResponse(stderr: 'Error: unable to initialize DigitalOcean API client\n', exitCode: 1),
      ),
    );
    final env = await pumpApp(tester, location: '/settings?section=integrations', overrides: [locator()]);
    final row = find.ancestor(of: find.text('DigitalOcean'), matching: find.byType(SettingRow));
    await tester.tap(find.descendant(of: row, matching: find.text('Import servers…')));
    await settle(tester);
    await tester.tap(inDialog(find.text('Check sign-in')));
    await wait(tester);
    expect(find.textContaining('unable to initialize'), findsOneWidget);
    expect(find.text('doctl auth init'), findsOneWidget);
    expect(cli.calls('doctl'), hasLength(1));
    await finish(tester, env);
  });

  testApp('tools that are not installed cannot be used', (tester) async {
    final env = await pumpApp(tester, location: '/settings?section=integrations', overrides: [locator()]);
    expect(find.text('aws was not found.'), findsOneWidget);
    final awsRow = find.ancestor(of: find.text('AWS'), matching: find.byType(SettingRow));
    final button = tester.widget<OutlineButton>(
      find.ancestor(
        of: find.descendant(of: awsRow, matching: find.text('Import servers…')),
        matching: find.byType(OutlineButton),
      ),
    );
    expect(button.onPressed, isNull);
    await finish(tester, env);
  });

  testApp('the Connections import menu offers the cloud import', (tester) async {
    final env = await pumpApp(tester, location: '/connections', overrides: [locator()]);
    await tester.tap(find.text('Import').first);
    await settle(tester);
    await tester.tap(find.text('From a cloud CLI'));
    await settle(tester);
    expect(find.text('Import from a cloud'), findsOneWidget);
    await finish(tester, env);
  });
}
