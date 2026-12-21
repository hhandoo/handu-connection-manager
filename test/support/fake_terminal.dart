import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/features/ssh/session_setup_notice.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/backends/terminal_backend.dart';

/// A remote shell that keeps what the terminal sends it and prints what the
/// test tells it to.
class FakeShell extends Fake implements SSHSession {
  FakeShell(this.columns, this.rows);

  final int columns;
  final int rows;
  final sent = StringBuffer();
  final sizes = <(int, int)>[];
  final _stdout = StreamController<Uint8List>();
  final _done = Completer<void>();
  int? _exitCode;
  SSHSessionExitSignal? _signal;
  bool closed = false;

  /// Output from the server, as raw bytes so a test can split a character.
  void print(String text) => _stdout.add(Uint8List.fromList(utf8.encode(text)));
  void printBytes(List<int> bytes) => _stdout.add(Uint8List.fromList(bytes));

  /// The remote program ends.
  void exit(int code) {
    _exitCode = code;
    _finish();
  }

  void _finish() {
    if (!_done.isCompleted) _done.complete();
    unawaited(_stdout.close());
  }

  @override
  Stream<Uint8List> get stdout => _stdout.stream;
  @override
  Stream<Uint8List> get stderr => const Stream.empty();
  @override
  Future<void> get done => _done.future;
  @override
  int? get exitCode => _exitCode;
  @override
  SSHSessionExitSignal? get exitSignal => _signal;
  @override
  void write(Uint8List data) => sent.write(utf8.decode(data));
  @override
  void resizeTerminal(int width, int height, [int pixelWidth = 0, int pixelHeight = 0]) => sizes.add((width, height));
  @override
  void close() {
    closed = true;
    _finish();
  }
}

/// A live connection whose shells are [FakeShell]s.
class FakeConnection extends Fake implements SshConnection {
  FakeConnection(this.target, {this.id = 'conn'});

  @override
  final String id;
  @override
  final SshTarget target;
  @override
  final DateTime connectedAt = DateTime.now();
  final shells = <FakeShell>[];
  final _closed = Completer<AppException?>();
  var _users = 0;
  var _connected = true;
  var _byUser = false;

  String get sent => shells.map((s) => s.sent).join();

  /// The network goes away: every shell ends and the connection reports
  /// [failure].
  void drop([String message = 'The server stopped answering.']) {
    _connected = false;
    if (!_closed.isCompleted) _closed.complete(AppException(FailureKind.disconnected, message));
    for (final s in shells) {
      s._finish();
    }
  }

  @override
  String? get historyId => null;
  @override
  bool get isConnected => _connected;
  @override
  bool get closedByUser => _byUser;
  @override
  int get users => _users;
  @override
  void retain() => _users++;
  @override
  Future<void> release() async {
    _users--;
    if (_users <= 0) await close();
  }

  @override
  Future<void> close() async {
    if (!_connected) return;
    _byUser = true;
    _connected = false;
    for (final s in shells) {
      s._finish();
    }
    if (!_closed.isCompleted) _closed.complete(null);
  }

  @override
  Future<void> shutdown() => close();
  @override
  Future<AppException?> get closed => _closed.future;
  @override
  Duration? get latency => null;
  @override
  Stream<Duration?> get latencyChanges => const Stream.empty();
  @override
  Future<SSHSession> openShell({
    required int columns,
    required int rows,
    String term = 'xterm-256color',
    void Function(SessionSetupNotice notice)? onNotice,
  }) async {
    final shell = FakeShell(columns, rows);
    shells.add(shell);
    return shell;
  }
}

/// Connects at once to a new [FakeConnection] for every call, or never
/// finishes while [hold] is set.
class FakeConnector extends Fake implements SshConnector {
  final connections = <FakeConnection>[];
  bool hold = false;

  FakeConnection get last => connections.last;

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) async {
    if (hold) return Completer<SshConnection>().future;
    final c = FakeConnection(target, id: 'conn-${connections.length + 1}');
    connections.add(c);
    return c;
  }
}

/// A Telnet- or serial-like backend the test drives: what it prints, when
/// it ends, and what the terminal sent it.
class FakeBackend implements TerminalBackend {
  FakeBackend({this.encrypted = false, this.supportsSplit = true, this.failWith});

  @override
  final bool encrypted;
  @override
  final bool supportsSplit;
  @override
  bool get supportsFiles => false;

  /// Thrown by [open] when set.
  final AppException? failWith;

  final sent = StringBuffer();
  final sizes = <(int, int)>[];
  final _output = StreamController<String>();
  final _done = Completer<SessionEnd>();
  bool opened = false;
  bool closed = false;
  (int, int)? openedWith;

  void print(String text) => _output.add(text);

  void end(SessionEnd end) {
    unawaited(_output.close());
    if (!_done.isCompleted) _done.complete(end);
  }

  @override
  Future<void> open({
    required (int columns, int rows) Function() size,
    ConnectProgress? onProgress,
    ConnectCancellation? cancel,
    void Function(String message)? onNotice,
  }) async {
    if (failWith != null) throw failWith!;
    openedWith = size();
    onNotice?.call('The line is not encrypted.');
    opened = true;
  }

  @override
  Stream<String> get output => _output.stream;
  @override
  Future<SessionEnd> get done => _done.future;
  @override
  void write(String data) {
    if (opened && !closed) sent.write(data);
  }

  @override
  void resize(int columns, int rows, int pixelWidth, int pixelHeight) => sizes.add((columns, rows));

  @override
  Future<void> close() async {
    closed = true;
    if (!_output.isClosed) unawaited(_output.close());
  }
}
