@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';

import '../support/test_env.dart';

/// Successful password login needs a server that can check passwords, i.e.
/// one running as root. CI starts one for a throwaway account; locally, set
/// the variables to point at a disposable server.
void main() {
  final e = Platform.environment;
  final host = e['SSH_TEST_HOST'];
  final password = e['SSH_TEST_PASSWORD'];
  final skip = host == null || password == null ? 'Set SSH_TEST_HOST, _PORT, _USER and _PASSWORD to run' : null;

  SshTarget target(String? credentialId) => SshTarget(
    label: 'password server',
    host: host!,
    port: int.parse(e['SSH_TEST_PORT'] ?? '22'),
    username: e['SSH_TEST_USER'] ?? 'sshtest',
    authMethod: AuthMethod.password,
    credentialId: credentialId,
    keepAlive: null,
  );

  late TestEnv env;
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  test('saved password logs in without a prompt', () async {
    final cred = await env.vault.savePassword(label: 'ci', password: password);
    final ui = ScriptedInteraction();
    final conn = await env.connector.connect(target(cred.id), ui);
    expect(ui.passwordRequests, 0);
    expect((await conn.run('whoami')).trim(), e['SSH_TEST_USER'] ?? 'sshtest');
    await conn.close();
  }, skip: skip);

  test('a typed password works after a wrong one', () async {
    final ui = ScriptedInteraction(passwords: ['definitely wrong', password]);
    final conn = await env.connector.connect(target(null), ui);
    expect(ui.passwordRequests, 2);
    await conn.close();
  }, skip: skip);

  test('wrong passwords are an authentication failure', () async {
    final ui = ScriptedInteraction(passwords: ['a', 'b', 'c']);
    await expectLater(
      env.connector.connect(target(null), ui),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
    );
  }, skip: skip);
}
