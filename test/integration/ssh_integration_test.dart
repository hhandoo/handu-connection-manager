@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/data/database/app_database.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/known_hosts.dart';
import 'package:handu_link/features/port_forwarding/forwarding_service.dart';
import 'package:handu_link/features/sftp/remote_fs.dart';
import 'package:handu_link/features/sftp/transfer_queue.dart';
import 'package:handu_link/features/ssh/ssh_agent_client.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/terminal_session.dart';

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// End-to-end tests against a real, disposable OpenSSH server running as
/// the current user. Skipped when sshd is not available (see
/// DEVELOPMENT.md for how to provide one without root).
void main() {
  if (!TestSshd.available) {
    test(
      'integration tests',
      () {},
      skip: 'OpenSSH server binaries not found (set SSHD_ROOT or run tool/setup_test_sshd.sh)',
    );
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late String keyId;
  late String encryptedKeyId;

  setUpAll(() async {
    sshd = await TestSshd.start();
  });

  tearDownAll(() async {
    await sshd.dispose();
  });

  setUp(() async {
    env = TestEnv();
    final pem = await sshd.createClientKey('client_${DateTime.now().microsecondsSinceEpoch}');
    keyId = (await env.vault.importKey(label: 'test key', privatePem: pem)).id;
    final encPem = await sshd.createClientKey(
      'enc_${DateTime.now().microsecondsSinceEpoch}',
      passphrase: 'correct horse',
    );
    encryptedKeyId = (await env.vault.importKey(label: 'encrypted key', privatePem: encPem)).id;
  });

  tearDown(() async {
    await env.dispose();
  });

  Future<void> saveProfile(String id, {AuthMethod auth = AuthMethod.publicKey}) {
    final now = DateTime.now();
    return env.connections.upsert(
      ConnectionProfile(
        id: id,
        name: 'Local sshd',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: auth,
        keyId: auth == AuthMethod.publicKey ? keyId : null,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  SshTarget target({
    AuthMethod auth = AuthMethod.publicKey,
    String? key,
    String? user,
    int? port,
    String? profileId,
    Duration timeout = const Duration(seconds: 10),
  }) => SshTarget(
    profileId: profileId,
    label: 'test',
    host: '127.0.0.1',
    port: port ?? sshd.port,
    username: user ?? sshd.user,
    authMethod: auth,
    keyId: auth == AuthMethod.publicKey ? (key ?? keyId) : null,
    connectTimeout: timeout,
    keepAlive: null,
  );

  test('public key authentication succeeds and records trust + history', () async {
    await saveProfile('p');
    final ui = ScriptedInteraction();
    final conn = await env.connector.connect(target(profileId: 'p'), ui);
    expect(conn.isConnected, isTrue);
    expect(ui.hostKeyRequests, hasLength(1));
    expect(ui.hostKeyRequests.single.status, HostKeyStatus.unknown);
    expect(ui.hostKeyRequests.single.fingerprint, await sshd.hostFingerprint());

    final out = await conn.run('echo hello-from-server ✓');
    expect(out.trim(), 'hello-from-server ✓');

    final known = await env.knownHosts.getAll();
    expect(known, hasLength(1));
    expect(known.single.hostPattern, '[127.0.0.1]:${sshd.port}');
    expect(known.single.keyType, 'ssh-ed25519');

    await conn.close();
    final hist = await env.history.watchRecent().first;
    expect(hist.first.outcome, SessionOutcome.connected);

    // Second connection: trusted, no prompt.
    final ui2 = ScriptedInteraction(hostKey: HostKeyDecision.reject);
    final conn2 = await env.connector.connect(target(), ui2);
    expect(ui2.hostKeyRequests, isEmpty);
    await conn2.close();
  });

  test('unknown host key rejected by the user aborts the connection', () async {
    final ui = ScriptedInteraction(hostKey: HostKeyDecision.reject);
    await expectLater(
      env.connector.connect(target(), ui),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.hostKeyRejected)),
    );
    expect(await env.knownHosts.getAll(), isEmpty);
  });

  test('accept once connects without persisting the key', () async {
    final conn = await env.connector.connect(target(), ScriptedInteraction(hostKey: HostKeyDecision.acceptOnce));
    await conn.close();
    expect(await env.knownHosts.getAll(), isEmpty);
  });

  test('strict policy rejects unknown hosts without prompting', () async {
    env.policy = HostKeyPolicy.strict;
    final ui = ScriptedInteraction();
    await expectLater(env.connector.connect(target(), ui), throwsA(isA<AppException>()));
    expect(ui.hostKeyRequests, isEmpty);
  });

  test('changed host key is detected and never trusted silently', () async {
    final first = await env.connector.connect(target(), ScriptedInteraction());
    await first.close();
    await sshd.rotateHostKey();
    {
      final ui = ScriptedInteraction(hostKey: HostKeyDecision.reject);
      await expectLater(
        env.connector.connect(target(), ui),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.hostKeyChanged)),
      );
      expect(ui.hostKeyRequests.single.status, HostKeyStatus.changed);
      expect(ui.hostKeyRequests.single.previous, isNotEmpty);

      // Explicitly replacing the key works and updates the store.
      final ui2 = ScriptedInteraction(hostKey: HostKeyDecision.trust);
      final conn = await env.connector.connect(target(), ui2);
      await conn.close();
      final known = await env.knownHosts.getAll();
      expect(known, hasLength(1));
      expect(known.single.fingerprint, await sshd.hostFingerprint());
    }
  });

  test('wrong password is rejected after the retry limit', () async {
    // Password auth cannot succeed against an unprivileged sshd (it cannot
    // read the shadow file), which makes it a reliable "wrong password".
    await saveProfile('p', auth: AuthMethod.password);
    final ui = ScriptedInteraction(passwords: ['wrong-1', 'wrong-2', 'wrong-3']);
    await expectLater(
      env.connector.connect(target(auth: AuthMethod.password, profileId: 'p'), ui),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
    );
    expect(ui.passwordRequests, 3);
    final hist = await env.history.watchRecent().first;
    expect(hist.first.outcome, SessionOutcome.failed);
    for (final secret in ['wrong-1', 'wrong-2', 'wrong-3']) {
      expect(hist.first.errorMessage, isNot(contains(secret)));
      expect(env.secrets.debugValues.values, isNot(contains(secret)), reason: 'rejected passwords are never saved');
    }
  });

  test('a password rejected three times is not kept for the next attempt', () async {
    await saveProfile('p', auth: AuthMethod.password);
    final t = target(auth: AuthMethod.password, profileId: 'p');
    await expectLater(
      env.connector.connect(t, ScriptedInteraction(passwords: ['wrong-1', 'wrong-2', 'wrong-3'])),
      throwsA(isA<AppException>()),
    );
    expect(await env.vault.sessionPassword(t.cacheKey), isNull);
    expect(env.session.debugValues.values, isNot(contains('wrong-3')));

    // The next attempt asks instead of sending the rejected one again.
    final next = ScriptedInteraction(passwords: [null]);
    await expectLater(env.connector.connect(t, next), throwsA(isA<AppException>()));
    expect(next.passwordRequests, 1);
  });

  test('a history write failure does not hide the result of the connection', () async {
    // No such profile: the foreign key rejects the history row.
    final conn = await env.connector.connect(target(profileId: 'deleted'), ScriptedInteraction());
    expect(conn.isConnected, isTrue);
    await conn.close();
  });

  test('server closing before the handshake is a network error, not a credential error', () async {
    final rude = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    rude.listen((s) => s.destroy());
    try {
      await expectLater(
        env.connector.connect(target(port: rude.port), ScriptedInteraction()),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.network)),
      );
    } finally {
      await rude.close();
    }
  });

  test('cancelling the password prompt fails with authentication error, not a crash', () async {
    final ui = ScriptedInteraction(passwords: [null]);
    await expectLater(env.connector.connect(target(auth: AuthMethod.password), ui), throwsA(isA<AppException>()));
  });

  test('encrypted key: correct passphrase works and is not stored unless asked', () async {
    final ui = ScriptedInteraction(passphrases: ['correct horse']);
    final conn = await env.connector.connect(target(key: encryptedKeyId), ui);
    expect(conn.isConnected, isTrue);
    expect(ui.passphraseRequests, 1);
    await conn.close();
    final key = await env.keys.getById(encryptedKeyId);
    expect(key!.passphraseRef, isNull);
  });

  test('encrypted key: wrong passphrase fails with a passphrase error', () async {
    final ui = ScriptedInteraction(passphrases: ['nope', 'nope', 'nope', 'nope']);
    await expectLater(
      env.connector.connect(target(key: encryptedKeyId), ui),
      throwsA(
        isA<AppException>().having(
          (e) => e.kind,
          'kind',
          isIn([FailureKind.keyPassphrase, FailureKind.authentication]),
        ),
      ),
    );
    expect(ui.passphraseRequests, greaterThanOrEqualTo(1));
  });

  test('unauthorized key is rejected', () async {
    final pem = await sshd.createClientKey('stranger_${DateTime.now().microsecondsSinceEpoch}', authorize: false);
    final stranger = await env.vault.importKey(label: 'stranger', privatePem: pem);
    await expectLater(
      env.connector.connect(target(key: stranger.id), ScriptedInteraction()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
    );
  });

  test('connection timeout against a server that never answers', () async {
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final held = <Socket>[];
    silent.listen(held.add);
    try {
      final sw = Stopwatch()..start();
      await expectLater(
        env.connector.connect(target(port: silent.port, timeout: const Duration(seconds: 2)), ScriptedInteraction()),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)),
      );
      expect(sw.elapsed, lessThan(const Duration(seconds: 8)));
    } finally {
      for (final s in held) {
        s.destroy();
      }
      await silent.close();
    }
  });

  test('connection refused is reported as a network error', () async {
    final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = s.port;
    await s.close();
    await expectLater(
      env.connector.connect(target(port: port), ScriptedInteraction()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.network)),
    );
  });

  test('server-side disconnect closes the connection and is detected', () async {
    final conn = await env.connector.connect(target(), ScriptedInteraction());
    // Kill this connection's sshd-session process from inside the session.
    unawaited(conn.run(r'kill -TERM $PPID').catchError((Object _) => ''));
    final result = await conn.closed.timeout(const Duration(seconds: 10));
    expect(conn.isConnected, isFalse);
    expect(conn.closedByUser, isFalse);
    expect(result, isA<AppException>());
  });

  test('interactive shell: PTY size, resize, UTF-8 and exit detection', () async {
    final conn = await env.connector.connect(target(), ScriptedInteraction());
    final shell = await conn.openShell(columns: 100, rows: 30);
    final out = StringBuffer();
    final sub = shell.stdout.cast<List<int>>().transform(utf8.decoder).listen(out.write);
    Future<void> waitFor(String text) async {
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (!out.toString().contains(text)) {
        if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for "$text". Output:\n$out');
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    shell.write(
      Uint8List.fromList(
        utf8.encode(
          r'stty size; echo MARK$((1+0))'
          '\n',
        ),
      ),
    );
    await waitFor('MARK1\r\n');
    expect(out.toString(), contains('30 100'));

    shell.resizeTerminal(132, 43);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    shell.write(
      Uint8List.fromList(
        utf8.encode(
          r'stty size; echo MARK$((2+0))'
          '\n',
        ),
      ),
    );
    await waitFor('MARK2\r\n');
    expect(out.toString(), contains('43 132'));

    shell.write(
      Uint8List.fromList(
        utf8.encode(
          r"printf 'ünïcødé ✓ 漢字\n'; echo MARK$((3+0))"
          '\n',
        ),
      ),
    );
    await waitFor('MARK3\r\n');
    expect(out.toString(), contains('ünïcødé ✓ 漢字'));

    shell.write(Uint8List.fromList(utf8.encode('exit 7\n')));
    await shell.done.timeout(const Duration(seconds: 10));
    expect(shell.exitCode, 7);
    await sub.cancel();
    await conn.close();
  });

  test('multiple sessions share one connection; connection closes with the last user', () async {
    final ui = ScriptedInteraction();
    final t = target();
    final a = TerminalSession(id: 'a', target: t, manager: env.manager, interaction: ui);
    await a.start();
    expect(a.status, TerminalStatus.connected, reason: a.statusMessage);
    final b = TerminalSession(id: 'b', target: t, manager: env.manager, interaction: ui);
    await b.start(reuse: a.connection);
    expect(b.status, TerminalStatus.connected);
    expect(b.connection, same(a.connection));
    expect(env.manager.active, hasLength(1));
    expect(ui.hostKeyRequests, hasLength(1));

    final conn = a.connection!;
    await a.close();
    expect(conn.isConnected, isTrue, reason: 'b still uses it');
    await b.close();
    await conn.closed.timeout(const Duration(seconds: 5));
    expect(conn.isConnected, isFalse);
    a.dispose();
    b.dispose();
  });

  test('touch keys: a held Ctrl applies to one typed letter', () async {
    final session = TerminalSession(
      id: 'touch',
      target: target(),
      manager: env.manager,
      interaction: ScriptedInteraction(),
    );
    await session.start();
    String screen() => session.terminal.buffer.getText();
    session.sendText('PS1="ready> "; clear\n');
    await _waitFor(() => screen().trimRight().endsWith('ready>'));
    session.sendText('sleep 60\n');
    await _waitFor(() => screen().contains('sleep 60'));
    session.stickyCtrl.value = true;
    session.terminal.textInput('c');
    expect(session.stickyCtrl.value, isFalse, reason: 'released after one key');
    await _waitFor(() => screen().contains('^C') && screen().trimRight().endsWith('ready>'));
    session.terminal.textInput('echo c\$((1+1))');
    session.terminal.textInput('\r');
    await _waitFor(() => screen().contains('c2'));
    await session.close();
    session.dispose();
  });

  test('jump host: the target is reached through the first connection', () async {
    final jump = target();
    final viaJump = SshTarget(
      label: 'inner',
      host: 'localhost',
      port: sshd.port,
      username: sshd.user,
      authMethod: AuthMethod.publicKey,
      keyId: keyId,
      keepAlive: null,
      jumpChain: [jump],
    );
    final ui = ScriptedInteraction();
    final conn = await env.connector.connect(viaJump, ui);
    expect((await conn.run('echo through-jump')).trim(), 'through-jump');
    expect(ui.hostKeyRequests.map((r) => r.host), ['127.0.0.1', 'localhost'], reason: 'each hop is verified');
    await conn.close();
  });

  test('a connection opened before a profile was edited is not reused for its new address', () async {
    final other = await TestSshd.start();
    addTearDown(other.dispose);
    final otherKeyId = (await env.vault.importKey(
      label: 'other server',
      privatePem: await other.createClientKey('other_${DateTime.now().microsecondsSinceEpoch}'),
    )).id;
    await saveProfile('p');
    final ui = ScriptedInteraction();
    SshTarget profile(TestSshd server, {String? key, List<SshTarget> jumps = const []}) => SshTarget(
      profileId: 'p',
      label: 'web',
      host: '127.0.0.1',
      port: server.port,
      username: server.user,
      authMethod: AuthMethod.publicKey,
      keyId: key ?? (server == sshd ? keyId : otherKeyId),
      keepAlive: null,
      jumpChain: jumps,
    );

    final old = await env.manager.shared(profile(sshd), ui);
    // The profile now names another server: SFTP, forwards and server
    // administration must reach that one, not the old one.
    final moved = await env.manager.shared(profile(other), ui);
    expect(moved, isNot(same(old)));
    expect(moved.target.port, other.port);
    expect(env.manager.active, hasLength(2));
    expect(await env.manager.shared(profile(other), ui), same(moved), reason: 'still shared');

    // The same server with another key is the same place.
    final sameServer = await sshd.createClientKey('same_${DateTime.now().microsecondsSinceEpoch}');
    final sameServerKeyId = (await env.vault.importKey(label: 'same', privatePem: sameServer)).id;
    expect(await env.manager.shared(profile(sshd, key: sameServerKeyId), ui), same(old));

    // A different jump host is a different route.
    final viaJump = await env.manager.shared(profile(other, jumps: [target()]), ui);
    expect(viaJump, isNot(same(moved)));
    expect(viaJump.target.jumpChain, hasLength(1));

    // Attempts still under way are shared only by callers going to the same place.
    await env.manager.disconnectAll();
    final both = await Future.wait([env.manager.shared(profile(sshd), ui), env.manager.shared(profile(other), ui)]);
    expect(both.map((c) => c.target.port), [sshd.port, other.port]);
    await env.manager.disconnectAll();
  });

  test('ssh-agent authentication (no private key in the app)', () async {
    final name = 'agent_${DateTime.now().microsecondsSinceEpoch}';
    await sshd.createClientKey(name);
    final socket = p.join(sshd.dir.path, 'agent.sock');
    final agent = await Process.start('ssh-agent', ['-D', '-a', socket]);
    try {
      await _waitFor(() => FileSystemEntity.typeSync(socket) != FileSystemEntityType.notFound);
      final add = await Process.run('ssh-add', [p.join(sshd.dir.path, name)], environment: {'SSH_AUTH_SOCK': socket});
      expect(add.exitCode, 0, reason: '${add.stderr}');
      final connector = SshConnector(
        vault: env.vault,
        verifier: env.verifier,
        history: env.history,
        keys: env.keys,
        agent: SshAgentClient(socketPath: socket),
      );
      final conn = await connector.connect(target(auth: AuthMethod.agent), ScriptedInteraction());
      expect(conn.isConnected, isTrue);
      await conn.close();
    } finally {
      agent.kill();
      await agent.exitCode;
    }
  });

  group('full-screen programs', () {
    // command, text expected on screen, keys that quit, uses the alternate screen
    for (final (program, command, expected, quit, alt) in [
      ('less', 'seq 1 500 | less', '\n20', 'q', true),
      ('top', 'top', 'PID', 'q', false),
      ('nano', 'nano /dev/null', '^X', '\x18', true),
      ('vi', 'vi /dev/null', '/dev/null', ':q!\r', true),
      ('tmux', 'tmux -L swtest -f /dev/null new "top"', 'PID', 'q', true),
      ('htop', 'htop', 'PID', 'q', true),
    ]) {
      final missing = Process.runSync('sh', ['-c', 'command -v $program']).exitCode != 0;
      test(program, () async {
        final session = TerminalSession(
          id: program,
          target: target(),
          manager: env.manager,
          interaction: ScriptedInteraction(),
        );
        session.terminal.resize(90, 28);
        await session.start();
        String screen() => session.terminal.buffer.getText();
        session.sendText('PS1="ready> "; clear\n');
        await _waitFor(() => screen().trimRight().endsWith('ready>'));

        session.sendText('$command\n');
        await _waitFor(() => session.terminal.isUsingAltBuffer == alt && screen().contains(expected));
        // Programs redraw for the new size after SIGWINCH.
        session.terminal.resize(70, 20);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(session.terminal.isUsingAltBuffer, alt);
        session.sendText(quit);
        await _waitFor(() => !session.terminal.isUsingAltBuffer && screen().trimRight().endsWith('ready>'));
        session.sendText('stty size; echo back\$((1+1))\n');
        await _waitFor(() => screen().contains('back2'));
        expect(screen(), contains('20 70'));
        await session.close();
        session.dispose();
      }, skip: missing ? '$program is not installed' : null);
    }
  });

  test('SFTP: upload, list, stat, rename, chmod, download, delete (files and folders)', () async {
    final conn = await env.connector.connect(target(), ScriptedInteraction());
    conn.retain();
    final local = await Directory.systemTemp.createTemp('sw-sftp-');
    final remoteBase = p.join(sshd.dir.path, 'remote-${DateTime.now().microsecondsSinceEpoch}');
    try {
      final fs = RemoteFs(await conn.sftp());
      await fs.mkdirs('$remoteBase/sub');

      // A 3 MiB file with varied content plus a small folder tree.
      final big = File(p.join(local.path, 'big.bin'));
      await big.writeAsBytes(List<int>.generate(3 * 1024 * 1024 + 17, (i) => (i * 31 + 7) & 0xFF));
      final tree = Directory(p.join(local.path, 'tree'))..createSync();
      File(p.join(tree.path, 'a.txt')).writeAsStringSync('alpha');
      Directory(p.join(tree.path, 'nested')).createSync();
      File(p.join(tree.path, 'nested', 'b.txt')).writeAsStringSync('beta ✓');

      final queue = TransferQueue();
      final up1 = queue.enqueue(
        direction: TransferDirection.upload,
        localPath: big.path,
        remotePath: '$remoteBase/big.bin',
        isDirectory: false,
        connection: conn,
      );
      final up2 = queue.enqueue(
        direction: TransferDirection.upload,
        localPath: tree.path,
        remotePath: '$remoteBase/tree',
        isDirectory: true,
        connection: conn,
      );
      await _waitFor(() => !up1.isActive && !up2.isActive);
      expect(up1.status, TransferStatus.completed, reason: up1.error);
      expect(up2.status, TransferStatus.completed, reason: up2.error);
      expect(up1.transferredBytes, await big.length());

      expect(await File('$remoteBase/big.bin').readAsBytes(), await big.readAsBytes());
      expect(File('$remoteBase/tree/nested/b.txt').readAsStringSync(), 'beta ✓');

      final listing = await fs.list(remoteBase);
      expect(listing.map((e) => e.name), containsAll(['big.bin', 'tree', 'sub']));
      expect(listing.first.isDirectory, isTrue, reason: 'folders first');

      await fs.rename('$remoteBase/big.bin', '$remoteBase/renamed.bin');
      await fs.chmod('$remoteBase/renamed.bin', int.parse('600', radix: 8));
      final st = await fs.statOrNull('$remoteBase/renamed.bin');
      expect(st!.mode!.value & 0x1FF, int.parse('600', radix: 8));

      final downDir = Directory(p.join(local.path, 'down'))..createSync();
      final d1 = queue.enqueue(
        direction: TransferDirection.download,
        localPath: p.join(downDir.path, 'renamed.bin'),
        remotePath: '$remoteBase/renamed.bin',
        isDirectory: false,
        connection: conn,
      );
      final d2 = queue.enqueue(
        direction: TransferDirection.download,
        localPath: p.join(downDir.path, 'tree'),
        remotePath: '$remoteBase/tree',
        isDirectory: true,
        connection: conn,
      );
      await _waitFor(() => !d1.isActive && !d2.isActive);
      expect(d1.status, TransferStatus.completed, reason: d1.error);
      expect(d2.status, TransferStatus.completed, reason: d2.error);
      expect(await File(p.join(downDir.path, 'renamed.bin')).readAsBytes(), await big.readAsBytes());
      expect(File(p.join(downDir.path, 'tree', 'nested', 'b.txt')).readAsStringSync(), 'beta ✓');
      expect(downDir.listSync().where((e) => e.path.endsWith('.part')), isEmpty);

      final treeEntry = (await fs.list(remoteBase)).firstWhere((e) => e.name == 'tree');
      await fs.delete(treeEntry);
      expect(await fs.statOrNull('$remoteBase/tree'), isNull);
    } finally {
      await local.delete(recursive: true);
      await conn.release();
    }
  });

  test('SFTP: cancelling a transfer stops it and leaves no partial file', () async {
    final conn = await env.connector.connect(target(), ScriptedInteraction());
    conn.retain();
    final local = await Directory.systemTemp.createTemp('sw-sftp-');
    try {
      final remote = p.join(sshd.dir.path, 'cancel-${DateTime.now().microsecondsSinceEpoch}.bin');
      await File(remote).writeAsBytes(List<int>.filled(64 * 1024 * 1024, 1));
      final queue = TransferQueue();
      final dest = p.join(local.path, 'out.bin');
      final task = queue.enqueue(
        direction: TransferDirection.download,
        localPath: dest,
        remotePath: remote,
        isDirectory: false,
        connection: conn,
      );
      await _waitFor(() => task.transferredBytes > 0 || !task.isActive);
      await queue.cancel(task);
      await _waitFor(() => !task.isActive);
      expect(task.status, anyOf(TransferStatus.cancelled, TransferStatus.completed));
      if (task.status == TransferStatus.cancelled) {
        expect(File(dest).existsSync(), isFalse);
        expect(File('$dest.part').existsSync(), isFalse);
      }
    } finally {
      await local.delete(recursive: true);
      await conn.release();
    }
  });

  test('local port forwarding carries data and stops with the connection', () async {
    // An echo server stands in for a remote service (reached via the server).
    final echo = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    echo.listen((s) => s.listen(s.add, onDone: s.destroy));
    final conn = await env.connector.connect(target(), ScriptedInteraction());
    final service = ForwardingService();
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final localPort = free.port;
    await free.close();
    final rule = PortForwardRule(
      id: 'r1',
      connectionId: 'c1',
      type: ForwardType.local,
      bindPort: localPort,
      targetHost: '127.0.0.1',
      targetPort: echo.port,
      createdAt: DateTime.now(),
    );
    try {
      await service.start(rule, conn);
      expect(service.statusOf('r1')!.status, ForwardStatus.active);

      // A second rule on the same port is refused before binding.
      await expectLater(
        service.start(
          PortForwardRule(
            id: 'r2',
            connectionId: 'c1',
            type: ForwardType.local,
            bindPort: localPort,
            targetHost: '127.0.0.1',
            targetPort: 1,
            createdAt: DateTime.now(),
          ),
          conn,
        ),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.portInUse)),
      );

      final client = await Socket.connect('127.0.0.1', localPort);
      final received = BytesBuilder();
      final done = Completer<void>();
      client.listen((d) {
        received.add(d);
        if (received.length >= 11) done.complete();
      });
      client.add(utf8.encode('ping-tunnel'));
      await done.future.timeout(const Duration(seconds: 10));
      expect(utf8.decode(received.takeBytes()), 'ping-tunnel');
      client.destroy();

      // Closing the SSH connection tears the forward down.
      await conn.close();
      await _waitFor(() => service.statusOf('r1')?.status != ForwardStatus.active);
      expect(await ForwardingService.isLocalPortFree('127.0.0.1', localPort), isTrue);
    } finally {
      await service.stopAll();
      await echo.close();
      await conn.close();
    }
  });

  test('dynamic SOCKS5 forwarding reaches a target through the server', () async {
    final echo = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    echo.listen((s) => s.listen(s.add, onDone: s.destroy));
    final conn = await env.connector.connect(target(), ScriptedInteraction());
    final service = ForwardingService();
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = free.port;
    await free.close();
    try {
      await service.start(
        PortForwardRule(
          id: 'd',
          connectionId: 'c',
          type: ForwardType.dynamic,
          bindPort: port,
          createdAt: DateTime.now(),
        ),
        conn,
      );
      final s = await Socket.connect('127.0.0.1', port);
      final incoming = StreamIterator(s);
      Future<List<int>> read(int n) async {
        final buf = <int>[];
        while (buf.length < n) {
          if (!await incoming.moveNext().timeout(const Duration(seconds: 10))) break;
          buf.addAll(incoming.current);
        }
        return buf;
      }

      s.add([5, 1, 0]); // SOCKS5, one method: no auth
      expect(await read(2), [5, 0]);
      s.add([5, 1, 0, 1, 127, 0, 0, 1, echo.port >> 8, echo.port & 0xFF]); // CONNECT 127.0.0.1:port
      final reply = await read(10);
      expect(reply[1], 0, reason: 'SOCKS reply code');
      s.add(utf8.encode('via-socks'));
      expect(utf8.decode(await read(9)), 'via-socks');
      s.destroy();
    } finally {
      await service.stopAll();
      await conn.close();
      await echo.close();
    }
  });

  test('remote port forwarding exposes a local service on the server', () async {
    final echo = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    echo.listen((s) => s.listen(s.add, onDone: s.destroy));
    final conn = await env.connector.connect(target(), ScriptedInteraction());
    final service = ForwardingService();
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final remotePort = free.port;
    await free.close();
    try {
      await service.start(
        PortForwardRule(
          id: 'rr',
          connectionId: 'c',
          type: ForwardType.remote,
          bindHost: '127.0.0.1',
          bindPort: remotePort,
          targetHost: '127.0.0.1',
          targetPort: echo.port,
          createdAt: DateTime.now(),
        ),
        conn,
      );
      // The "server" is this machine, so its listener is reachable here.
      final s = await Socket.connect('127.0.0.1', remotePort);
      final got = Completer<String>();
      s.listen((d) {
        if (!got.isCompleted) got.complete(utf8.decode(d));
      });
      s.add(utf8.encode('reverse'));
      expect(await got.future.timeout(const Duration(seconds: 10)), 'reverse');
      s.destroy();
    } finally {
      await service.stopAll();
      await conn.close();
      await echo.close();
    }
  });

  test('quitting the app waits for no server, even one that stopped answering', () async {
    final link = await _FreezableLink.start(sshd.port);
    addTearDown(link.close);
    final conn = await env.connector.connect(target(port: link.port), ScriptedInteraction());
    // In use, as in a session (dartssh2 leaves the start of SFTP unawaited,
    // so ending a connection the moment SFTP opens fails that request).
    await (await conn.sftp()).absolute('.');
    // The server is still there, but nothing gets through any more (sleep,
    // a dropped VPN): closing SFTP politely would wait for its answer.
    link.frozen = true;
    final took = Stopwatch()..start();
    await conn.shutdown().timeout(const Duration(seconds: 2));
    expect(took.elapsedMilliseconds, lessThan(500));
    expect(await conn.closed.timeout(const Duration(seconds: 2)), isNull, reason: 'closed by the app, not lost');
    expect(conn.isConnected, isFalse);
  });

  test('quitting the app tells a server that answers that the connection is ending', () async {
    final link = await _FreezableLink.start(sshd.port);
    addTearDown(link.close);
    final conn = await env.manager.connect(target(port: link.port), ScriptedInteraction());
    await (await conn.sftp()).absolute('.');
    await env.manager.shutdownAll().timeout(const Duration(seconds: 2));
    // The server sees the client's goodbye and ends its side.
    await link.serverClosed.timeout(const Duration(seconds: 5));
    expect(conn.isConnected, isFalse);
  });

  test('persistence across restart: profiles, keys and trusted hosts survive', () async {
    final dbDir = await Directory.systemTemp.createTemp('sw-db-');
    final file = File(p.join(dbDir.path, 'test.sqlite'));
    try {
      final first = TestEnv(db: AppDatabase(NativeDatabase(file)));
      final pem = await sshd.createClientKey('persist_${DateTime.now().microsecondsSinceEpoch}');
      final key = await first.vault.importKey(label: 'persist', privatePem: pem);
      final now = DateTime.now();
      await first.connections.upsert(
        ConnectionProfile(
          id: 'p1',
          name: 'Local sshd',
          host: '127.0.0.1',
          port: sshd.port,
          username: sshd.user,
          authMethod: AuthMethod.publicKey,
          keyId: key.id,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final conn = await first.connector.connect(target(key: key.id).withoutProfile(), ScriptedInteraction());
      await conn.close();
      final secrets = first.secrets.debugValues;
      await first.dispose();

      // "Restart": new database connection on the same file, same keychain.
      final second = TestEnv(db: AppDatabase(NativeDatabase(file)));
      for (final e in secrets.entries) {
        await second.secrets.write(e.key, e.value);
      }
      final profile = await second.connections.getById('p1');
      expect(profile, isNotNull);
      expect((await second.keys.getAll()).map((k) => k.id), contains(key.id));
      final ui = ScriptedInteraction(hostKey: HostKeyDecision.reject);
      final conn2 = await second.connector.connect(target(key: key.id), ui);
      expect(ui.hostKeyRequests, isEmpty, reason: 'host key trusted in the previous run');
      await conn2.close();
      await second.dispose();
    } finally {
      await dbDir.delete(recursive: true);
    }
  });
}

Future<void> _waitFor(bool Function() condition, {Duration timeout = const Duration(seconds: 30)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) throw TimeoutException('condition not met');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// A TCP relay to the test server that can stop passing data either way, as
/// a dead network would, while both sockets stay open.
class _FreezableLink {
  _FreezableLink._(this._server, this._target);

  final ServerSocket _server;
  final int _target;
  final _sockets = <Socket>[];
  final _serverClosed = Completer<void>();
  bool frozen = false;

  int get port => _server.port;

  /// Completes when the SSH server closes its side.
  Future<void> get serverClosed => _serverClosed.future;

  static Future<_FreezableLink> start(int target) async {
    final link = _FreezableLink._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), target);
    link._server.listen(link._relay);
    return link;
  }

  Future<void> _relay(Socket client) async {
    final upstream = await Socket.connect(InternetAddress.loopbackIPv4, _target);
    _sockets.addAll([client, upstream]);
    client.listen(
      (data) => frozen ? null : upstream.add(data),
      onDone: () => frozen ? null : upstream.close(),
      onError: (Object _) {},
    );
    upstream.listen(
      (data) => frozen ? null : client.add(data),
      onDone: () {
        if (!_serverClosed.isCompleted) _serverClosed.complete();
        client.destroy();
      },
      onError: (Object _) {},
    );
  }

  Future<void> close() async {
    for (final s in _sockets) {
      s.destroy();
    }
    await _server.close();
  }
}
