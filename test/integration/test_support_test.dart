// Self-tests for the helpers in test/support, so a failing feature test
// points at the feature and not at its tools.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/platform/external_tool.dart';
import 'package:handu_link/core/platform/local_process.dart';
import 'package:handu_link/features/ssh/ssh_agent_client.dart';
import 'package:path/path.dart' as p;

import '../support/fake_agent.dart';
import '../support/fake_cli.dart';
import '../support/fake_telnet_server.dart';
import '../support/proxy_relays.dart';
import '../support/pty_pair.dart';
import '../support/ssh_agent_process.dart';
import '../support/ssh_certs.dart';
import '../support/test_sshd.dart';

/// A TCP echo server standing in for a destination.
Future<ServerSocket> echoServer() async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((s) => s.listen(s.add, onDone: s.destroy));
  return server;
}

/// Reads from [socket] until [want] bytes arrived.
Future<List<int>> readSome(Stream<List<int>> socket, int want) async {
  final got = <int>[];
  await for (final chunk in socket) {
    got.addAll(chunk);
    if (got.length >= want) break;
  }
  return got;
}

void main() {
  group('SOCKS5 relay', () {
    late ServerSocket echo;
    setUp(() async => echo = await echoServer());
    tearDown(() => echo.close());

    test('connects by address and by name, and pipes both ways', () async {
      final proxy = await TestSocks5Proxy.start();
      addTearDown(proxy.close);
      for (final (atyp, addr) in [
        (1, [127, 0, 0, 1]),
        (3, [9, ...utf8.encode('localhost')]),
      ]) {
        final s = await Socket.connect(proxy.host, proxy.port);
        final replies = StreamIterator(s);
        s.add([5, 1, 0]);
        await replies.moveNext();
        expect(replies.current, [5, 0]);
        s.add([5, 1, 0, atyp, ...addr, echo.port >> 8, echo.port & 0xff]);
        await replies.moveNext();
        expect(replies.current.take(2), [5, 0]);
        s.add(utf8.encode('ping'));
        final back = <int>[];
        while (back.length < 4 && await replies.moveNext()) {
          back.addAll(replies.current);
        }
        expect(utf8.decode(back), 'ping');
        s.destroy();
      }
      expect(proxy.requests.map((r) => (r.host, r.port, r.byName)), [
        ('127.0.0.1', echo.port, false),
        ('localhost', echo.port, true),
      ]);
    });

    test('checks the login', () async {
      final proxy = await TestSocks5Proxy.start(username: 'u', password: 'pw');
      addTearDown(proxy.close);
      Future<List<int>> login(String pass) async {
        final s = await Socket.connect(proxy.host, proxy.port);
        s.add([5, 1, 2, 1, 1, ...utf8.encode('u'), pass.length, ...utf8.encode(pass)]);
        final got = await readSome(s, 4);
        s.destroy();
        return got;
      }

      expect(await login('pw'), [5, 2, 1, 0]);
      expect(await login('no'), [5, 2, 1, 1]);
    });
  });

  group('HTTP CONNECT relay', () {
    late ServerSocket echo;
    setUp(() async => echo = await echoServer());
    tearDown(() => echo.close());

    test('connects, records headers, and asks for a login when set', () async {
      final proxy = await TestHttpConnectProxy.start(username: 'u', password: 'pw');
      addTearDown(proxy.close);
      final denied = await Socket.connect(proxy.host, proxy.port);
      denied.write('CONNECT 127.0.0.1:${echo.port} HTTP/1.1\r\nHost: 127.0.0.1:${echo.port}\r\n\r\n');
      expect(utf8.decode(await readSome(denied, 12)), startsWith('HTTP/1.1 407'));
      denied.destroy();

      final s = await Socket.connect(proxy.host, proxy.port);
      final auth = base64.encode(utf8.encode('u:pw'));
      // The first bytes after the header travel with it.
      s.write('CONNECT 127.0.0.1:${echo.port} HTTP/1.1\r\nProxy-Authorization: Basic $auth\r\n\r\nhello');
      final reply = utf8.decode(await readSome(s, 'HTTP/1.1 200 Connection established\r\n\r\nhello'.length));
      expect(reply, 'HTTP/1.1 200 Connection established\r\n\r\nhello');
      s.destroy();
      expect(proxy.requests.last.username, 'u');
      expect(proxy.requests.last.headers['proxy-authorization'], 'Basic $auth');
    });
  });

  group('fake Telnet server', () {
    test('negotiates, prompts and echoes', () async {
      final server = await FakeTelnetServer.start();
      addTearDown(server.close);
      final s = await Socket.connect(InternetAddress.loopbackIPv4, server.port);
      final received = <int>[];
      final sub = s.listen(received.addAll);
      addTearDown(sub.cancel);
      Future<void> waitFor(String text) async {
        for (var i = 0; i < 100 && !latin1.decode(received).contains(text); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(latin1.decode(received), contains(text));
      }

      await waitFor('login: ');
      expect(received.take(3), [Telnet.iac, Telnet.doo, Telnet.terminalType]);
      s.add([Telnet.iac, Telnet.will, Telnet.terminalType, Telnet.iac, Telnet.will, Telnet.naws]);
      s.add([Telnet.iac, Telnet.sb, Telnet.naws, 0, 120, 0, 40, Telnet.iac, Telnet.se]);
      s.add([Telnet.iac, Telnet.sb, Telnet.terminalType, 0, ...ascii.encode('XTERM'), Telnet.iac, Telnet.se]);
      s.write('alice\r\n');
      await waitFor('Password: ');
      s.write('secret\r\n');
      await waitFor('\$ ');
      s.write('echo hello there\r\n');
      await waitFor('hello there');
      expect(server.user, 'alice');
      expect(server.password, 'secret');
      expect(server.windowSizes, [(120, 40)]);
      expect(server.terminalTypes, ['XTERM']);
      expect(server.negotiations, containsAll([(Telnet.will, Telnet.terminalType), (Telnet.will, Telnet.naws)]));
      s.destroy();
    });
  });

  group('pty pair', () {
    test('bytes pass both ways unchanged in raw mode', () async {
      final pair = PtyPair.open();
      addTearDown(pair.close);
      expect(pair.devicePath, startsWith('/dev/pts/'));
      final device = await File(pair.devicePath).open(mode: FileMode.writeOnly);
      addTearDown(device.close);
      await device.writeFrom([1, 2, 3, 10, 13, 255]);
      expect(await pair.read(min: 6), [1, 2, 3, 10, 13, 255]);
      pair.write([0x41, 10]);
      final reader = await File(pair.devicePath).open();
      addTearDown(reader.close);
      expect(await reader.read(2), [0x41, 10]);
    });
  }, skip: !PtyPair.available);

  group('fake cloud CLIs', () {
    test('record their calls and print the fixtures, through LocalProcessRunner', () async {
      final cli = await FakeCli.create();
      addTearDown(cli.dispose);
      final aws = await cli.install(
        'aws',
        responses: {
          'ec2 describe-instances': FakeCliResponse(fixture: FakeCli.fixture('aws_ec2_describe_instances.json')),
          'sts get-caller-identity': const FakeCliResponse(stderr: 'Token has expired\n', exitCode: 255),
        },
      );
      final env = ExternalToolLocator(environment: {'PATH': '/usr/bin:/bin'}).environmentFor(ExternalTool.aws);
      final runner = LocalProcessRunner();
      final ok = await runner.run(aws, [
        'ec2',
        'describe-instances',
        '--output',
        'json',
        r'--query=$(id)',
      ], environment: env);
      expect(ok.ok, isTrue);
      final json = jsonDecode(ok.stdout) as Map<String, Object?>;
      expect((json['Reservations']! as List).length, 1);
      final failed = await runner.run(aws, ['sts', 'get-caller-identity'], environment: env);
      expect(failed.exitCode, 255);
      expect(failed.stderr, contains('expired'));
      final unknown = await runner.run(aws, ['s3', 'ls'], environment: env);
      expect(unknown.exitCode, 2);
      expect(cli.calls('aws'), [
        ['ec2', 'describe-instances', '--output', 'json', r'--query=$(id)'],
        ['sts', 'get-caller-identity'],
        ['s3', 'ls'],
      ]);
      expect(cli.lastEnvironment('aws')['AWS_PAGER'], '');
      expect(cli.lastEnvironment('aws')['DO_NOT_TRACK'], '1');
    });

    test('ansible-playbook keeps a copy of its inventory', () async {
      final cli = await FakeCli.create();
      addTearDown(cli.dispose);
      final playbook = await cli.install(
        'ansible-playbook',
        fallback: FakeCliResponse(fixture: FakeCli.fixture('ansible_playbook_recap.txt')),
        captureFileAfter: '-i',
      );
      final inventory = File(p.join(cli.dir.path, 'inv.json'))..writeAsStringSync('{"all":{"hosts":{}}}');
      final r = await LocalProcessRunner().run(playbook, ['-i', inventory.path, '--check', 'site.yml']);
      inventory.deleteSync();
      expect(r.stdout, contains('PLAY RECAP'));
      expect(File(cli.capturedFile('ansible-playbook')).readAsStringSync(), '{"all":{"hosts":{}}}');
    });

    test('every fixture is valid JSON', () {
      for (final f in Directory(p.join('test', 'fixtures', 'cloud')).listSync().whereType<File>()) {
        if (f.path.endsWith('.json')) expect(() => jsonDecode(f.readAsStringSync()), returnsNormally, reason: f.path);
      }
    });
  }, skip: !FakeCli.available);

  group('fake agent', () {
    test('lists a security key after a delay', () async {
      final agent = FakeAgent([(FakeAgent.securityKeyBlob(), 'yubikey')])..delay = const Duration(milliseconds: 100);
      final watch = Stopwatch()..start();
      final keys = await SshAgentClient(transport: agent.transport).keys();
      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(90));
      expect(keys.single.type, 'sk-ssh-ed25519@openssh.com');
      expect(keys.single.isSecurityKey, isTrue);
      expect(keys.single.comment, 'yubikey');
    });
  });

  group('ssh-agent launcher', () {
    test('starts a private agent and adds keys to it', () async {
      final agent = await TestSshAgent.start();
      addTearDown(agent.dispose);
      final certs = await CertFixtures.create();
      addTearDown(certs.dispose);
      await certs.key('user');
      expect(await agent.list(), isEmpty);
      await agent.add(certs.path('user'));
      expect(await agent.list(), hasLength(1));
      final keys = await SshAgentClient(socketPath: agent.socketPath).keys();
      expect(keys.single.fingerprint, await certs.fingerprint('user'));
    });
  }, skip: !TestSshAgent.available);

  group('CA and certificates', () {
    test('ssh-keygen -s signs a user certificate', () async {
      final certs = await CertFixtures.create();
      addTearDown(certs.dispose);
      await certs.key('ca');
      await certs.key('user');
      final line = await certs.sign('user', ca: 'ca', principals: ['alice']);
      expect(line, startsWith('ssh-ed25519-cert-v01@openssh.com '));
    });
  }, skip: !CertFixtures.available);

  group('test sshd', () {
    test('extraConfig lines reach sshd_config', () async {
      final sshd = await TestSshd.start(extraConfig: ['Banner none', 'AllowAgentForwarding no']);
      addTearDown(sshd.dispose);
      final config = File(p.join(sshd.dir.path, 'sshd_config')).readAsStringSync();
      expect(config, contains('AllowAgentForwarding no'));
    });
  }, skip: !TestSshd.available);
}
