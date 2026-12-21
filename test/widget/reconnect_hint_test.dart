import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// "Reconnect to apply": a session opened from a saved connection says so
/// once that connection, or its group, is changed.
void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  final now = DateTime(2026);
  final profile = ConnectionProfile(
    id: 'web',
    name: 'web',
    host: 'web.example.com',
    username: 'own',
    groupId: 'g',
    inheritedFields: const {InheritableField.username},
    createdAt: now,
    updatedAt: now,
  );

  SshTarget opened(String username) => SshTarget(
    profileId: 'web',
    label: 'web',
    host: 'web.example.com',
    port: 22,
    username: username,
    authMethod: AuthMethod.publicKey,
    connectTimeout: const Duration(seconds: 15),
    keepAlive: const Duration(seconds: 30),
  );

  Future<void> showHint(WidgetTester tester, SshTarget target) async {
    unawaited(
      showAppDialog<void>(
        rootNavigatorKey.currentContext!,
        (_) => AppDialog(
          title: 'Session',
          child: SettingsChangedHint(target: target, onDismiss: () {}),
        ),
      ),
    );
    await settle(tester);
  }

  late SshTarget running;

  testApp('no hint while the saved settings match the session', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/connections',
      before: (env) async {
        await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'G'));
        await env.groupSettings.save(const GroupDefaults(groupId: 'g', username: 'deploy'));
        await env.connections.upsert(profile);
        running = await SshTargetResolver(
          env.connections,
          groups: env.groups,
          groupSettings: env.groupSettings,
          proxies: env.proxies,
        ).resolve(profile, const AppSettings());
      },
    );
    expect(running.username, 'deploy');
    await showHint(tester, running);
    expect(find.byKey(const ValueKey('settings-changed-hint')), findsNothing);
    await finish(tester, env);
  });

  testApp('a group change shows the hint', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/connections',
      before: (env) async {
        await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'G'));
        await env.groupSettings.save(const GroupDefaults(groupId: 'g', username: 'deploy'));
        await env.connections.upsert(profile);
        running = await SshTargetResolver(
          env.connections,
          groups: env.groups,
          groupSettings: env.groupSettings,
          proxies: env.proxies,
        ).resolve(profile, const AppSettings());
      },
    );
    expect(running.username, 'deploy');
    await showHint(tester, running);
    expect(find.byKey(const ValueKey('settings-changed-hint')), findsNothing);
    await tester.runAsync(() => env.groupSettings.save(const GroupDefaults(groupId: 'g', username: 'ops')));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('settings-changed-hint')), findsOneWidget);
    expect(find.textContaining('Reconnect to apply'), findsOneWidget);
    await finish(tester, env);
  });

  test('what counts as a change for a running session', () {
    final a = opened('deploy');
    expect(a.differsForSession(a.copyWith(label: 'renamed')), isFalse);
    expect(a.differsForSession(opened('ops')), isTrue);
    expect(a.differsForSession(a.copyWith(startupCommand: 'htop')), isTrue);
    expect(a.differsForSession(a.copyWith(agentForwarding: AgentForwarding.on)), isTrue);
    expect(a.differsForSession(a.copyWith(jumpChain: [opened('jump')])), isTrue);
    final viaJump = a.copyWith(jumpChain: [opened('jump')]);
    expect(viaJump.differsForSession(a.copyWith(jumpChain: [opened('jump')])), isFalse);
  });
}
