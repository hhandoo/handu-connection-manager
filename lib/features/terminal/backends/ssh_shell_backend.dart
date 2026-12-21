import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../../../core/errors/app_exception.dart';
import '../../ssh/connection_manager.dart';
import '../../ssh/ssh_connection.dart';
import '../../ssh/ssh_connector.dart' show ConnectCancellation, ConnectProgress;
import '../../ssh/ssh_interaction.dart';
import '../../ssh/ssh_target.dart';
import 'terminal_backend.dart';

/// A shell on an SSH server, on a connection of its own or on [reuse] (a
/// split pane or a second tab of the same server, so there is no second
/// login).
///
/// SSH stdout and stderr go through chunked UTF-8 decoders, so a character
/// split across packets is put back together. The PTY size follows the
/// view through `window-change` requests.
class SshShellBackend implements TerminalBackend {
  SshShellBackend({required this.target, required this._manager, required this._interaction, this._reuse});

  final SshTarget target;
  final ConnectionManager _manager;
  final SshInteraction _interaction;
  final SshConnection? _reuse;

  SshConnection? _connection;
  SSHSession? _shell;
  bool _closed = false;
  final _output = StreamController<String>();
  final _done = Completer<SessionEnd>();
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// The connection this shell holds a share of, from the moment it is
  /// retained until the shell ends or [close] lets go of it.
  SshConnection? get connection => _connection;

  @override
  bool get encrypted => true;
  @override
  bool get supportsSplit => true;
  @override
  bool get supportsFiles => true;

  @override
  Stream<String> get output => _output.stream;

  @override
  Future<SessionEnd> get done => _done.future;

  @override
  Future<void> open({
    required (int columns, int rows) Function() size,
    ConnectProgress? onProgress,
    ConnectCancellation? cancel,
    void Function(String message)? onNotice,
  }) async {
    final reuse = _reuse;
    final conn = reuse != null && reuse.isConnected
        ? reuse
        : await _manager.connect(target, _interaction, cancellation: cancel, onProgress: onProgress);
    if (_closed) {
      if (conn.users == 0) await conn.close();
      return;
    }
    conn.retain();
    _connection = conn;
    final (columns, rows) = size();
    final shell = await conn.openShell(
      columns: columns,
      rows: rows,
      onNotice: onNotice == null ? null : (notice) => onNotice(notice.message),
    );
    if (_closed) {
      // Closed while the shell was opening; close() released the connection.
      shell.close();
      return;
    }
    _shell = shell;
    _attach(shell, conn);
  }

  void _attach(SSHSession shell, SshConnection conn) {
    final decoder = const Utf8Decoder(allowMalformed: true);
    _subscriptions
      ..add(shell.stdout.cast<List<int>>().transform(decoder).listen(_output.add))
      ..add(shell.stderr.cast<List<int>>().transform(decoder).listen(_output.add));
    shell.done.then((_) => _ended(shell, conn), onError: (Object _) => _ended(shell, conn)).ignore();
  }

  Future<void> _ended(SSHSession shell, SshConnection conn) async {
    if (_shell != shell) return;
    _shell = null;
    await _cancelSubscriptions();
    if (!_output.isClosed) unawaited(_output.close());
    final connectionLost = !conn.isConnected && !conn.closedByUser;
    final exitCode = shell.exitCode;
    final signal = shell.exitSignal;
    _connection = null;
    unawaited(conn.release());
    if (connectionLost) {
      final failure =
          await conn.closed.timeout(const Duration(seconds: 1), onTimeout: () => null) ??
          AppException(FailureKind.disconnected, 'Connection lost.');
      _done.complete(Lost(failure));
    } else {
      _done.complete(Exited(code: exitCode, signal: signal?.signalName));
    }
  }

  @override
  void write(String data) {
    final shell = _shell;
    if (shell == null) return;
    shell.write(Uint8List.fromList(utf8.encode(data)));
  }

  @override
  void resize(int columns, int rows, int pixelWidth, int pixelHeight) =>
      _shell?.resizeTerminal(columns, rows, pixelWidth, pixelHeight);

  @override
  Future<void> close() async {
    _closed = true;
    final shell = _shell;
    _shell = null;
    await _cancelSubscriptions();
    shell?.close();
    final conn = _connection;
    _connection = null;
    if (conn != null) await conn.release();
    if (!_output.isClosed) unawaited(_output.close());
  }

  Future<void> _cancelSubscriptions() async {
    final subs = List.of(_subscriptions);
    _subscriptions.clear();
    for (final s in subs) {
      await s.cancel();
    }
  }
}
