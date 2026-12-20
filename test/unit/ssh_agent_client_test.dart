import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/features/ssh/ssh_agent_client.dart';
import 'package:path/path.dart' as p;

void main() {
  // On Windows the agent is a named pipe.
  final skip = Platform.isWindows ? 'Unix sockets' : null;

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('agent-'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Plain words and a way forward, never Dart's own exception text.
  final explained = isA<AppException>()
      .having((e) => e.kind, 'kind', FailureKind.authentication)
      .having((e) => e.message, 'message', startsWith('Could not talk to the SSH agent'))
      .having(
        (e) => e.message,
        'message',
        allOf(isNot(contains('Exception')), isNot(contains('Bad state')), isNot(contains('OS Error'))),
      )
      .having((e) => e.hint, 'hint', allOf(isNotNull, contains('ssh-add')));

  test('an agent socket that is not there is explained', () async {
    final client = SshAgentClient(socketPath: p.join(dir.path, 'missing.sock'));
    await expectLater(client.identities(), throwsA(explained));
  }, skip: skip);

  test('an agent that hangs up without answering is explained', () async {
    final path = p.join(dir.path, 'agent.sock');
    final server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
    addTearDown(server.close);
    // Reads the request, then closes: the client sees an empty reply.
    server.listen((s) => s.listen((_) => s.destroy()));
    await expectLater(SshAgentClient(socketPath: path).identities(), throwsA(explained));
  }, skip: skip);
}
