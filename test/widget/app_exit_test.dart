import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/features/ansible/ansible_session.dart';
import 'package:handu_link/features/ssh/connection_manager.dart';

import '../support/app_harness.dart';

/// Never finishes ending its connections, like servers that stopped answering.
class _StuckManager extends ConnectionManager {
  _StuckManager({required super.connector, required super.history, required super.connections});

  int shutdowns = 0;

  @override
  Future<void> shutdownAll() {
    shutdowns++;
    return Completer<void>().future;
  }
}

/// Records that the app asked the Ansible run to stop.
class _RecordingAnsible extends AnsibleSession {
  int shutdowns = 0;

  @override
  Future<void> shutdown() async => shutdowns++;
}

void main() {
  testWidgets('closing hides the window first and never waits long for servers', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('window_manager'), (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('window_manager'), null),
    );
    late _StuckManager manager;
    final ansible = _RecordingAnsible();
    final env = await pumpApp(
      tester,
      overrides: [
        connectionManagerProvider.overrideWith(
          (ref) => manager = _StuckManager(
            connector: ref.watch(sshConnectorProvider),
            history: ref.watch(historyRepositoryProvider),
            connections: ref.watch(connectionRepositoryProvider),
          ),
        ),
        ansibleSessionProvider.overrideWith(() => ansible),
      ],
    );

    AppExitResponse? answer;
    unawaited(tester.binding.handleRequestAppExit().then((r) => answer = r));
    await tester.pump();
    expect(calls, contains('hide'), reason: 'gone from the screen at once');
    expect(manager.shutdowns, 1);
    expect(ansible.shutdowns, 1, reason: 'a running playbook is stopped, not left orphaned');
    expect(answer, isNull);

    await tester.pump(const Duration(milliseconds: 650));
    expect(answer, AppExitResponse.exit, reason: 'quits even though the connections did not finish');
    await finish(tester, env);
  });
}
