import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/app.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/launch/launch_links.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fake_terminal.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

const sshId = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
const sftpId = '9b2c1a7e-0d3f-4c55-8f0e-6a1b2c3d4e5f';
const endpointId = '7c9e6679-7425-40de-944b-e07fc1f90ae7';

void main() {
  setUpAll(loadAppFonts);
  final at = DateTime(2026);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Future<TestEnv> launch(WidgetTester tester, List<String> args, {AppSettings settings = const AppSettings()}) =>
      pumpApp(
        tester,
        settings: settings,
        overrides: [
          launchArgumentsProvider.overrideWithValue(args),
          // The tab opens against a fake: no test reaches a real address.
          sshConnectorProvider.overrideWithValue(FakeConnector()),
        ],
        before: (env) async {
          await env.connections.upsert(
            ConnectionProfile(
              id: sshId,
              name: 'web-1',
              // Nothing listens on port 1: the connection fails at once.
              host: '127.0.0.1',
              port: 1,
              username: 'deploy',
              createdAt: at,
              updatedAt: at,
            ),
          );
          await env.sftpProfiles.upsert(
            SftpProfile(
              id: sftpId,
              name: 'Files',
              host: 'files.example.com',
              username: 'u',
              createdAt: at,
              updatedAt: at,
            ),
          );
        },
      );

  String location() => GoRouter.of(rootNavigatorKey.currentContext!).state.uri.toString();
  int tabs(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp))).read(workspaceProvider).tabs.length;

  testApp('--open <name> asks first; Cancel opens nothing', (tester) async {
    final env = await launch(tester, ['--open', 'web-1']);
    expect(find.text('Open "web-1"?'), findsOneWidget);
    expect(find.textContaining('deploy@127.0.0.1:1'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(tabs(tester), 0);
    expect(location(), '/dashboard');
    await finish(tester, env);
  });

  testApp('--open <id>, confirmed, opens a terminal tab for the saved connection', (tester) async {
    final env = await launch(tester, ['--open', sshId]);
    expect(find.text('Open "web-1"?'), findsOneWidget);
    await tester.tap(find.text('Open'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await settle(tester);
    expect(location(), '/terminal');
    expect(tabs(tester), 1);
    final events = (await tester.runAsync(() => env.activity.query(const ActivityFilter())))!;
    expect(events.where((e) => e.action == 'launch_link'), hasLength(1));
    await finish(tester, env);
  });

  testApp('--open-sftp opens the SFTP browser on that server after confirming', (tester) async {
    final env = await launch(tester, ['--open-sftp', sftpId]);
    expect(find.text('Open "Files"?'), findsOneWidget);
    await tester.tap(find.text('Open'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await settle(tester);
    expect(location(), '/sftp?server=$sftpId');
    await finish(tester, env);
  });

  testApp('an unknown name is refused with a message and no dialog', (tester) async {
    final env = await launch(tester, ['--open', 'nope']);
    expect(find.textContaining('No saved SSH connection is named "nope"'), findsOneWidget);
    expect(find.text('Open'), findsNothing);
    await finish(tester, env);
  });

  testApp('the dialog shows the address as used, with the user its group gives', (tester) async {
    final env = await pumpApp(
      tester,
      overrides: [
        launchArgumentsProvider.overrideWithValue(['--open', sshId]),
      ],
      before: (env) async {
        await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Team'));
        await env.groupSettings.save(const GroupDefaults(groupId: 'g', username: 'team-user'));
        await env.connections.upsert(
          ConnectionProfile(
            id: sshId,
            name: 'web-1',
            host: '127.0.0.1',
            port: 1,
            username: 'stored-user',
            groupId: 'g',
            inheritedFields: const {InheritableField.username},
            createdAt: at,
            updatedAt: at,
          ),
        );
      },
    );
    expect(find.text('Open "web-1"?'), findsOneWidget);
    expect(find.textContaining('team-user@127.0.0.1:1'), findsOneWidget);
    expect(find.textContaining('stored-user'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(tabs(tester), 0);
    await finish(tester, env);
  });

  for (final args in [
    ['--open', endpointId],
    ['--open', 'Core switch'],
    ['--open', 'Console'],
    ['handulink://open/ssh/$endpointId'],
  ]) {
    testApp('a Telnet or serial endpoint cannot be opened by a launch request: ${args.join(' ')}', (tester) async {
      final env = await pumpApp(
        tester,
        settings: const AppSettings(launchLinksUrls: true),
        overrides: [launchArgumentsProvider.overrideWithValue(args)],
        before: (env) async {
          await env.endpoints.upsert(
            Endpoint(
              id: endpointId,
              name: 'Core switch',
              protocol: 'telnet',
              host: 'core.lan',
              createdAt: at,
              updatedAt: at,
            ),
          );
          await env.endpoints.upsert(
            Endpoint(
              id: 'ser',
              name: 'Console',
              protocol: 'serial',
              host: '/dev/ttyUSB0',
              createdAt: at,
              updatedAt: at,
            ),
          );
        },
      );
      expect(find.textContaining('No saved SSH connection'), findsOneWidget);
      expect(find.text('Open'), findsNothing);
      expect(tabs(tester), 0);
      await finish(tester, env);
    });
  }

  testApp('the command line is ignored when turned off', (tester) async {
    final env = await launch(tester, ['--open', 'web-1'], settings: const AppSettings(launchLinksCommandLine: false));
    expect(find.text('Open "web-1"?'), findsNothing);
    expect(find.textContaining('turned off in Settings'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('links are off by default, and ask when turned on', (tester) async {
    var env = await launch(tester, ['handulink://open/ssh/$sshId']);
    expect(find.text('Open "web-1"?'), findsNothing);
    expect(find.textContaining('links are turned off'), findsOneWidget);
    await finish(tester, env);
    env = await launch(tester, ['handulink://open/ssh/$sshId'], settings: const AppSettings(launchLinksUrls: true));
    expect(find.text('Open "web-1"?'), findsOneWidget);
    expect(find.textContaining('A handulink:// link asks'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    await finish(tester, env);
  });

  testApp('a link with a host or command is refused', (tester) async {
    final env = await launch(tester, [
      'handulink://open/ssh/$sshId?cmd=reboot',
    ], settings: const AppSettings(launchLinksUrls: true));
    expect(find.text('Open "web-1"?'), findsNothing);
    expect(find.textContaining('not a handuLINK launch link'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('Settings → Integrations has the launch link switches', (tester) async {
    // handulink:// links work on Linux and Windows only; ask as Linux on any host.
    final env = await pumpApp(
      tester,
      location: '/settings?section=integrations',
      overrides: [capabilityRegistryProvider.overrideWithValue(CapabilityRegistry(os: HostOs.linux))],
    );
    expect(find.text('Launch links'), findsOneWidget);
    expect(find.text('Command line'), findsOneWidget);
    expect(find.text('handulink:// links'), findsOneWidget);
    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches.where((s) => s.value), isNotEmpty);
    await tester.ensureVisible(find.byType(Switch).last);
    await settle(tester);
    await tester.tap(find.byType(Switch).last);
    await settle(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(HanduLinkApp)));
    expect(container.read(settingsProvider).launchLinksUrls, isTrue);
    await finish(tester, env);
  });
}
