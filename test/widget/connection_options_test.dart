import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/connections/ui/connection_editor.dart';
import 'package:handu_link/features/connections/ui/profile_fields.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/app_select.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

/// The connection editor's agent forwarding, environment variables, agent
/// key and group inheritance.
void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is LabeledField && w.label == label),
    matching: find.byType(TextField),
  );
  Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);
  AppSelect<T> select<T>(WidgetTester tester, String label) => tester.widget<AppSelect<T>>(
    find
        .descendant(
          of: find.byWidgetPredicate((w) => w is LabeledField && w.label == label),
          matching: find.byWidgetPredicate((w) => w is AppSelect<T>),
        )
        .first,
  );

  Future<TestEnv> open(
    WidgetTester tester, {
    ConnectionProfile? existing,
    Future<void> Function(TestEnv)? before,
  }) async {
    final env = await pumpApp(tester, location: '/connections', before: before);
    unawaited(
      showAppDialog<ConnectionProfile>(
        rootNavigatorKey.currentContext!,
        (_) => ConnectionEditor(existing: existing),
        dismissible: false,
      ),
    );
    await settle(tester);
    return env;
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(inDialog(find.text('Save')));
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);
  }

  testApp('variables: plain ones in the database, secret ones in the credential store only', (tester) async {
    final env = await open(tester);
    await tester.enterText(field('Host'), 'web.example');
    await tester.enterText(field('Username'), 'deploy');
    await tester.ensureVisible(find.text('Add variable'));
    await tester.tap(find.text('Add variable'));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('env-name-0')), 'HANDU_REGION');
    await tester.enterText(find.byKey(const ValueKey('env-value-0')), 'eu-west');
    await tester.ensureVisible(find.text('Add variable'));
    await tester.tap(find.text('Add variable'));
    await settle(tester);
    // A name that looks secret is marked secret, and its value is masked.
    await tester.enterText(find.byKey(const ValueKey('env-name-1')), 'API_TOKEN');
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('env-value-1')), 's3cret-value');
    await settle(tester);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('env-value-1'))).obscureText, isTrue);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('env-value-0'))).obscureText, isFalse);
    await save(tester);

    final saved = (await tester.runAsync(env.connections.getAll))!.single;
    expect(saved.envVars.map((v) => (v.name, v.value, v.secret)), [
      ('HANDU_REGION', 'eu-west', false),
      ('API_TOKEN', '', true),
    ]);
    final stored = env.secrets.debugValues;
    expect(stored.values, contains('s3cret-value'));
    expect(stored.keys.single, startsWith('connection.${saved.id}.env.'));
    // Activity names the variables, never a value.
    final events = (await tester.runAsync(() => env.activity.query(const ActivityFilter())))!;
    expect(events.map((e) => '${e.summary}${e.details}').join(), isNot(contains('s3cret-value')));
    await finish(tester, env);
  });

  testApp('a bad variable name is refused, and a saved secret is kept when its field stays empty', (tester) async {
    final profile = ConnectionProfile(
      id: 'c1',
      name: 'web',
      host: 'web.example',
      username: 'deploy',
      envVars: const [ConnectionEnvVar(id: 'v1', name: 'API_TOKEN', secret: true)],
      createdAt: at,
      updatedAt: at,
    );
    final env = await open(
      tester,
      existing: profile,
      before: (env) async {
        await env.connections.upsert(profile);
        await env.secrets.write('connection.c1.env.v1', 'kept-secret');
      },
    );
    expect(find.text('Saved (unchanged)'), findsOneWidget);
    await tester.ensureVisible(find.text('Add variable'));
    await tester.tap(find.text('Add variable'));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('env-name-1')), '1BAD NAME');
    await save(tester);
    expect(find.textContaining('is not a valid variable name'), findsWidgets);
    expect(find.byType(ConnectionEditor), findsOneWidget, reason: 'not saved');

    await tester.enterText(find.byKey(const ValueKey('env-name-1')), 'LANG');
    await tester.enterText(find.byKey(const ValueKey('env-value-1')), 'C.UTF-8');
    await save(tester);
    expect(find.byType(ConnectionEditor), findsNothing);
    expect(env.secrets.debugValues['connection.c1.env.v1'], 'kept-secret');
    final saved = (await tester.runAsync(() => env.connections.getById('c1')))!;
    expect(saved.envVars.map((v) => v.name), ['API_TOKEN', 'LANG']);
    await finish(tester, env);
  });

  testApp('agent forwarding on a Production server asks first', (tester) async {
    final env = await open(tester);
    await tester.enterText(field('Host'), 'db.example');
    await tester.enterText(field('Username'), 'dba');
    select<EnvironmentTag>(tester, 'Environment').onChanged(EnvironmentTag.production);
    await settle(tester);
    select<AgentForwarding>(tester, 'Agent forwarding').onChanged(AgentForwarding.on);
    await settle(tester);
    expect(find.textContaining('can use the keys in your agent'), findsOneWidget);
    await save(tester);
    expect(find.text('Forward your SSH agent to a Production server?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await settle(tester);
    expect(await tester.runAsync(env.connections.getAll), isEmpty);
    await save(tester);
    await tester.tap(find.text('Forward the agent'));
    await settle(tester);
    expect((await tester.runAsync(env.connections.getAll))!.single.agentForwarding, AgentForwarding.on);
    await finish(tester, env);
  });

  testApp('with the agent login a single key can be pinned', (tester) async {
    final env = await open(
      tester,
      before: (env) => env.keys.upsert(
        SshKeyMetadata(
          id: 'sk',
          label: 'yubikey',
          algorithm: 'sk-ssh-ed25519@openssh.com',
          publicKey: 'sk-ssh-ed25519@openssh.com AAAA',
          fingerprint: 'SHA256:yubi',
          encrypted: false,
          privateKeyRef: 'key.sk.none',
          source: SshKeySource.securityKey,
          createdAt: at,
          updatedAt: at,
        ),
      ),
    );
    await tester.enterText(field('Host'), 'web.example');
    await tester.enterText(field('Username'), 'u');
    select<AuthMethod>(tester, 'Method').onChanged(AuthMethod.agent);
    await settle(tester);
    final pin = select<String?>(tester, 'Agent key');
    expect(pin.options, [null, 'SHA256:yubi']);
    expect(pin.label('SHA256:yubi'), contains('yubikey (security key)'));
    pin.onChanged('SHA256:yubi');
    await settle(tester);
    await save(tester);
    expect((await tester.runAsync(env.connections.getAll))!.single.agentKeyFingerprint, 'SHA256:yubi');
    await finish(tester, env);
  });

  testApp('a group value is shown inherited, and taken only when chosen', (tester) async {
    final env = await open(
      tester,
      before: (env) async {
        await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Prod'));
        await env.groupSettings.save(
          const GroupDefaults(groupId: 'g', username: 'deploy', executionPolicy: ExecutionPolicy.readOnly),
        );
      },
    );
    await tester.enterText(field('Host'), 'web.example');
    await tester.enterText(field('Username'), 'me');
    select<String?>(tester, 'Group').onChanged('g');
    await settle(tester);
    // Not inherited yet: the own value with the group's shown as overridden.
    expect(find.textContaining('Overrides "Prod" (deploy)'), findsOneWidget);
    final row = find.byKey(const ValueKey('inheritable-username'));
    await tester.tap(find.descendant(of: row, matching: find.text("Use group's value")));
    await settle(tester);
    expect(find.descendant(of: row, matching: find.text('inherited from Prod')), findsOneWidget);
    await save(tester);
    final saved = (await tester.runAsync(env.connections.getAll))!.single;
    expect(saved.inheritedFields, {InheritableField.username});
    expect(saved.executionPolicy, ExecutionPolicy.standard, reason: 'not inherited, so its own');
    // The connections page shows it as used.
    await settle(tester);
    expect(find.textContaining('deploy@web.example'), findsWidgets);
    await finish(tester, env);
  });
}
