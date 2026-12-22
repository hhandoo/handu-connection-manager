@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/core/platform/external_tool.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ansible/ui/ansible_page.dart';
import 'package:handu_link/shared/shell/app_shell.dart';
import 'package:handu_link/shared/widgets/common.dart' show SettingRow;
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fake_cli.dart';
import '../support/fonts.dart';
import '../support/saving_file_picker.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(loadAppFonts);
  final at = DateTime(2026);

  late FakeCli cli;
  late Directory work;
  late String playbook;
  setUp(() async {
    cli = await FakeCli.create();
    work = await Directory.systemTemp.createTemp('ansible-page-');
    playbook = p.join(work.path, 'site.yml');
    File(playbook).writeAsStringSync('- hosts: all\n  tasks: []\n');
  });
  tearDown(() async {
    await cli.dispose();
    await work.delete(recursive: true);
  });

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  List<Override> tools() {
    final env = {'PATH': '${cli.dir.path}:/usr/bin:/bin', 'HOME': work.path};
    return [
      externalToolLocatorProvider.overrideWithValue(
        ExternalToolLocator(
          os: HostOs.linux,
          environment: env,
          // Only the fake tools: a CI runner may have the real ones installed.
          fileExists: (path) => fakeOnly(cli.dir.path, path),
        ),
      ),
      capabilityRegistryProvider.overrideWithValue(
        CapabilityRegistry(os: HostOs.linux, environment: env, fileExists: (path) => fakeOnly(cli.dir.path, path)),
      ),
    ];
  }

  Future<void> seed(TestEnv env) async {
    final keyFile = p.join(work.path, 'id');
    await Process.run('ssh-keygen', ['-q', '-t', 'ed25519', '-N', '', '-f', keyFile]);
    final key = await env.vault.importKey(label: 'deploy key', privatePem: File(keyFile).readAsStringSync());
    File(keyFile).deleteSync();
    await env.connections.upsert(
      ConnectionProfile(
        id: 'a',
        name: 'web-1',
        host: '10.0.0.1',
        username: 'deploy',
        authMethod: AuthMethod.publicKey,
        keyId: key.id,
        environment: EnvironmentTag.production,
        createdAt: at,
        updatedAt: at,
      ),
    );
    await env.connections.upsert(
      ConnectionProfile(id: 'b', name: 'legacy', host: '10.0.0.2', username: 'root', createdAt: at, updatedAt: at),
    );
  }

  Future<void> wait(WidgetTester tester, [int rounds = 15]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await settle(tester);
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 200 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await settle(tester);
  }

  Finder sidebarAnsible() => find.descendant(of: find.byType(Sidebar), matching: find.text('Ansible'));

  testApp('hidden from the sidebar when ansible-playbook is not found; the page says why', (tester) async {
    final env = await pumpApp(tester, overrides: tools());
    expect(sidebarAnsible(), findsNothing);
    expect(find.text('Snippets'), findsWidgets);
    rootNavigatorKey.currentContext!.go('/ansible');
    await settle(tester);
    expect(find.text('Ansible is not installed'), findsOneWidget);
    expect(find.text('Open Integrations settings'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('a check run: playbook, servers, reasons, confirmation, output and activity', (tester) async {
    await tester.runAsync(
      () => cli.install(
        'ansible-playbook',
        fallback: FakeCliResponse(
          fixture: FakeCli.fixture('ansible_playbook_recap.txt'),
          stderr: '[WARNING]: a warning\n',
        ),
        captureFileAfter: '-i',
      ),
    );
    final picker = SavingFilePicker.install(tester)..picks = [playbook];
    final env = await pumpApp(
      tester,
      overrides: tools(),
      before: seed,
      location: '/ansible',
      size: const Size(1400, 2400),
    );
    expect(sidebarAnsible(), findsOneWidget);
    expect(find.text('Run check'), findsOneWidget);
    await tester.tap(find.text('Choose…'));
    await wait(tester, 3);
    expect(find.text(playbook), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Select web-1'));
    await tester.tap(find.bySemanticsLabel('Select legacy'));
    await wait(tester, 4);
    expect(find.textContaining('signs in with a password'), findsOneWidget);
    expect(find.text('1 will run, 1 left out.'), findsOneWidget);
    await tester.tap(find.text('Run check'));
    await wait(tester, 4);
    expect(find.text('Run site.yml in check mode?'), findsOneWidget);
    expect(find.textContaining('"deploy key"'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AnsibleRunConfirmation), matching: find.text('Run check')));
    await waitFor(tester, find.textContaining('Finished:'));
    expect(find.textContaining('Finished: 1 host, none failed'), findsOneWidget);
    expect(find.text('ok: [web-1]'), findsOneWidget);
    expectNoOverflow(tester);
    final call = cli.calls('ansible-playbook').single;
    expect(call, containsAll(['--check', '--', playbook]));
    expect(call[0], '-i');
    // The inventory it was given names the alias and no secret.
    final inventory = File(cli.capturedFile('ansible-playbook')).readAsStringSync();
    expect(inventory, contains('"web-1"'));
    expect(inventory, isNot(contains('legacy')));
    expect(inventory, isNot(contains('PRIVATE')));
    final runEnv = cli.lastEnvironment('ansible-playbook');
    expect(runEnv['ANSIBLE_HOST_KEY_CHECKING'], 'True');
    expect(runEnv['ANSIBLE_SSH_ARGS'], contains('StrictHostKeyChecking=yes'));
    expect(runEnv['SSH_AUTH_SOCK'], isNot(Platform.environment['SSH_AUTH_SOCK'] ?? '-'));
    // The run folder and its agent socket are gone.
    expect(Directory(p.dirname(runEnv['SSH_AUTH_SOCK']!)).existsSync(), isFalse);
    final events = (await tester.runAsync(() => env.activity.query(const ActivityFilter())))!;
    expect(events.where((e) => e.action == 'ansible_run').single.summary, contains('site.yml (check mode)'));
    // Save log writes the output.
    await tester.tap(find.text('Save log'));
    await wait(tester, 3);
    expect(File(picker.saved.single).readAsStringSync(), contains('PLAY RECAP'));
    await finish(tester, env);
  });

  testApp('a real run with a Production server needs its count typed', (tester) async {
    await tester.runAsync(
      () => cli.install(
        'ansible-playbook',
        fallback: FakeCliResponse(fixture: FakeCli.fixture('ansible_playbook_recap.txt')),
      ),
    );
    SavingFilePicker.install(tester).picks = [playbook];
    final env = await pumpApp(
      tester,
      overrides: tools(),
      before: seed,
      location: '/ansible',
      size: const Size(1400, 2400),
    );
    await tester.tap(find.text('Choose…'));
    await wait(tester, 3);
    await tester.tap(find.bySemanticsLabel('Select web-1'));
    await wait(tester, 3);
    await tester.tap(find.descendant(of: find.widgetWithText(SettingRow, 'Check mode'), matching: find.byType(Switch)));
    await wait(tester, 3);
    await tester.tap(find.text('Run for real…'));
    await wait(tester, 4);
    expect(find.text('Run site.yml for real?'), findsOneWidget);
    expect(find.textContaining('Type 1 to confirm'), findsOneWidget);
    Finder runButton() => find.ancestor(of: find.text('Run for real'), matching: find.byType(DestructiveButton));
    expect(tester.widget<DestructiveButton>(runButton()).onPressed, isNull);
    await tester.enterText(find.bySemanticsLabel('Number of Production servers'), '1');
    await settle(tester);
    expect(tester.widget<DestructiveButton>(runButton()).onPressed, isNotNull);
    await tester.tap(find.text('Cancel'));
    await wait(tester, 2);
    expect(cli.calls('ansible-playbook'), isEmpty);
    await finish(tester, env);
  });
}
