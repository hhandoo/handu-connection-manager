import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../domain/entities/activity_event.dart';
import '../../domain/entities/port_forward_rule.dart';
import '../activity/activity_recorder.dart';
import '../ssh/ssh_connection.dart';

final _log = Logger('forwarding');

enum ForwardStatus { stopped, starting, active, failed }

class ActiveForward {
  ActiveForward(this.rule);
  final PortForwardRule rule;
  ForwardStatus status = ForwardStatus.starting;
  String? error;
  SshConnection? connection;
  int openConnections = 0;
  int totalConnections = 0;
  int bytesIn = 0;
  int bytesOut = 0;

  /// Actual bound port (differs from the rule when 0 was requested).
  int? boundPort;

  Future<void> Function()? _stop;
}

/// Runs port-forwarding rules over SSH connections.
///
/// * Local: a [ServerSocket] here; each accepted socket opens a
///   `direct-tcpip` channel to the target via the server.
/// * Remote: `tcpip-forward` on the server; each incoming channel is
///   connected to the target from this machine.
/// * Dynamic: dartssh2's SOCKS5 server bound locally.
///
/// When the SSH connection closes, every forward on it is torn down and
/// marked failed, so no listener outlives its tunnel.
class ForwardingService extends ChangeNotifier {
  ForwardingService({this.activity});

  /// Records forwards starting, stopping and failing in the local activity
  /// history.
  final ActivityRecorder? activity;

  final _forwards = <String, ActiveForward>{};

  void _record(ActiveForward fwd, String action, ActivityOutcome outcome, String summary) => unawaited(
    activity?.record(
      ActivityCategory.tunnel,
      action,
      outcome: outcome,
      summary: summary,
      connectionId: fwd.rule.connectionId,
      target: fwd.rule.summary,
      details: {'type': fwd.rule.type.name, if (fwd.boundPort != null) 'boundPort': fwd.boundPort},
    ),
  );

  Map<String, ActiveForward> get forwards => Map.unmodifiable(_forwards);
  ActiveForward? statusOf(String ruleId) => _forwards[ruleId];
  int get activeCount => _forwards.values.where((f) => f.status == ForwardStatus.active).length;

  bool isRunning(String ruleId) {
    final s = _forwards[ruleId]?.status;
    return s == ForwardStatus.active || s == ForwardStatus.starting;
  }

  /// Checks whether a local port can be bound right now.
  static Future<bool> isLocalPortFree(String host, int port) async {
    try {
      final s = await ServerSocket.bind(host, port);
      await s.close();
      return true;
    } on SocketException {
      return false;
    }
  }

  Future<void> start(PortForwardRule rule, SshConnection connection) async {
    final problems = rule.validate();
    if (problems.isNotEmpty) throw AppException(FailureKind.validation, problems.join(' '));
    if (isRunning(rule.id)) return;
    final conflict = _forwards.values.where(
      (f) =>
          f.rule.id != rule.id &&
          f.status == ForwardStatus.active &&
          f.rule.type != ForwardType.remote &&
          rule.type != ForwardType.remote &&
          f.rule.bindPort == rule.bindPort,
    );
    if (conflict.isNotEmpty) {
      throw AppException(
        FailureKind.portInUse,
        'Port ${rule.bindPort} is already used by forward "${conflict.first.rule.displayName}".',
      );
    }
    final fwd = ActiveForward(rule)..connection = connection;
    _forwards[rule.id] = fwd;
    connection.retain();
    notifyListeners();
    try {
      switch (rule.type) {
        case ForwardType.local:
          await _startLocal(fwd, connection.client);
        case ForwardType.remote:
          await _startRemote(fwd, connection.client);
        case ForwardType.dynamic:
          await _startDynamic(fwd, connection.client);
      }
      fwd.status = ForwardStatus.active;
      _log.event('Forward started', {'type': rule.type.name, 'bind': '${rule.bindHost}:${fwd.boundPort}'});
      _record(fwd, 'forward_started', ActivityOutcome.success, 'Started forward "${rule.displayName}"');
      connection.closed.then((_) {
        if (_forwards[rule.id] == fwd && fwd.status == ForwardStatus.active) {
          _record(
            fwd,
            'forward_lost',
            ActivityOutcome.failure,
            'Forward "${rule.displayName}" stopped: the SSH connection closed',
          );
          unawaited(_teardown(fwd, error: 'SSH connection closed'));
        }
      }).ignore();
    } on Object catch (e) {
      final failure = e is SocketException && _isAddressInUse(e)
          ? AppException(
              FailureKind.portInUse,
              'Port ${rule.bindPort} on ${rule.bindHost} is already in use by another program.',
            )
          : AppException.from(e, action: 'Starting forward');
      _record(
        fwd,
        'forward_failed',
        ActivityOutcome.failure,
        'Could not start forward "${rule.displayName}": ${failure.message}',
      );
      await _teardown(fwd, error: failure.message);
      throw failure;
    } finally {
      notifyListeners();
    }
  }

