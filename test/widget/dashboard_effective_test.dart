import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:handu_link/domain/entities/entities.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

/// The dashboard's Recent and Favorites rows show a connection as it is
/// used: the user, port and environment tag its group gives it.
void main() {
  setUpAll(loadAppFonts);

  testWidgets('recent and favorite rows show the values a group gives', (tester) async {
    final at = DateTime(2026);
    final env = await pumpApp(
      tester,
      location: '/dashboard',
      before: (env) async {
        await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Prod'));
        await env.groupSettings.save(
          const GroupDefaults(groupId: 'g', username: 'deploy', port: 2200, environment: EnvironmentTag.production),
        );
        await env.connections.upsert(
          ConnectionProfile(
            id: 'web',
            name: 'web',
            host: 'web.example.com',
            username: 'stored',
            groupId: 'g',
            favorite: true,
            lastConnectedAt: at,
            inheritedFields: const {InheritableField.username, InheritableField.port, InheritableField.environment},
            createdAt: at,
            updatedAt: at,
          ),
        );
      },
    );
    await settle(tester);
    expect(find.textContaining('deploy@web.example.com:2200'), findsWidgets);
    expect(find.textContaining('stored@'), findsNothing);
    expect(find.text('Production'), findsWidgets);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
