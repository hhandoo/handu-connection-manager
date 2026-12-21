import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/connection_settings.dart';
import 'package:handu_link/features/ssh/forwarded_agent_handler.dart';
import 'package:handu_link/features/ssh/ssh_agent_client.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';

import '../support/fake_agent.dart';
import '../support/test_env.dart';

void main() {
  final key = FakeAgent.blob('ssh-ed25519', seed: 3);
  final securityKey = FakeAgent.blob('sk-ssh-ed25519@openssh.com', seed: 9);

  late FakeAgent agent;
  late ScriptedInteraction ui;
  setUp(() {
    agent = FakeAgent([(key, 'laptop key'), (securityKey, 'yubikey')]);
    ui = ScriptedInteraction();
  });

  ForwardedAgentHandler handler(AgentForwarding mode) => ForwardedAgentHandler(
    agent: SshAgentClient(transport: agent.transport),
    mode: mode,
    interaction: ui,
    server: 'web-1',
  );

  bool isFailure(Uint8List reply) => reply.length == 1 && reply[0] == 5;
  Uint8List extension(String name) =>
      (BytesBuilder()
            ..addByte(27)
            ..add(FakeAgent.str(utf8.encode(name))))
          .toBytes();

  test('the server can list keys and sign, but never change the agent', () async {
    final h = handler(AgentForwarding.on);
    expect((await h.handleRequest(Uint8List.fromList([11])))[0], 12);
    expect((await h.handleRequest(FakeAgent.signRequest(key)))[0], 14);
    expect((await h.handleRequest(extension('query'))).first, isNot(5));

    for (final refused in [
      Uint8List.fromList([17, 0, 0, 0, 0]), // ADD_IDENTITY
      Uint8List.fromList([18, 0, 0, 0, 0]), // REMOVE_IDENTITY
      Uint8List.fromList([19]), // REMOVE_ALL_IDENTITIES
      Uint8List.fromList([22, 0, 0, 0, 0]), // LOCK
      Uint8List.fromList([23, 0, 0, 0, 0]), // UNLOCK
      Uint8List.fromList([25, 0, 0, 0, 0]), // ADD_ID_CONSTRAINED
      extension('session-bind@openssh.com'),
      Uint8List(0),
      Uint8List.fromList([13, 0, 0]), // a truncated sign request
    ]) {
      expect(isFailure(await h.handleRequest(refused)), isTrue, reason: 'request ${refused.firstOrNull}');
    }
    // Nothing that changes the agent ever reached it.
    expect(agent.requests.map((r) => r[0]), [11, 13, 27]);
  });

  test('off forwards nothing', () async {
    final h = handler(AgentForwarding.off);
    expect(isFailure(await h.handleRequest(Uint8List.fromList([11]))), isTrue);
    expect(agent.requests, isEmpty);
  });

  test('ask: deny refuses, allow once asks again, allow for this connection does not', () async {
    final h = handler(AgentForwarding.ask);

    ui.agentUse = AgentUseDecision.deny;
    expect(isFailure(await h.handleRequest(FakeAgent.signRequest(key))), isTrue);
    expect(agent.requests.where((r) => r[0] == 13), isEmpty, reason: 'a denied request never reaches the agent');
    expect(ui.agentUseRequests.single.server, 'web-1');
    expect(ui.agentUseRequests.single.keyComment, 'laptop key');
    expect(ui.agentUseRequests.single.fingerprint, startsWith('SHA256:'));

    ui.agentUse = AgentUseDecision.allowOnce;
    expect((await h.handleRequest(FakeAgent.signRequest(key)))[0], 14);
    expect((await h.handleRequest(FakeAgent.signRequest(key)))[0], 14);
    expect(ui.agentUseRequests, hasLength(3));

    ui.agentUse = AgentUseDecision.allowForConnection;
    await h.handleRequest(FakeAgent.signRequest(key));
    ui.agentUse = AgentUseDecision.deny;
    expect((await h.handleRequest(FakeAgent.signRequest(key)))[0], 14);
    expect(ui.agentUseRequests, hasLength(4));

    // Listing keys is never asked about.
    await h.handleRequest(Uint8List.fromList([11]));
    expect(ui.agentUseRequests, hasLength(4));

    // A new connection starts with nothing allowed.
    expect(isFailure(await handler(AgentForwarding.ask).handleRequest(FakeAgent.signRequest(key))), isTrue);
  });

  test('a security key shows the touch notice for as long as the agent waits', () async {
    final h = handler(AgentForwarding.on);
    expect((await h.handleRequest(FakeAgent.signRequest(securityKey)))[0], 14);
    expect(ui.securityKeyRequests.single.keyComment, 'yubikey');
    expect(ui.securityKeyRequests.single.server, 'web-1');
    expect(ui.securityKeyDismissals, 1);

    agent.refuseSigning = true;
    expect(isFailure(await h.handleRequest(FakeAgent.signRequest(securityKey))), isTrue);
    expect(ui.securityKeyDismissals, 2, reason: 'taken away on failure too');

    await h.handleRequest(FakeAgent.signRequest(key));
    expect(ui.securityKeyRequests, hasLength(2), reason: 'an ordinary key needs no touch');
  });

  test('an agent that fails gives the server a failure, not an error', () async {
    final h = ForwardedAgentHandler(
      agent: SshAgentClient(transport: (_) async => throw StateError('gone')),
      mode: AgentForwarding.on,
      interaction: ui,
      server: 'web-1',
    );
    expect(isFailure(await h.handleRequest(Uint8List.fromList([11]))), isTrue);
  });

  test('each forwarded signature is reported by fingerprint, allowed or not', () async {
    final seen = <(String, bool)>[];
    final h = ForwardedAgentHandler(
      agent: SshAgentClient(transport: agent.transport),
      mode: AgentForwarding.ask,
      interaction: ui,
      server: 'web-1',
      onSignature: (fp, {required allowed}) => seen.add((fp, allowed)),
    );
    ui.agentUse = AgentUseDecision.deny;
    await h.handleRequest(FakeAgent.signRequest(key));
    ui.agentUse = AgentUseDecision.allowOnce;
    await h.handleRequest(FakeAgent.signRequest(key));
    await h.handleRequest(Uint8List.fromList([11]));
    expect(seen, hasLength(2));
    expect(seen.first.$1, startsWith('SHA256:'));
    expect(seen.map((e) => e.$2), [false, true]);
  });
}
