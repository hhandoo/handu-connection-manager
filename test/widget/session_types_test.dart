import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/services.dart' show LogicalKeyboardKey;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/connections/ui/quick_connect.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_backend.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_port.dart';
import 'package:handu_link/features/terminal/history/history_providers.dart';
import 'package:handu_link/features/terminal/session_origin.dart';
import 'package:handu_link/features/terminal/terminal_session.dart';
import 'package:handu_link/features/terminal/ui/terminal_workspace.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/shared/dialogs/app_dialogs.dart';
import 'package:handu_link/shared/shell/app_shortcuts.dart';
import 'package:handu_link/shared/widgets/responsive.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:xterm2/xterm.dart' show TerminalKey;

import '../support/app_harness.dart';
import '../support/fake_terminal.dart';
import '../support/fonts.dart';

class _Link implements SerialLink {
  // ignore: close_sinks
  final input0 = StreamController<Uint8List>();
  final written = <int>[];
  final calls = <String>[];

  @override
  Stream<Uint8List> get input => input0.stream;
  @override
  void write(List<int> bytes) => written.addAll(bytes);
  @override
  void setDtr(bool on) => calls.add('dtr $on');
  @override
  void setRts(bool on) => calls.add('rts $on');
  @override
  Future<void> sendBreak() async => calls.add('break');
  @override
  Future<void> close() async {}
}

/// A serial driver with one adapter plugged in.
class _Driver implements SerialDriver {
  final links = <_Link>[];
  final opened = <(String, SerialEndpointOptions)>[];

