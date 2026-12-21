import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ansible/ansible_providers.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_port.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/shared/shell/app_shortcuts.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

class _Driver extends SerialDriver {
  @override
  bool isPortName(String name) => name.startsWith('/dev/');
  @override
  Future<List<SerialPortInfo>> list() async => const [];
  @override
  Future<SerialLink> open(String name, SerialEndpointOptions options) => throw UnimplementedError();
}

/// The palette offers what each 0.4.0 feature adds, only where this device
/// can do it: Ansible where ansible-playbook is found, serial lines where
/// serial ports work, Telnet lines, "Run on several servers" for snippets,
/// and connections with the address they really use.
void main() {
  setUpAll(loadAppFonts);
  final at = DateTime(2026);

  for (final available in [true, false]) {
    testWidgets('palette entries from every feature, ${available ? 'with' : 'without'} Ansible and serial ports', (
      tester,
    ) async {
      final env = await pumpApp(
        tester,
        overrides: [
          ansibleAvailableProvider.overrideWithValue(available),
          serialDriverProvider.overrideWithValue(available ? _Driver() : null),
        ],
        before: (env) async {
          await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Team'));
          await env.groupSettings.save(const GroupDefaults(groupId: 'g', username: 'team-user'));
          await env.connections.upsert(
            ConnectionProfile(
              id: 'web',
              name: 'Web one',
              host: 'web.lan',
              username: 'stored-user',
              groupId: 'g',
              inheritedFields: const {InheritableField.username},
              createdAt: at,
              updatedAt: at,
            ),
          );
          await env.snippets.upsert(
            CommandSnippet(id: 's', name: 'Uptime check', command: 'uptime', createdAt: at, updatedAt: at),
          );
          await env.endpoints.upsert(
            Endpoint(id: 't', name: 'Core switch', protocol: 'telnet', host: 'core.lan', createdAt: at, updatedAt: at),
          );
          await env.endpoints.upsert(
            Endpoint(
              id: 'c',
              name: 'Bench console',
              protocol: 'serial',
              host: '/dev/ttyUSB0',
              createdAt: at,
              updatedAt: at,
            ),
          );
        },
      );
      final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
      container.read(commandDispatcherProvider).run(AppCommand.commandPalette);
      await settle(tester);
      Future<void> search(String q) async {
        await tester.enterText(find.byType(TextField).last, q);
        await settle(tester);
      }

      await search('web one');
      expect(find.text('Web one'), findsOneWidget);
      expect(find.text('team-user@web.lan'), findsOneWidget, reason: 'the user its group gives');
      await search('uptime check');
      expect(find.text('Run on several servers: Uptime check'), findsOneWidget);
      await search('core switch');
      expect(find.text('Core switch'), findsOneWidget);
      await search('bench console');
      expect(find.text('Bench console'), available ? findsOneWidget : findsNothing);
      await search('go to ansible');
      expect(find.text('Go to Ansible'), available ? findsOneWidget : findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      await finish(tester, env);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  }
}
