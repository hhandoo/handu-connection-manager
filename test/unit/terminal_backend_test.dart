import 'dart:async';

import 'package:dartssh2/dartssh2.dart' show SSHSession;
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ssh/connection_manager.dart';
import 'package:handu_link/features/ssh/session_setup_notice.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/backends/ssh_shell_backend.dart';
import 'package:handu_link/features/terminal/backends/terminal_backend.dart';
import 'package:handu_link/features/terminal/session_origin.dart';
import 'package:handu_link/features/terminal/workspace_model.dart';

import '../support/fake_terminal.dart';

/// Hands out connections when the test says so.
class _SlowManager extends Fake implements ConnectionManager {
  final pending = <Completer<SshConnection>>[];

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) {
    onProgress?.call('Authenticating…');
    final c = Completer<SshConnection>();
    pending.add(c);
    return c.future;
  }
}

class _Interaction extends Fake implements SshInteraction {}

/// A connection whose shell opens when the test says so.
class _SlowShellConnection extends FakeConnection {
  _SlowShellConnection(super.target);
  final shellReady = Completer<void>();

  @override
  Future<SSHSession> openShell({
    required int columns,
    required int rows,
    String term = 'xterm-256color',
    void Function(SessionSetupNotice notice)? onNotice,
  }) async {
    await shellReady.future;
    final shell = FakeShell(columns, rows);
    shells.add(shell);
    return shell;
  }
}

const _target = SshTarget(
  label: 'web',
  host: 'web.example.com',
  port: 2222,
  username: 'deploy',
  profileId: 'p1',
  startupCommand: 'tmux attach',
  terminalProfileId: 'dark',
);