  @override
  bool isPortName(String name) => name.startsWith('/dev/');
  @override
  Future<List<SerialPortInfo>> list() async => const [
    SerialPortInfo(path: '/dev/serial/by-id/usb-FTDI_A1', device: '/dev/ttyUSB0', description: 'FTDI FT232R'),
  ];
  @override
  Future<SerialLink> open(String name, SerialEndpointOptions options) async {
    opened.add((name, options));
    final link = _Link();
    links.add(link);
    return link;
  }
}

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);

  Future<void> settleAll(WidgetTester tester) async {
    await settle(tester);
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  late List<FakeBackend> telnetBackends;
  late _Driver driver;

  List<Override> overrides() {
    telnetBackends = [];
    driver = _Driver();
    return [
      sshConnectorProvider.overrideWithValue(FakeConnector()),
      serialDriverProvider.overrideWithValue(driver),
      // Telnet lines go to a backend the test drives; serial ports go
      // through the real backend factory and the fake driver.
      endpointBackendsProvider.overrideWith((ref) {
        final serial = SerialBackend.new;
        return (endpoint) => switch (endpoint.protocol) {
          'telnet' => _track(FakeBackend(), telnetBackends),
          'serial' => serial(driver: driver, port: endpoint.host, options: endpoint.serial),
          _ => null,
        };
      }),
    ];
  }

  WorkspaceController workspace(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Overlay).first)).read(workspaceProvider.notifier);

  testApp('a Telnet connection is added in its own editor and opens in a terminal with warnings', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/endpoints',
      overrides: overrides(),
      before: (env) async {
        final now = DateTime(2026);
        await env.connections.upsert(
          ConnectionProfile(
            id: 'bastion',
            name: 'Bastion',
            host: 'bastion.lan',
            username: 'ops',
            createdAt: now,
            updatedAt: now,
          ),
        );
      },
    );
    await tester.tap(find.text('Add endpoint'));
    await settle(tester);
    await tester.tap(find.text('Telnet connection'));
    await settle(tester);
    expect(inDialog(find.text('Add Telnet connection')), findsOneWidget);
    expect(inDialog(find.textContaining('Telnet is not encrypted')), findsOneWidget);
    expect(inDialog(find.textContaining('No password is saved')), findsOneWidget);

    // Through SSH needs a connection chosen.
    await tester.enterText(find.byKey(const Key('telnet-host')), 'switch.lan');
    await tester.enterText(find.byKey(const Key('telnet-port')), '2323');
    await tester.tap(inDialog(find.text('Reach through an SSH connection')));
    await settle(tester);
    expect(inDialog(find.textContaining('only the hop from that server')), findsOneWidget);
    await tester.tap(inDialog(find.text('Add')));
    await settle(tester);
    expect(inDialog(find.text('Choose the SSH connection to go through.')), findsOneWidget);
    await tester.tap(inDialog(find.text('Choose an SSH connection')));
    await settle(tester);
    await tester.tap(find.textContaining('Bastion').last);
    await settle(tester);
    await tester.tap(inDialog(find.text('Add')));
    await settle(tester);
    expect(find.byType(AppDialog), findsNothing);

    final saved = (await tester.runAsync(env.endpoints.getAll))!.single;
    expect(saved.protocol, 'telnet');
    expect(saved.host, 'switch.lan');
    expect(saved.port, 2323);
    expect(saved.viaConnectionId, 'bastion');
    expect(saved.telnet.throughSsh, isTrue);
    expect(saved.credentialId, isNull);
    expect(find.text('Not encrypted'), findsOneWidget);
    expect(find.text('Through SSH'), findsOneWidget);
    expect(find.text('telnet://switch.lan:2323'), findsOneWidget);

    // Editing opens the Telnet editor, never the web service one.
    await tester.tap(find.byType(MenuIconButton).last);
    await settle(tester);
    await tester.tap(find.text('Edit…'));
    await settle(tester);
    expect(inDialog(find.text('Edit "switch.lan"')), findsOneWidget);
    expect(inDialog(find.text('Address')), findsNothing);
    expect(find.byKey(const Key('telnet-host')), findsOneWidget);
    await tester.tap(inDialog(find.text('Reach through an SSH connection')));
    await settle(tester);
    await tester.tap(inDialog(find.text('Save')));
    await settle(tester);
    final direct = (await tester.runAsync(env.endpoints.getAll))!.single;
    expect(direct.viaConnectionId, isNull);
    expect(direct.telnet.throughSsh, isFalse);
    expect(find.text('Through SSH'), findsNothing);

    // Open in a terminal: first line, status bar and tab all warn.
    await tester.tap(find.bySemanticsLabel('Open "switch.lan" in a terminal'));
    await settleAll(tester);
    expect(find.byType(TerminalWorkspace), findsOneWidget);
    final ws = workspace(tester);
    final s = ws.focusedSession!;
    expect((s.origin as EndpointOrigin).endpoint.id, direct.id);
    final lines = s.terminal.buffer.getText().split('\n');
    expect(lines.first, contains('Telnet is not encrypted'));
    expect(find.text('Not encrypted'), findsOneWidget);
    // The status bar warns, and the tab carries the marker.
    expect(find.bySemanticsLabel(RegExp('Warning: Not encrypted')), findsWidgets);
    expect(find.byIcon(LucideIcons.lockOpen), findsNWidgets(2), reason: 'one in the status bar, one on the tab');
    expect(telnetBackends.where((b) => b.opened), hasLength(1));

    final events = (await tester.runAsync(() => env.activity.query(const ActivityFilter())))!;
    expect(events.map((e) => e.action), contains('endpoint_terminal_opened'));
    expect((await tester.runAsync(() => env.endpoints.getById(direct.id)))!.lastUsedAt, isNotNull);
    await finish(tester, env);
  });

  testApp('a serial connection picks a found port, opens through the driver and drives DTR and break', (tester) async {
    final env = await pumpApp(tester, location: '/endpoints', overrides: overrides());
    await tester.tap(find.text('Add endpoint'));
    await settle(tester);
    await tester.tap(find.text('Serial connection'));
    await settle(tester);
    expect(inDialog(find.text('Add serial connection')), findsOneWidget);
    // The permission hint is for Linux only; the editor asks the real system.
    expect(inDialog(find.textContaining('"dialout" group')), Platform.isLinux ? findsOneWidget : findsNothing);
    await tester.tap(inDialog(find.text('Choose a port (1 found)')));
    await settle(tester);
    await tester.tap(find.textContaining('FTDI FT232R').last);
    await settle(tester);
    expect(
      (tester.widget(find.byKey(const Key('serial-port'))) as TextField).controller!.text,
      '/dev/serial/by-id/usb-FTDI_A1',
    );
    await tester.enterText(find.byKey(const Key('serial-baud')), '10');
    await tester.tap(inDialog(find.text('Add')));
    await settle(tester);
    expect(inDialog(find.textContaining('Enter a rate between')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('serial-baud')), '115200');
    await tester.tap(inDialog(find.text('Add')));
    await settle(tester);
    expect(find.byType(AppDialog), findsNothing);
    final saved = (await tester.runAsync(env.endpoints.getAll))!.single;
    expect(saved.protocol, 'serial');
    expect(saved.name, 'FTDI FT232R');
    expect(saved.serial.baudRate, 115200);
    expect(find.text('/dev/serial/by-id/usb-FTDI_A1'), findsOneWidget);
    expect(find.text('115200 8N1'), findsOneWidget);
    expect(find.text('Not encrypted'), findsNothing, reason: 'a cable on this computer is not a network');
    expect(find.bySemanticsLabel('Check "FTDI FT232R"'), findsNothing, reason: 'a serial line has no check');

    await tester.tap(find.bySemanticsLabel('Open "FTDI FT232R" in a terminal'));
    await settleAll(tester);
    final s = workspace(tester).focusedSession!;
    expect(s.status, TerminalStatus.connected);
    expect(driver.opened.single.$1, '/dev/serial/by-id/usb-FTDI_A1');
    expect(driver.opened.single.$2.baudRate, 115200);
    s.terminal.textInput('AT');
    s.terminal.keyInput(TerminalKey.enter);
    expect(String.fromCharCodes(driver.links.single.written), 'AT\r');
    driver.links.single.input0.add(Uint8List.fromList('OK\r\n'.codeUnits));
    await settleAll(tester);
    expect(s.terminal.buffer.getText(), contains('OK'));

    expect(find.bySemanticsLabel('DTR raised'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('DTR raised'));
    await settleAll(tester);
    expect(find.bySemanticsLabel('DTR lowered'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Send break'));
    await settleAll(tester);
    expect(driver.links.single.calls, ['dtr false', 'break']);
    expect(find.bySemanticsLabel(RegExp('serial port takes one session')), findsWidgets);
    expect(find.text('Serial'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('Quick connect opens "telnet host port" and "serial PORT baud" in terminals', (tester) async {
    final env = await pumpApp(tester, overrides: overrides());
    final address = find.byType(TextField).first;
    await tester.enterText(address, 'telnet switch.lan 2323');
    await tester.tap(find.text('Connect'));
    await settleAll(tester);
    final ws = workspace(tester);
    final telnet = ws.focusedSession!.origin as EndpointOrigin;
    expect(telnet.endpoint.protocol, 'telnet');
    expect(telnet.address, 'switch.lan:2323');
    expect(await tester.runAsync(env.endpoints.getAll), isEmpty, reason: 'not saved unless asked');

    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    rootNavigatorKey.currentContext!.go('/dashboard');
    await settleAll(tester);
    await tester.enterText(find.byType(TextField).first, 'serial /dev/ttyUSB0 57600');
    await tester.tap(find.text('Connect'));
    await settleAll(tester);
    expect(driver.opened.single.$1, '/dev/ttyUSB0');
    expect(driver.opened.single.$2.baudRate, 57600);

    rootNavigatorKey.currentContext!.go('/dashboard');
    await settleAll(tester);
    await tester.enterText(find.byType(TextField).first, 'telnet a b');
    await tester.tap(find.text('Connect'));
    await settleAll(tester);
    expect(find.textContaining('Enter "telnet host [port]"'), findsOneWidget);
    expect(ws.state.tabs, hasLength(2));
    await finish(tester, env);
  });

  testApp('the command palette lists Telnet and serial endpoints and opens them', (tester) async {
    final env = await pumpApp(
      tester,
      overrides: overrides(),
      before: (env) async {
        final at = DateTime(2026);
        await env.endpoints.upsert(
          Endpoint(id: 't', name: 'Core switch', protocol: 'telnet', host: 'core.lan', createdAt: at, updatedAt: at),
        );
        await env.endpoints.upsert(
          Endpoint(id: 'w', name: 'Grafana', protocol: 'https', host: 'grafana.lan', createdAt: at, updatedAt: at),
        );
      },
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(Overlay).first));
    container.read(commandDispatcherProvider).run(AppCommand.commandPalette);
    await settleAll(tester);
    await tester.enterText(find.byType(TextField).last, 'core switch');
    await settleAll(tester);
    expect(find.textContaining('not encrypted'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleAll(tester);
    final s = container.read(workspaceProvider.notifier).focusedSession!;
    expect((s.origin as EndpointOrigin).endpoint.id, 't');
    expect(telnetBackends.where((b) => b.opened), hasLength(1));

    container.read(commandDispatcherProvider).run(AppCommand.commandPalette);
    await settleAll(tester);
    await tester.enterText(find.byType(TextField).last, 'grafana');
    await settleAll(tester);
    expect(find.text('Grafana'), findsNothing, reason: 'web services do not open in a terminal');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settleAll(tester);
    await finish(tester, env);
  });

  testApp('Telnet and serial lines never feed command history or history suggestions', (tester) async {
    final at = DateTime(2026);
    final telnet = Endpoint(
      id: 'tel1',
      name: 'Core switch',
      protocol: 'telnet',
      host: 'core.lan',
      viaConnectionId: 'bastion',
      options: const {'throughSsh': true},
      createdAt: at,
      updatedAt: at,
    );
    final serial = Endpoint(
      id: 'ser1',
      name: 'Console',
      protocol: 'serial',
      host: '/dev/ttyUSB0',
      createdAt: at,
      updatedAt: at,
    );
    final env = await pumpApp(
      tester,
      overrides: overrides(),
      // History is on, even for the ids of the endpoints and of the SSH
      // connection the Telnet line goes through.
      settings: const AppSettings(commandHistoryEnabled: true, commandHistoryServers: ['bastion', 'tel1', 'ser1']),
      before: (env) async {
        await env.connections.upsert(
          ConnectionProfile(
            id: 'bastion',
            name: 'Bastion',
            host: 'bastion.lan',
            username: 'ops',
            createdAt: at,
            updatedAt: at,
          ),
        );
        await env.endpoints.upsert(telnet);
        await env.endpoints.upsert(serial);
      },
    );
    final container = ProviderScope.containerOf(tester.element(find.byType(Overlay).first));
    final ws = container.read(workspaceProvider.notifier);
    final sessions = [ws.openEndpoint(telnet), ws.openEndpoint(serial)];
    await settleAll(tester);
    for (final s in sessions) {
      expect(historyConnectionId(s), isNull);
      expect(s.capture.onCommand, isNull, reason: '${s.origin.label}: nothing listens for typed commands');
    }
    // A device prompt and the password typed at it.
    telnetBackends.lastWhere((b) => b.opened).print('Password: ');
    await settleAll(tester);
    sessions.first.terminal.textInput('enable-secret');
    sessions.first.terminal.keyInput(TerminalKey.enter);
    driver.links.last.input0.add(Uint8List.fromList('login: '.codeUnits));
    await settleAll(tester);
    sessions.last.terminal.textInput('admin');
    sessions.last.terminal.keyInput(TerminalKey.enter);
    await settleAll(tester);
    final history = container.read(commandHistoryProvider);
    expect(await tester.runAsync(history.count), 0);
    for (final s in sessions) {
      expect(await tester.runAsync(() => history.suggestionsFor(historyConnectionId(s))), isEmpty);
    }
    expect(find.text('Recording'), findsNothing);
    await finish(tester, env);
  });

  group('parseQuickEndpoint', () {
    test('reads Telnet and serial addresses and leaves SSH ones alone', () {
      expect(parseQuickEndpoint('telnet switch.lan'), (
        protocol: 'telnet',
        host: 'switch.lan',
        port: null,
        baudRate: null,
      ));
      expect(parseQuickEndpoint('telnet 10.0.0.2 2323')?.port, 2323);
      expect(parseQuickEndpoint('telnet [::1]:23')?.host, '::1');
      expect(parseQuickEndpoint('telnet://router:2601')?.port, 2601);
      expect(parseQuickEndpoint('serial COM3 115200'), (
        protocol: 'serial',
        host: 'COM3',
        port: null,
        baudRate: 115200,
      ));
      expect(parseQuickEndpoint('serial /dev/ttyACM0')?.baudRate, isNull);
      expect(parseQuickEndpoint('root@server'), isNull);
      expect(parseQuickEndpoint('telnetserver.lan'), isNull);
      expect(parseQuickEndpoint('telnet a b'), isNull);
      expect(parseQuickEndpoint('telnet host 70000'), isNull);
      expect(parseQuickEndpoint('telnet user@host'), isNull);
      expect(parseQuickEndpoint('telnet://user:pw@host'), isNull);
      expect(parseQuickEndpoint('serial COM3 9'), isNull);
    });
  });
}

FakeBackend _track(FakeBackend b, List<FakeBackend> list) {
  list.add(b);
  return b;
}