  static bool _isAddressInUse(SocketException e) {
    final code = e.osError?.errorCode;
    final msg = (e.osError?.message ?? e.message).toLowerCase();
    return code == 98 || code == 48 || code == 10048 || msg.contains('in use');
  }

  Future<void> _startLocal(ActiveForward fwd, SSHClient client) async {
    final rule = fwd.rule;
    final server = await ServerSocket.bind(rule.bindHost, rule.bindPort);
    fwd.boundPort = server.port;
    final sockets = <Socket>{};
    final sub = server.listen((socket) async {
      sockets.add(socket);
      fwd.openConnections++;
      fwd.totalConnections++;
      notifyListeners();
      try {
        final channel = await client.forwardLocal(
          rule.targetHost,
          rule.targetPort,
          localHost: socket.remoteAddress.address,
          localPort: socket.remotePort,
        );
        await _pipe(fwd, socket, channel);
      } on Object catch (e) {
        _log.warn(
          'Local forward connection failed',
          error: e,
          context: {'target': '${rule.targetHost}:${rule.targetPort}'},
        );
        socket.destroy();
      } finally {
        sockets.remove(socket);
        fwd.openConnections--;
        notifyListeners();
      }
    });
    fwd._stop = () async {
      await sub.cancel();
      await server.close();
      for (final s in sockets.toList()) {
        s.destroy();
      }
    };
  }

  Future<void> _startRemote(ActiveForward fwd, SSHClient client) async {
    final rule = fwd.rule;
    final remote = await client.forwardRemote(host: rule.bindHost, port: rule.bindPort);
    if (remote == null) {
      throw AppException(
        FailureKind.portInUse,
        'The server refused to listen on ${rule.bindHost}:${rule.bindPort} (port in use or remote forwarding disabled by AllowTcpForwarding/GatewayPorts).',
      );
    }
    fwd.boundPort = remote.port;
    final sub = remote.connections.listen((channel) async {
      fwd.openConnections++;
      fwd.totalConnections++;
      notifyListeners();
      try {
        final socket = await Socket.connect(rule.targetHost, rule.targetPort, timeout: const Duration(seconds: 10));
        await _pipe(fwd, socket, channel);
      } on Object catch (e) {
        _log.warn(
          'Remote forward target unreachable',
          error: e,
          context: {'target': '${rule.targetHost}:${rule.targetPort}'},
        );
        await channel.close();
      } finally {
        fwd.openConnections--;
        notifyListeners();
      }
    });
    fwd._stop = () async {
      await sub.cancel();
      try {
        await client.cancelForwardRemote(remote);
      } on Object {
        // Connection may already be gone.
      }
    };
  }

  Future<void> _startDynamic(ActiveForward fwd, SSHClient client) async {
    final rule = fwd.rule;
    final socks = await client.forwardDynamic(bindHost: rule.bindHost, bindPort: rule.bindPort);
    fwd.boundPort = socks.port;
    fwd._stop = socks.close;
  }

  /// Copies bytes both ways until either side closes.
  Future<void> _pipe(ActiveForward fwd, Socket socket, SSHForwardChannel channel) async {
    final a = socket.listen(
      (data) {
        fwd.bytesOut += data.length;
        channel.sink.add(data);
      },
      onDone: () => channel.sink.close(),
      onError: (Object _) => channel.destroy(),
      cancelOnError: true,
    );
    final b = channel.stream.listen(
      (data) {
        fwd.bytesIn += data.length;
        socket.add(data);
      },
      onDone: () => socket.close(),
      onError: (Object _) => socket.destroy(),
      cancelOnError: true,
    );
    await Future.any([socket.done.catchError((Object _) {}), channel.done.catchError((Object _) {})]);
    await a.cancel();
    await b.cancel();
    socket.destroy();
    channel.destroy();
  }

  Future<void> stop(String ruleId) async {
    final fwd = _forwards[ruleId];
    if (fwd == null) return;
    if (fwd.status == ForwardStatus.active) {
      _record(fwd, 'forward_stopped', ActivityOutcome.info, 'Stopped forward "${fwd.rule.displayName}"');
    }
    await _teardown(fwd);
    _forwards.remove(ruleId);
    notifyListeners();
  }

  Future<void> _teardown(ActiveForward fwd, {String? error}) async {
    try {
      await fwd._stop?.call();
    } on Object catch (e) {
      _log.warn('Error stopping forward', error: e);
    }
    fwd._stop = null;
    fwd.status = error == null ? ForwardStatus.stopped : ForwardStatus.failed;
    fwd.error = error;
    final conn = fwd.connection;
    fwd.connection = null;
    if (conn != null) await conn.release();
    notifyListeners();
  }

  Future<void> stopAll() async {
    for (final id in _forwards.keys.toList()) {
      await stop(id);
    }
  }

  @override
  void dispose() {
    unawaited(stopAll());
    super.dispose();
  }
}
