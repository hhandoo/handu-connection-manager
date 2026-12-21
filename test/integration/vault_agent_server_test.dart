@TestOn('!windows')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/services/ssh_key_codec.dart';
import 'package:handu_link/features/ansible/vault_agent_server.dart';
import 'package:handu_link/features/ssh/ssh_agent_client.dart';
import 'package:path/path.dart' as p;

import '../support/ssh_agent_process.dart';
import '../support/test_sshd.dart';

Uint8List _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();
Uint8List _str(List<int> v) => Uint8List.fromList([..._u32(v.length), ...v]);

void main() {
  final skip = TestSshd.available ? null : 'OpenSSH not found';
  late TestSshd sshd;
  late Directory temp;
  late VaultAgentKey ed25519;
  late VaultAgentKey rsa;

  setUp(() async {
    if (skip != null) return;
    sshd = await TestSshd.start();
    temp = await Directory.systemTemp.createTemp('vault-agent-test-');
    ed25519 = VaultAgentKey(SshKeyCodec.decode(await sshd.createClientKey('ed')).first, comment: 'ed');
    rsa = VaultAgentKey(SshKeyCodec.decode(await sshd.createClientKey('rsa', type: 'rsa')).first, comment: 'rsa');
  });

  tearDown(() async {
    if (skip != null) return;
    await sshd.dispose();
    await temp.delete(recursive: true);
  });

  Future<ProcessResult> sshThrough(String socket, String keyName) async {
    final pub = p.join(sshd.dir.path, '$keyName.pub');
    return Process.run('ssh', [
      '-F',
      '/dev/null',
      '-o',
      'IdentityAgent=$socket',
      '-o',
      'IdentitiesOnly=yes',
      '-o',
      'IdentityFile=$pub',
      '-o',
      'BatchMode=yes',
      '-o',
      'StrictHostKeyChecking=accept-new',
      '-o',
      'UserKnownHostsFile=${p.join(temp.path, 'known_hosts')}',
      '-p',
      '${sshd.port}',
      '${sshd.user}@127.0.0.1',
      'echo signed-in',
    ]);
  }

  test('serves only its keys, on a private socket that is gone after close', () async {
    final agent = await VaultAgentServer.start([ed25519, rsa], parent: temp);
    final mode = (await Process.run('stat', ['-c', '%a', agent.directory.path])).stdout.toString().trim();
    expect(mode, '700');
    expect(FileSystemEntity.typeSync(agent.socketPath), FileSystemEntityType.unixDomainSock);
    final client = SshAgentClient(socketPath: agent.socketPath);
    final keys = await client.keys();
    expect(keys.map((k) => k.fingerprint), [ed25519.fingerprint, rsa.fingerprint]);
    await agent.close();
    expect(agent.directory.existsSync(), isFalse);
    await expectLater(client.keys(), throwsA(anything));
  }, skip: skip);

  test('OpenSSH signs in with an ed25519 and an RSA key served by it', () async {
    final agent = await VaultAgentServer.start([ed25519, rsa], parent: temp);
    for (final name in ['ed', 'rsa']) {
      final r = await sshThrough(agent.socketPath, name);
      expect(r.exitCode, 0, reason: '$name: ${r.stderr}');
      expect('${r.stdout}', contains('signed-in'));
    }
    expect(agent.signatures, 2);
    await agent.close();
  }, skip: skip);

  test('refuses SHA-1 RSA signatures and every request but list and sign', () async {
    final agent = await VaultAgentServer.start([rsa], parent: temp);
    final client = SshAgentClient(socketPath: agent.socketPath);
    final data = Uint8List.fromList([1, 2, 3]);
    Future<Uint8List> sign(int flags) =>
        client.forwardRaw(Uint8List.fromList([13, ..._str(rsa.publicBlob), ..._str(data), ..._u32(flags)]));
    expect((await sign(0))[0], 5);
    final sha512 = await sign(4);
    expect(sha512[0], 14);
    expect(String.fromCharCodes(sha512.sublist(9, 21)), 'rsa-sha2-512');
    expect((await sign(2))[0], 14);
    // An unknown key.
    expect(
      (await client.forwardRaw(Uint8List.fromList([13, ..._str(ed25519.publicBlob), ..._str(data), ..._u32(0)])))[0],
      5,
    );
    // Add identity (17), remove all (19), lock (22), extension (27).
    for (final type in [17, 19, 22, 27]) {
      expect((await client.forwardRaw(Uint8List.fromList([type])))[0], 5, reason: 'request $type');
    }
    await agent.close();
  }, skip: skip);

  test('passes the user\'s own agent through, limited to the allowed key', () async {
    if (!TestSshAgent.available) return;
    final own = await TestSshAgent.start();
    addTearDown(own.dispose);
    await own.add(p.join(sshd.dir.path, 'ed'));
    await own.add(p.join(sshd.dir.path, 'rsa'));
    final agent = await VaultAgentServer.start(
      const [],
      passThrough: AgentPassThrough(SshAgentClient(socketPath: own.socketPath), fingerprints: {ed25519.fingerprint}),
      parent: temp,
    );
    final listed = await SshAgentClient(socketPath: agent.socketPath).keys();
    expect(listed.map((k) => k.fingerprint), [ed25519.fingerprint]);
    expect((await sshThrough(agent.socketPath, 'ed')).exitCode, 0);
    // The other key of the user's agent is not reachable through it.
    expect((await sshThrough(agent.socketPath, 'rsa')).exitCode, isNot(0));
    await agent.close();
  }, skip: skip);

  test('refuses SHA-1 RSA signatures for a key of the user\'s own agent too', () async {
    if (!TestSshAgent.available) return;
    final own = await TestSshAgent.start();
    addTearDown(own.dispose);
    await own.add(p.join(sshd.dir.path, 'rsa'));
    final agent = await VaultAgentServer.start(
      const [],
      passThrough: AgentPassThrough(SshAgentClient(socketPath: own.socketPath), fingerprints: {rsa.fingerprint}),
      parent: temp,
    );
    final client = SshAgentClient(socketPath: agent.socketPath);
    expect((await client.keys()).map((k) => k.fingerprint), [rsa.fingerprint]);
    final data = Uint8List.fromList([1, 2, 3]);
    Future<Uint8List> sign(int flags) =>
        client.forwardRaw(Uint8List.fromList([13, ..._str(rsa.publicBlob), ..._str(data), ..._u32(flags)]));
    expect((await sign(0))[0], 5, reason: 'SHA-1 RSA is refused');
    expect((await sign(2))[0], 14);
    expect((await sign(4))[0], 14);
    expect(agent.signatures, 2);
    await agent.close();
  }, skip: skip);
}
