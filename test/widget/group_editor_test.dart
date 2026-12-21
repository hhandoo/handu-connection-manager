import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/connections/ui/group_editor.dart';
import 'package:handu_link/features/connections/ui/profile_fields.dart';
import 'package:handu_link/shared/widgets/app_select.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

/// The group settings dialog: inherited values, the impact confirmation,
/// opting existing connections in, and the delete choice.
void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  const top = ConnectionGroup(id: 'top', name: 'Top');
  const team = ConnectionGroup(id: 'team', name: 'Team', parentId: 'top');
  final now = DateTime(2026);

  Finder row(InheritableField f) => find.byKey(ValueKey('group-${f.name}'));
  Finder inRow(InheritableField f, Finder m) => find.descendant(of: row(f), matching: m);

  Future<void> tapIn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await settle(tester);
  }

  Future<TestEnv> open(WidgetTester tester, ConnectionGroup group, {Future<void> Function(TestEnv)? before}) async {
    final env = await pumpApp(
      tester,
      location: '/connections',
      before: (env) async {
        await env.groups.upsert(top);
        await env.groups.upsert(team);
        await env.groupSettings.save(const GroupDefaults(groupId: 'top', username: 'top-user'));
        await before?.call(env);
      },
    );
    unawaited(showGroupEditor(rootNavigatorKey.currentContext!, group));
    await settle(tester);
    return env;
  }

  ConnectionProfile member(String name, Set<InheritableField> inherits) => ConnectionProfile(
    id: name,
    name: name,
    host: '$name.example.com',
    username: 'own',
    groupId: 'team',
    inheritedFields: inherits,
    createdAt: now,
    updatedAt: now,
  );

  testApp("a subgroup shows the parent's values and saves only what it sets", (tester) async {
    final env = await open(tester, team);
    expect(inRow(InheritableField.username, find.text('top-user')), findsOneWidget);
    expect(inRow(InheritableField.username, find.text('inherited from Top')), findsOneWidget);
    expect(inRow(InheritableField.port, find.text('inherited from the app settings')), findsOneWidget);

    await tapIn(tester, inRow(InheritableField.username, find.text('Override')));
    await tester.enterText(inRow(InheritableField.username, find.byType(TextField)), 'team-user');
    await tapIn(tester, find.text('Save'));
    expect(find.byType(GroupEditor), findsNothing);
    final saved = (await tester.runAsync(() => env.groupSettings.get('team')))!;
    expect(saved.username, 'team-user');
    expect(
      [
        for (final f in InheritableField.values)
          if (saved.sets(f)) f,
      ],
      [InheritableField.username],
    );
    await finish(tester, env);
  });

  testApp('a set field must be valid before saving', (tester) async {
    final env = await open(tester, team);
    await tapIn(tester, inRow(InheritableField.port, find.text('Override')));
    await tester.enterText(inRow(InheritableField.port, find.byType(TextField)), '70000');
    await tapIn(tester, inRow(InheritableField.proxy, find.text('Override')));
    await tapIn(tester, find.text('Save'));
    expect(find.text('Port must be 1–65535.'), findsOneWidget);
    expect(find.text('Choose a proxy, or leave it to the parent.'), findsOneWidget);
    expect(find.byType(GroupEditor), findsOneWidget);
    expect(await tester.runAsync(() => env.groupSettings.get('team')), isNull);
    await finish(tester, env);
  });

  testApp('turning on agent forwarding for inheriting connections asks first', (tester) async {
    final env = await open(
      tester,
      team,
      before: (env) => env.connections.upsert(member('web', {InheritableField.agentForwarding})),
    );
    await tapIn(tester, inRow(InheritableField.agentForwarding, find.text('Override')));
    tester
        .widget<AppSelect<AgentForwarding>>(
          inRow(InheritableField.agentForwarding, find.byWidgetPredicate((w) => w is AppSelect<AgentForwarding>)),
        )
        .onChanged(AgentForwarding.on);
    await settle(tester);
    await tapIn(tester, find.text('Save'));
    expect(find.textContaining('This changes how 1 connection(s) behave'), findsOneWidget);
    expect(find.textContaining('Their servers may use the keys in your SSH agent. (web)'), findsOneWidget);
    await tapIn(tester, find.text('Cancel').last);
    expect(await tester.runAsync(() => env.groupSettings.get('team')), isNull);

    await tapIn(tester, find.text('Save'));
    await tapIn(tester, find.text('Save anyway'));
    expect((await tester.runAsync(() => env.groupSettings.get('team')))!.agentForwarding, AgentForwarding.on);
    await finish(tester, env);
  });

  testApp('making existing connections use the settings leaves risky fields unticked', (tester) async {
    final env = await open(
      tester,
      team,
      before: (env) async {
        await env.groupSettings.save(
          const GroupDefaults(groupId: 'team', username: 'team-user', agentForwarding: AgentForwarding.on),
        );
        await env.connections.upsert(member('web', const {}));
      },
    );
    await tapIn(tester, find.text('Make existing connections use these settings…'));
    ProfileCheckbox box(String label) => tester.widget<ProfileCheckbox>(
      find.byWidgetPredicate((w) => w is ProfileCheckbox && w.label.startsWith(label)),
    );
    expect(box(InheritableField.username.label).value, isTrue);
    expect(box(InheritableField.agentForwarding.label).value, isFalse);
    expect(box(InheritableField.agentForwarding.label).label, contains('changes what servers see'));
    await tapIn(tester, find.text('Apply to 1 connection(s)'));
    final c = (await tester.runAsync(() => env.connections.getById('web')))!;
    expect(c.inheritedFields, {InheritableField.username});
    expect(find.textContaining('1 connection(s) now use these settings'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('deleting a group keeps the values by default', (tester) async {
    final env = await pumpApp(tester, location: '/connections');
    bool? result = false;
    Future<void> ask() async {
      result = false;
      unawaited(showDeleteGroupDialog(rootNavigatorKey.currentContext!, team).then((v) => result = v));
      await settle(tester);
      expect(find.text('Keep their current values'), findsOneWidget);
      expect(find.text("Use the parent group's settings"), findsOneWidget);
    }

    await ask();
    await tapIn(tester, find.text('Delete group'));
    expect(result, isTrue);

    await ask();
    await tapIn(tester, find.byKey(const ValueKey('delete-group-parent')));
    await tapIn(tester, find.text('Delete group'));
    expect(result, isFalse);

    await ask();
    await tapIn(tester, find.text('Cancel'));
    expect(result, isNull);
    await finish(tester, env);
  });
}
