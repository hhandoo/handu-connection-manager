// The app must start and every page must open without touching the network:
// no connection, no listening socket, no HTTP request. Saved servers, a port
// forward marked "start automatically" and every settings section are
// included, so a page that connected on its own would be caught.

import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/features/settings/ui/settings_page.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

final class _SocketTrap extends IOOverrides {
  final attempts = <String>[];

  @override
  Future<Socket> socketConnect(host, int port, {sourceAddress, int sourcePort = 0, Duration? timeout}) {
    attempts.add('connect to $host:$port');
    return Future.error(const SocketException('Network access is blocked in this test'));
  }

  @override
  Future<ConnectionTask<Socket>> socketStartConnect(host, int port, {sourceAddress, int sourcePort = 0}) {
    attempts.add('start connecting to $host:$port');
    return Future.error(const SocketException('Network access is blocked in this test'));
  }

  @override
  Future<ServerSocket> serverSocketBind(
    address,
    int port, {
    int backlog = 0,
    bool v6Only = false,
    bool shared = false,
  }) {
    attempts.add('listen on $address:$port');
    return Future.error(const SocketException('Network access is blocked in this test'));
  }
}

class _HttpTrap extends HttpOverrides {
  final attempts = <String>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    attempts.add('HTTP client created');
    throw const SocketException('Network access is blocked in this test');
  }
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('starts and opens every page without network access', (tester) async {
    final sockets = _SocketTrap();
    final http = _HttpTrap();
    final previousIo = IOOverrides.current;
    final previousHttp = HttpOverrides.current;
    IOOverrides.global = sockets;
    HttpOverrides.global = http;
    addTearDown(() {
      IOOverrides.global = previousIo;
      HttpOverrides.global = previousHttp;
    });

    final env = await pumpApp(
      tester,
      data: true,
      before: (env) async {
        await env.forwards.upsert(
          PortForwardRule(
            id: 'auto',
            connectionId: 'c2',
            type: ForwardType.local,
            bindPort: 18080,
            targetHost: 'db.internal',
            targetPort: 5432,
            autoStart: true,
            createdAt: at,
          ),
        );
      },
    );
    for (final d in AppDestination.values) {
      rootNavigatorKey.currentContext!.go(d.path);
      await settle(tester);
      expect(tester.takeException(), isNull, reason: d.path);
    }
    for (final s in SettingsSection.values.map((s) => s.name)) {
      rootNavigatorKey.currentContext!.go('/settings?section=$s');
      await settle(tester);
      expect(tester.takeException(), isNull, reason: 'settings/$s');
    }
    await tester.pump(const Duration(seconds: 30));

    expect(sockets.attempts, isEmpty, reason: 'The app opened sockets without a user action');
    expect(http.attempts, isEmpty, reason: 'The app made HTTP requests without a user action');

    // The traps see what the app would use: dartssh2's socket, plain sockets
    // and listening sockets.
    await tester.runAsync(() async {
      await expectLater(SSHSocket.connect('192.0.2.1', 22), throwsA(isA<SocketException>()));
      await expectLater(ServerSocket.bind('127.0.0.1', 0), throwsA(isA<SocketException>()));
    });
    expect(sockets.attempts, ['connect to 192.0.2.1:22', 'listen on 127.0.0.1:0']);
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
