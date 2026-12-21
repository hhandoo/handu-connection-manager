import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../protocols/check_support.dart';
import '../../../ssh/ssh_connection.dart';
import '../../../ssh/ssh_connector.dart' show ConnectCancellation, ConnectProgress;

/// A byte stream to a Telnet server, however it is reached.
abstract class TelnetLink {
  /// What the server sends. Listen once. Ends when the server closes the
  /// line; an error means the line was lost.
  Stream<Uint8List> get input;

  void add(List<int> bytes);

  /// Whether a line that ended was lost (network, SSH connection) rather
  /// than closed by the server. Asked once the input has ended.
  Future<bool> wasLost();

  Future<void> close();
}

/// How a Telnet backend reaches its server: directly, or through a saved
/// SSH connection.
abstract class TelnetRoute {
  /// Where the line goes, for messages: `switch.lan:23`.
  String get address;

  /// A notice for the terminal once connected, or null.
  String? get notice;

  /// Opens the line. Throws [AppException].
  Future<TelnetLink> open({ConnectProgress? onProgress, ConnectCancellation? cancel});

  /// Stops an [open] that is under way; it then throws a cancelled
  /// [AppException]. Safe to call at any time.
  void abort();
}

/// A TCP connection from this computer.
class DirectTelnetRoute implements TelnetRoute {
  DirectTelnetRoute(this.host, this.port, {this.timeout = const Duration(seconds: 10)});

  final String host;
  final int port;
  final Duration timeout;
  ConnectionTask<Socket>? _task;
  bool _aborted = false;

  @override
  String get address => hostPort(host, port);

  @override
  String? get notice => null;

  @override
  Future<TelnetLink> open({ConnectProgress? onProgress, ConnectCancellation? cancel}) async {
    if (_aborted) throw AppException(FailureKind.cancelled, 'Cancelled.');
    onProgress?.call('Connecting to $address…');
    Timer? timer;
    try {
      final task = _task = await Socket.startConnect(host, port);
      if (_aborted) task.cancel();
      timer = Timer(timeout, task.cancel);
      // Handed to _SocketLink, which closes it.
      // ignore: close_sinks
      final socket = await task.socket;
      timer.cancel();
      socket.setOption(SocketOption.tcpNoDelay, true);
      return _SocketLink(socket);
    } on Object catch (e) {
      if (_aborted) throw AppException(FailureKind.cancelled, 'Cancelled.');
      if (timer != null && !timer.isActive) {
        throw describeConnectFailure(TimeoutException('timed out'), host: host, port: port, timeout: timeout);
      }
      throw describeConnectFailure(e, host: host, port: port, timeout: timeout);
    } finally {
      timer?.cancel();
      _task = null;
    }
  }

  @override
  void abort() {
    _aborted = true;
    _task?.cancel();
  }
}

class _SocketLink implements TelnetLink {
  _SocketLink(this._socket);
  final Socket _socket;
  bool _lost = false;

  @override
  Stream<Uint8List> get input => _socket.handleError((Object e) {
    _lost = true;
    throw e;
  });

  @override
  Future<bool> wasLost() async => _lost;

  @override
  void add(List<int> bytes) {
    try {
      _socket.add(bytes);
    } on Object {
      // The socket is closing; its stream reports the end.
    }
  }

  @override
  Future<void> close() async => _socket.destroy();
}

/// A channel through a saved SSH connection (`direct-tcpip`, like
/// `ssh -L`): the SSH server opens the TCP connection to the device, so
/// only the hop from the SSH server to the device is unencrypted.
class SshTelnetRoute implements TelnetRoute {
  SshTelnetRoute({required this.host, required this.port, required this.viaName, required this.connect});

  final String host;
  final int port;

  /// The SSH connection's name, for messages.
  final String viaName;

  /// Connects (or reuses) the SSH connection.
  final Future<SshConnection> Function(ConnectProgress? onProgress, ConnectCancellation? cancel) connect;

  bool _aborted = false;

  @override
  String get address => hostPort(host, port);

  @override
  String get notice =>
      'Reached through the SSH connection "$viaName": only the hop from that server to $address is unencrypted.';

  @override
  Future<TelnetLink> open({ConnectProgress? onProgress, ConnectCancellation? cancel}) async {
    final conn = await connect(onProgress, cancel);
    conn.retain();
    try {
      if (_aborted) throw AppException(FailureKind.cancelled, 'Cancelled.');
      onProgress?.call('Opening $address through "$viaName"…');
      final channel = await conn.client.forwardLocal(host, port).timeout(const Duration(seconds: 15));
      if (_aborted) {
        channel.destroy();
        throw AppException(FailureKind.cancelled, 'Cancelled.');
      }
      return _ChannelLink(channel, conn);
    } on AppException {
      await conn.release();
      rethrow;
    } on Object catch (e) {
      await conn.release();
      throw AppException(
        FailureKind.network,
        'The SSH server "$viaName" could not open $address.',
        cause: e,
        hint: 'Check that the device answers from that server, and that the server allows TCP forwarding.',
      );
    }
  }

  @override
  void abort() => _aborted = true;
}

class _ChannelLink implements TelnetLink {
  _ChannelLink(this._channel, this._connection);
  final SSHForwardChannel _channel;
  final SshConnection _connection;
  bool _released = false;

  @override
  Stream<Uint8List> get input => _channel.stream;

  @override
  Future<bool> wasLost() async {
    // The channel ends a moment before the connection says it is gone.
    if (_connection.isConnected) {
      await _connection.closed.timeout(const Duration(milliseconds: 300), onTimeout: () => null);
    }
    return !_connection.isConnected && !_connection.closedByUser;
  }

  @override
  void add(List<int> bytes) {
    try {
      _channel.sink.add(bytes);
    } on Object {
      // Closing; the stream reports the end.
    }
  }

  @override
  Future<void> close() async {
    _channel.destroy();
    if (_released) return;
    _released = true;
    await _connection.release();
  }
}
