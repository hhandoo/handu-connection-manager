import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:logging/logging.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import 'session_setup_notice.dart';
import 'ssh_target.dart';

final _log = Logger('ssh.connection');

enum SshConnectionState { connected, disconnected }

/// A live, authenticated SSH connection (plus any jump-host connections it
/// tunnels through). Many terminals, one SFTP client and port forwards can
/// share it; each user calls [retain]/[release].
///
/// Closing the connection closes every channel on it, which is how forwards
/// and SFTP are cleaned up automatically when the server goes away.
class SshConnection {
  SshConnection({
    required this.id,
    required this.target,
    required this.client,
    required this.jumpClients,
    required this.handshakeLatency,
    this.historyId,
    Stream<SessionSetupNotice>? notices,
    this.setupNotices = const [],
    this._environment,
  }) : notices = notices ?? const Stream.empty() {
    client.done.then((_) => _onClosed(null), onError: (Object e) => _onClosed(e));
    _pingTimer = Timer.periodic(const Duration(seconds: 15), (_) => _measureLatency());
    unawaited(_measureLatency());
  }

  final String id;
  final SshTarget target;
  final SSHClient client;
  final List<SSHClient> jumpClients;
  final Duration handshakeLatency;
  final String? historyId;
  final DateTime connectedAt = DateTime.now();

  /// Session options the server refused (environment variables, agent
  /// forwarding, a terminal) while a shell was being set up. Only a
  /// connection with session options reports them.
  final Stream<SessionSetupNotice> notices;

  /// Known before any shell opened (agent forwarding asked for, but no
  /// agent here); every shell reports them.
  final List<SessionSetupNotice> setupNotices;

  /// Reads the target's environment variables, secret values included, when
  /// a shell opens. Null when the target sets none.
  final Future<Map<String, String>> Function()? _environment;

  final _stateController = StreamController<SshConnectionState>.broadcast();
  final _latencyController = StreamController<Duration?>.broadcast();
  final _closed = Completer<AppException?>();
  Timer? _pingTimer;
  Duration? _latency;
  SshConnectionState _state = SshConnectionState.connected;
  Future<SftpClient>? _sftp;
  int _users = 0;
  bool _closing = false;

  SshConnectionState get state => _state;
  Stream<SshConnectionState> get states => _stateController.stream;
  bool get isConnected => _state == SshConnectionState.connected;

  /// Round-trip time of the last keep-alive request.
  Duration? get latency => _latency;
  Stream<Duration?> get latencyChanges => _latencyController.stream;

  /// Completes when the connection ends; the value is the error, or null
  /// for a deliberate disconnect.
  Future<AppException?> get closed => _closed.future;

  /// Whether the connection ended because the user asked it to.
  bool get closedByUser => _closing;

  int get users => _users;
  void retain() => _users++;

  /// Drops one user; closes the connection when nobody uses it any more.
  Future<void> release() async {
    _users = (_users - 1).clamp(0, 1 << 30);
    if (_users == 0) await close();
  }

  /// Opens an interactive shell. The target's environment variables are
  /// sent with it (and only with shells: never with the app's own
  /// commands). [onNotice] hears what the server refused while the shell
  /// was being set up.
  Future<SSHSession> openShell({
    required int columns,
    required int rows,
    String term = 'xterm-256color',
    void Function(SessionSetupNotice notice)? onNotice,
  }) async {
    _ensureOpen();
    setupNotices.forEach(onNotice ?? (_) {});
    final subscription = onNotice == null ? null : notices.listen(onNotice);
    try {
      final environment = await _environment?.call();
      return await client.shell(
        pty: SSHPtyConfig(type: term, width: columns, height: rows),
        environment: environment == null || environment.isEmpty ? null : environment,
      );
    } on AppException {
      rethrow;
    } on Object catch (e) {
      throw AppException.from(e, action: 'Opening a shell');
    } finally {
      await subscription?.cancel();
    }
  }

  /// One SFTP subsystem channel per connection, created lazily and shared.
  Future<SftpClient> sftp() {
    _ensureOpen();
    return _sftp ??= client.sftp().catchError((Object e) {
      _sftp = null;
      throw AppException.from(e, action: 'Starting SFTP');
    });
  }

  /// Runs a short non-interactive command and returns its stdout.
  Future<String> run(String command) async {
    _ensureOpen();
    final out = await client.run(command, stderr: false);
    return utf8.decode(out, allowMalformed: true);
  }

  void _ensureOpen() {
    if (!isConnected) {
      throw AppException(FailureKind.disconnected, 'The connection to ${target.label} is closed.');
    }
  }

  Future<void> _measureLatency() async {
    if (!isConnected) return;
    final sw = Stopwatch()..start();
    try {
      await client.ping().timeout(const Duration(seconds: 10));
      _latency = sw.elapsed;
    } on Object {
      _latency = null;
    }
    if (!_latencyController.isClosed) _latencyController.add(_latency);
  }

  Future<void> close() async {
    if (_closing || !isConnected) return;
    _closing = true;
    _log.event('Disconnecting', {'connectionId': id, 'host': target.host});
    try {
      // Opening and closing SFTP together get two seconds.
      await _sftp?.then((s) => s.close()).timeout(const Duration(seconds: 2));
    } on Object {
      // The connection is going away regardless.
    }
    unawaited(client.close());
    for (final j in jumpClients.reversed) {
      unawaited(j.close());
    }
  }

  /// Ends the connection when the app quits: tells the server it is going
  /// (SSH_MSG_DISCONNECT) and closes the socket, without waiting for any
  /// answer. SFTP and the other channels end with the connection.
  Future<void> shutdown() async {
    if (_closing || !isConnected) return;
    _closing = true;
    _log.event('Disconnecting', {'connectionId': id, 'host': target.host});
    // This connection first: it may run through the jump hosts.
    for (final c in [client, ...jumpClients.reversed]) {
      try {
        await c.disconnect();
      } on Object {
        // Going away regardless.
      }
    }
  }

  void _onClosed(Object? error) {
    if (_state == SshConnectionState.disconnected) return;
    _state = SshConnectionState.disconnected;
    _pingTimer?.cancel();
    for (final j in jumpClients.reversed) {
      unawaited(j.close());
    }
    final failure = _closing
        ? null
        : error == null
        ? AppException(FailureKind.disconnected, 'The server closed the connection.')
        : AppException.from(error);
    if (failure != null) {
      _log.warn('Connection lost', error: failure.message, context: {'connectionId': id, 'host': target.host});
    }
    _stateController.add(_state);
    if (!_closed.isCompleted) _closed.complete(failure);
    _stateController.close();
    _latencyController.close();
  }
}