void main() {
  group('pane layout JSON', () {
    test('an SSH pane is written as before, without a kind', () {
      const leaf = PaneLeaf('l', 's', profileId: 'p1');
      expect(leaf.toJson(), {'type': 'leaf', 'id': 'l', 'session': 's', 'profileId': 'p1'});
    });

    test('a pane without a kind, or with one this version does not know, reads as SSH', () {
      final old = PaneNode.fromJson({'type': 'leaf', 'id': 'l', 'session': 's', 'profileId': 'p1'})! as PaneLeaf;
      expect(old.kind, PaneKind.ssh);
      expect(old.profileId, 'p1');
      expect(old.endpointId, isNull);
      final future = PaneNode.fromJson({'type': 'leaf', 'id': 'l', 'session': 's', 'kind': 'hologram'})! as PaneLeaf;
      expect(future.kind, PaneKind.ssh);
      expect(future.profileId, isNull, reason: 'so the restore drops it');
    });

    test('an endpoint pane round-trips, inside a split', () {
      const tree = PaneSplit(
        'x',
        SplitAxis.vertical,
        PaneLeaf('a', 's1', profileId: 'p1'),
        PaneLeaf('b', 's2', kind: PaneKind.endpoint, endpointId: 'e1'),
        ratio: 0.4,
      );
      final back = PaneNode.fromJson(tree.toJson())! as PaneSplit;
      final second = back.second as PaneLeaf;
      expect(second.kind, PaneKind.endpoint);
      expect(second.endpointId, 'e1');
      expect(second.profileId, isNull);
      expect((back.first as PaneLeaf).kind, PaneKind.ssh);
      expect(back.ratio, 0.4);
    });

    test('ids of the wrong type are ignored', () {
      final leaf =
          PaneNode.fromJson({'type': 'leaf', 'id': 'l', 'session': 's', 'profileId': 3, 'endpointId': true})!
              as PaneLeaf;
      expect(leaf.profileId, isNull);
      expect(leaf.endpointId, isNull);
    });
  });

  group('session origins', () {
    test('an SSH origin describes the server as the status bar always did', () {
      const origin = SshOrigin(
        SshTarget(
          label: 'web',
          host: 'web.example.com',
          port: 2222,
          username: 'deploy',
          jumpChain: [SshTarget(label: 'j', host: 'bastion', username: 'u')],
        ),
      );
      expect(origin.label, 'web');
      expect(origin.address, 'deploy@web.example.com:2222');
      expect(origin.statusParts, ['deploy@web.example.com', 'port 2222', 'via bastion']);
      expect(origin.splitStrategy, SplitStrategy.shareConnection);
      expect(origin.encrypted, isTrue);
      expect(const SshOrigin(_target).startupCommand, 'tmux attach');
      expect(const SshOrigin(_target).terminalProfileId, 'dark');
      expect(const SshOrigin(_target).leaf('l', 's').toJson()['profileId'], 'p1');
      expect(const SshOrigin(SshTarget(label: 'a', host: 'h', username: 'u')).statusParts, ['u@h']);
    });

    test('Telnet splits into new lines; a serial port does not split', () {
      final at = DateTime(2026);
      final telnet = EndpointOrigin(
        Endpoint(id: 't', name: 'Switch', protocol: 'telnet', host: 'sw', createdAt: at, updatedAt: at),
      );
      expect(telnet.address, 'sw:23');
      expect(telnet.statusParts, ['Telnet', 'sw:23', 'Not encrypted']);
      expect(telnet.splitStrategy, SplitStrategy.newSession);
      expect(telnet.encrypted, isFalse);
      expect(telnet.startupCommand, isEmpty);
      final serial = EndpointOrigin(
        Endpoint(
          id: 's',
          name: 'Console',
          protocol: 'serial',
          host: 'COM3',
          options: const SerialEndpointOptions(baudRate: 115200).toJson(),
          createdAt: at,
          updatedAt: at,
        ),
      );
      expect(serial.address, 'COM3');
      expect(serial.statusParts, ['Serial', 'COM3', '115200 8N1']);
      expect(serial.splitStrategy, SplitStrategy.none);
      final leaf = serial.leaf('l', 'x');
      expect(leaf.kind, PaneKind.endpoint);
      expect(leaf.endpointId, 's');
    });
  });

  group('SSH shell backend', () {
    test('says it is encrypted and can split and browse files', () {
      final b = SshShellBackend(target: _target, manager: _SlowManager(), interaction: _Interaction());
      expect([b.encrypted, b.supportsSplit, b.supportsFiles], [true, true, true]);
    });

    test('closed while connecting: the connection that arrives later is closed, not kept', () async {
      final manager = _SlowManager();
      final b = SshShellBackend(target: _target, manager: manager, interaction: _Interaction());
      final progress = <String>[];
      final opening = b.open(size: () => (80, 24), onProgress: progress.add);
      await b.close();
      final conn = FakeConnection(_target);
      manager.pending.single.complete(conn);
      await opening;
      expect(progress, ['Authenticating…']);
      expect(conn.isConnected, isFalse);
      expect(conn.shells, isEmpty);
      expect(b.connection, isNull);
    });

    test('closed while the shell opens: the shell is closed and the share given back', () async {
      final conn = _SlowShellConnection(_target)..retain();
      final b = SshShellBackend(target: _target, manager: _SlowManager(), interaction: _Interaction(), reuse: conn);
      final opening = b.open(size: () => (100, 30));
      await Future<void>.delayed(Duration.zero);
      expect(b.connection, same(conn));
      expect(conn.users, 2);
      await b.close();
      expect(conn.users, 1, reason: 'the other user keeps it open');
      conn.shellReady.complete();
      await opening;
      expect(conn.shells.single.closed, isTrue);
      expect(conn.isConnected, isTrue);
    });

    test('the screen size is read once connected, so a resize while connecting counts', () async {
      final manager = _SlowManager();
      var size = (80, 24);
      final b = SshShellBackend(target: _target, manager: manager, interaction: _Interaction());
      final opening = b.open(size: () => size);
      size = (142, 46);
      final conn = FakeConnection(_target);
      manager.pending.single.complete(conn);
      await opening;
      expect((conn.shells.single.columns, conn.shells.single.rows), (142, 46));
      await b.close();
    });

    test('a reused connection that has dropped is not used', () async {
      final manager = _SlowManager();
      final dead = FakeConnection(_target)..drop();
      final b = SshShellBackend(target: _target, manager: manager, interaction: _Interaction(), reuse: dead);
      unawaited(b.open(size: () => (80, 24)));
      await Future<void>.delayed(Duration.zero);
      expect(manager.pending, hasLength(1));
      await b.close();
    });

    test('output is decoded, typing is sent, and the end says how it ended', () async {
      final conn = FakeConnection(_target);
      final b = SshShellBackend(target: _target, manager: _SlowManager(), interaction: _Interaction(), reuse: conn);
      b.write('lost');
      await b.open(size: () => (80, 24));
      final out = <String>[];
      final sub = b.output.listen(out.add);
      final shell = conn.shells.single;
      shell.printBytes([0xe2, 0x82]);
      shell.printBytes([0xac, 0x21]);
      b.write('ls\r');
      b.resize(120, 40, 0, 0);
      await Future<void>.delayed(Duration.zero);
      expect(out.join(), '€!');
      expect(shell.sent.toString(), 'ls\r');
      expect(shell.sizes, [(120, 40)]);
      shell.exit(2);
      final end = await b.done;
      expect(end, isA<Exited>().having((e) => e.detail, 'detail', 'exited with code 2'));
      expect(conn.users, 0);
      expect(b.connection, isNull);
      await sub.cancel();
    });

    test('a dropped connection ends the shell as lost, with the reason', () async {
      final conn = FakeConnection(_target);
      final b = SshShellBackend(target: _target, manager: _SlowManager(), interaction: _Interaction(), reuse: conn);
      await b.open(size: () => (80, 24));
      final sub = b.output.listen((_) {});
      conn.drop('Broken pipe.');
      final end = await b.done;
      expect(end, isA<Lost>().having((e) => e.failure.message, 'message', 'Broken pipe.'));
      expect(end, isA<Lost>().having((e) => e.failure.kind, 'kind', FailureKind.disconnected));
      await sub.cancel();
    });
  });

  test('an end by signal names the signal', () {
    expect(const Exited(signal: 'KILL').detail, 'killed by signal KILL');
    expect(const Exited().detail, 'exited with code 0');
  });
}
