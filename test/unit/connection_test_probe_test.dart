import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/connection_profile.dart';
import 'package:handu_link/domain/entities/network_proxy.dart';
import 'package:handu_link/features/ssh/proxy_connector.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/ssh/ui/connection_test.dart';

import '../support/test_env.dart';

/// Records the proxied connection and refuses it, so the test ends there.
class _RecordingProxy implements ProxyConnector {
  final calls = <String>[];
  @override
  Future<SSHSocket> connect({
    required NetworkProxy proxy,
    required String host,
    required int port,
    required Duration timeout,
    String? password,
  }) async {
    calls.add('${proxy.id}>$host:$port');
    throw AppException(FailureKind.network, 'The proxy refused the connection.');
  }
}

void main() {
  final now = DateTime.utc(2026);
  final proxy = NetworkProxy(id: 'p1', name: 'Tor', host: '127.0.0.1', port: 9050, createdAt: now, updatedAt: now);
  const server = SshTarget(
    profileId: 'c1',
    label: 'web',
    host: 'web.internal',
    username: 'deploy',
    authMethod: AuthMethod.agent,
    agentKeyFingerprint: 'SHA256:abc',
  );

  test('the probe keeps the proxy and agent key, and drops the saved record', () {
    final target = server.copyWith(proxy: () => proxy);
    final probe = connectionTestProbe(target);
    expect(probe.proxy, same(proxy));
    expect(probe.firstHopProxy, same(proxy));
    expect(probe.agentKeyFingerprint, 'SHA256:abc');
    expect(probe.profileId, isNull);
    expect(probe.keepAlive, isNull);
  });

  test('a test of a server behind a proxy goes through the proxy, never direct', () async {
    final env = TestEnv();
    addTearDown(env.dispose);
    final proxied = _RecordingProxy();
    final direct = <String>[];
    final connector = SshConnector(
      vault: env.vault,
      verifier: env.verifier,
      history: env.history,
      keys: env.keys,
      proxyConnector: proxied,
      socketFactory: (h, p, t) async {
        direct.add('$h:$p');
        throw StateError('direct connection attempted');
      },
    );
    final probe = connectionTestProbe(server.copyWith(proxy: () => proxy));
    await expectLater(connector.connect(probe, ScriptedInteraction()), throwsA(isA<AppException>()));
    expect(proxied.calls, ['p1>web.internal:22']);
    expect(direct, isEmpty);
  });
}
