import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/port_forwarding/forwarding_service.dart';
import 'package:handu_link/shared/shell/app_shell.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Finder inSidebar(Finder f) => find.descendant(of: find.byType(Sidebar), matching: f);

  Future<AppSettings> stored(WidgetTester tester, TestEnv env) async {
    final raw = await tester.runAsync(() => env.settings.read(settingsKey));
    return AppSettings.fromJson(jsonDecode(raw!) as Map<String, Object?>);
  }

  group('sections', () {
    test('every destination is in exactly one section', () {
      for (final d in AppDestination.values) {
        expect(NavSection.values.where((s) => s.destinations.contains(d)), hasLength(1), reason: d.name);
        expect(NavSection.of(d).destinations, contains(d));
      }
    });

    test('only sections with a heading can be folded', () {
      expect(NavSection.start.collapsible, isFalse);
      expect(NavSection.app.collapsible, isFalse);
      expect(NavSection.connections.collapsible, isTrue);
    });

    test('folded sections are kept in the settings and survive unknown values', () {
      const s = AppSettings(collapsedNavSections: {'automation', 'security'});
      final json = s.toJson();
      expect(json['collapsedNavSections'], ['automation', 'security']);
      expect(AppSettings.fromJson(jsonDecode(jsonEncode(json)) as Map<String, Object?>).collapsedNavSections, {
        'security',
        'automation',
      });
      // Settings written by an older version have no such key.
      expect(AppSettings.fromJson(const {}).collapsedNavSections, isEmpty);
      expect(AppSettings.fromJson(const {'collapsedNavSections': 'tools'}).collapsedNavSections, isEmpty);
      expect(
        AppSettings.fromJson(const {
          'collapsedNavSections': ['security', 3, null],
        }).collapsedNavSections,
        {'security'},
      );
      // 0.4.0 renamed "Tools" to "Automation"; a folded Tools section stays folded.
      expect(
        AppSettings.fromJson(const {
          'collapsedNavSections': ['tools'],
        }).collapsedNavSections,
        {'automation'},
      );
    });
  });

  testApp('a section folds and unfolds from its heading, and stays folded', (tester) async {
    final env = await pumpApp(tester, location: '/dashboard');
    expect(inSidebar(find.text('SSH keys')), findsOneWidget);
    final heading = find.bySemanticsLabel('Security');
    expect(tester.getSemantics(heading), isSemantics(isButton: true, hasExpandedState: true, isExpanded: true));

    await tester.tap(inSidebar(find.text('SECURITY')));
    await settle(tester);
    expect(inSidebar(find.text('SSH keys')), findsNothing);
    expect(inSidebar(find.text('Credentials')), findsNothing);
    expect(inSidebar(find.text('Known hosts')), findsNothing);
    expect(inSidebar(find.text('SSH connections')), findsOneWidget);
    expect(tester.getSemantics(heading), isSemantics(hasExpandedState: true, isExpanded: false));
    expect((await stored(tester, env)).collapsedNavSections, {'security'});

    await tester.tap(inSidebar(find.text('SECURITY')));
    await settle(tester);
    expect(inSidebar(find.text('SSH keys')), findsOneWidget);
    expect((await stored(tester, env)).collapsedNavSections, isEmpty);
    await finish(tester, env);
  });

  testApp('a folded section still shows the page that is open', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/keys',
      settings: const AppSettings(collapsedNavSections: {'security'}),
    );
    expect(inSidebar(find.text('SSH keys')), findsOneWidget);
    expect(inSidebar(find.text('Credentials')), findsNothing);
    await finish(tester, env);
  });

  testApp('a folded section shows how much live work it hides', (tester) async {
    final env = await pumpApp(
      tester,
      settings: const AppSettings(collapsedNavSections: {'network'}),
      overrides: [forwardingServiceProvider.overrideWith((ref) => _BusyForwards())],
    );
    expect(inSidebar(find.text('Port forwarding')), findsNothing);
    expect(find.bySemanticsLabel('Network, 2 active'), findsOneWidget);
    await tester.tap(inSidebar(find.text('NETWORK')));
    await settle(tester);
    expect(inSidebar(find.text('Port forwarding')), findsOneWidget);
    expect(find.bySemanticsLabel('Network'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('with icons only, every destination stays visible', (tester) async {
    final env = await pumpApp(
      tester,
      settings: AppSettings(
        sidebarDensity: SidebarDensity.compact,
        collapsedNavSections: {for (final s in NavSection.values) s.name},
      ),
    );
    for (final d in AppDestination.values) {
      // Ansible shows only where ansible-playbook is installed (ansible_page_test.dart).
      if (d == AppDestination.ansible) continue;
      expect(inSidebar(find.byIcon(d.icon)), findsOneWidget, reason: d.name);
    }
    expect(inSidebar(find.text('SECURITY')), findsNothing);
    await finish(tester, env);
  });

  testApp('the phone menu folds the same sections', (tester) async {
    final env = await pumpApp(
      tester,
      size: const Size(400, 820),
      settings: const AppSettings(collapsedNavSections: {'automation'}),
    );
    await tester.tap(find.descendant(of: find.byType(PhoneTopBar), matching: find.byIcon(LucideIcons.menu)));
    await settle(tester);
    expect(inSidebar(find.text('Snippets')), findsNothing);
    await tester.tap(inSidebar(find.text('AUTOMATION')));
    await settle(tester);
    expect(inSidebar(find.text('Snippets')), findsOneWidget);
    expect((await stored(tester, env)).collapsedNavSections, isEmpty);
    expectNoOverflow(tester);
    await finish(tester, env);
  });
}

/// Reports two running forwards without opening any.
class _BusyForwards extends ForwardingService {
  @override
  int get activeCount => 2;
}
