import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/connections/ui/connection_editor.dart';
import 'package:handu_link/features/connections/ui/profile_fields.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  final proxy = NetworkProxy(id: 'px', name: 'Tor', host: '127.0.0.1', port: 9050, createdAt: at, updatedAt: at);
  const plain = ConnectionEnvVar(id: 'v1', name: 'LANG', value: 'en_GB.UTF-8');
  const secret = ConnectionEnvVar(id: 'v2', name: 'API_TOKEN', secret: true);
  final profile = ConnectionProfile(
    id: 'c1',
    name: 'web',
    host: 'web.example',
    username: 'deploy',
    authMethod: AuthMethod.agent,
    agentForwarding: AgentForwarding.ask,
    proxyId: 'px',
    envVars: const [plain, secret],
    agentKeyFingerprint: 'SHA256:abc',
    inheritedFields: const {InheritableField.keepAlive},
    createdAt: at,
    updatedAt: at,
  );

  Future<TestEnv> open(WidgetTester tester, {ConnectionProfile? existing, ConnectionProfile? template}) async {
    final env = await pumpApp(
      tester,
      location: '/connections',
      before: (env) async {
        await env.proxies.upsert(proxy);
        await env.connections.upsert(profile);
      },
    );
    unawaited(
      showAppDialog<ConnectionProfile>(
        rootNavigatorKey.currentContext!,
        (_) => ConnectionEditor(existing: existing, template: template),
        dismissible: false,
      ),
    );
    await settle(tester);
    return env;
  }

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is LabeledField && w.label == label),
    matching: find.byType(TextField),
  );

  testApp('the editor shows its six sections in order', (tester) async {
    final env = await open(tester);
    // Section headings are in sentence case; "Login" is also a field's label.
    Finder heading(ProfileSection s) => find.byWidgetPredicate((w) => w is FormSection && w.title == s.title);
    final tops = [for (final s in ProfileSection.values) tester.getTopLeft(heading(s)).dy];
    expect(tops, orderedEquals([...tops]..sort()));
    // Each field sits under its section.
    double top(String label) =>
        tester.getTopLeft(find.byWidgetPredicate((w) => w is LabeledField && w.label == label)).dy;
    double section(ProfileSection s) => tester.getTopLeft(heading(s)).dy;
    expect(top('Host'), lessThan(section(ProfileSection.login)));
    expect(top('Method'), greaterThan(section(ProfileSection.login)));
    expect(top('Saved jump host'), greaterThan(section(ProfileSection.route)));
    expect(top('Startup command'), greaterThan(section(ProfileSection.session)));
    expect(top('Commands run without a terminal'), greaterThan(section(ProfileSection.safety)));
    expect(top('Custom fields'), greaterThan(section(ProfileSection.advanced)));
    expectNoOverflow(tester);
    await finish(tester, env);
  });

  testApp('saving an edited connection keeps the settings the form does not show', (tester) async {
    final env = await open(tester, existing: profile);
    await tester.enterText(field('Name'), 'web-renamed');
    await tester.tap(find.text('Save'));
    await settle(tester);
    final saved = (await tester.runAsync(() => env.connections.getById('c1')))!;
    expect(saved.name, 'web-renamed');
    expect(saved.agentForwarding, AgentForwarding.ask);
    expect(saved.proxyId, 'px');
    expect(saved.envVars, [plain, secret]);
    expect(saved.agentKeyFingerprint, 'SHA256:abc');
    expect(saved.inheritedFields, {InheritableField.keepAlive});
    await finish(tester, env);
  });

  testApp('a copy takes the plain variables only, under new ids', (tester) async {
    final env = await open(tester, template: profile.copyWith(name: 'web copy'));
    await tester.tap(find.text('Save'));
    await settle(tester);
    final all = (await tester.runAsync(env.connections.getAll))!;
    final copy = all.singleWhere((c) => c.id != 'c1');
    expect(copy.name, 'web copy');
    expect(copy.proxyId, 'px');
    expect(copy.agentForwarding, AgentForwarding.ask);
    expect(copy.envVars.map((v) => (v.name, v.value, v.secret)), [('LANG', 'en_GB.UTF-8', false)]);
    expect(copy.envVars.single.id, isNot('v1'));
    await finish(tester, env);
  });

  testApp('an inheritable row shows the group\'s value or the own editor', (tester) async {
    final env = await pumpApp(tester);
    var inherited = true;
    unawaited(
      showAppDialog<void>(
        rootNavigatorKey.currentContext!,
        (_) => StatefulBuilder(
          builder: (context, setState) => AppDialog(
            title: 'Rows',
            child: Column(
              children: [
                InheritableRow<int>(
                  label: 'Keep-alive',
                  inheritance: Inheritance(
                    groupName: 'Production',
                    value: 30,
                    valueLabel: '30 s',
                    inherited: inherited,
                  ),
                  onInheritChanged: (v) => setState(() => inherited = v),
                  child: const Text('own editor'),
                ),
                const InheritableRow<int>(label: 'Port', child: Text('port editor')),
              ],
            ),
          ),
        ),
      ),
    );
    await settle(tester);
    expect(find.text('30 s'), findsOneWidget);
    expect(find.text('inherited from Production'), findsOneWidget);
    expect(find.text('own editor'), findsNothing);
    // A row no group sets is a plain field.
    expect(find.text('port editor'), findsOneWidget);
    await tester.tap(find.text('Override'));
    await settle(tester);
    expect(inherited, isFalse);
    expect(find.text('own editor'), findsOneWidget);
    expect(find.text('Overrides "Production" (30 s).'), findsOneWidget);
    await tester.tap(find.text('Use group\'s value'));
    await settle(tester);
    expect(inherited, isTrue);
    expect(find.text('own editor'), findsNothing);
    await finish(tester, env);
  });
}
