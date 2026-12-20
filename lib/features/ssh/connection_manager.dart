import 'dart:async';

import 'package:logging/logging.dart';

import '../../core/logging/app_logger.dart';
import '../../domain/entities/activity_event.dart';
import '../../domain/interfaces/repositories.dart';
import '../activity/activity_recorder.dart';
import 'ssh_connection.dart';
import 'ssh_connector.dart';
import 'ssh_interaction.dart';
import 'ssh_target.dart';

final _log = Logger('ssh.manager');

/// Registry of live SSH connections.
///
/// Terminals, SFTP and port forwarding obtain connections here. A profile
/// can have several connections (each "Connect" opens a fresh one, like
/// separate `ssh` invocations); features that only need *a* connection
/// (SFTP, forwards, split panes) reuse an existing one via [shared].
class ConnectionManager {
  ConnectionManager({required this.connector, required this.history, required this.connections, this.activity});

  final SshConnector connector;
  final SessionHistoryRepository history;
  final ConnectionRepository connections;

  /// Records disconnections in the local activity history.
  final ActivityRecorder? activity;

  final _active = <String, SshConnection>{};
  final _changes = StreamController<List<SshConnection>>.broadcast();
  final _pending = <String, (SshTarget, Future<SshConnection>)>{};

  List<SshConnection> get active => List.unmodifiable(_active.values);
  Stream<List<SshConnection>> get changes => _changes.stream;

  SshConnection? byId(String id) => _active[id];

  /// A live connection for [target]'s profile that goes where [target] goes
  /// now. One opened before the profile was edited to point elsewhere does
  /// not count: file changes and commands would reach the old server.
  SshConnection? existingFor(SshTarget target) => _active.values
      .where((c) => c.target.profileId == target.profileId && c.isConnected && _sameRoute(c.target, target))
      .firstOrNull;

  /// Same server and account, through the same jump hosts. Keys and
  /// passwords may differ: reusing such a connection reaches the same place.
  static bool _sameRoute(SshTarget a, SshTarget b) {
    bool sameHop(SshTarget x, SshTarget y) =>
        x.host.toLowerCase() == y.host.toLowerCase() && x.port == y.port && x.username == y.username;
    if (!sameHop(a, b) || a.jumpChain.length != b.jumpChain.length) return false;
    for (var i = 0; i < a.jumpChain.length; i++) {
      if (!sameHop(a.jumpChain[i], b.jumpChain[i])) return false;
    }
    return true;
  }

  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) async {
    final connection = await connector.connect(target, interaction, cancellation: cancellation, onProgress: onProgress);
    _register(connection);
    if (target.profileId != null) {
      await connections.recordConnected(target.profileId!, DateTime.now());
    }
    return connection;
  }

  /// Returns a live connection for the target's profile, connecting if none
  /// goes where the target goes. Concurrent callers share one attempt.
  Future<SshConnection> shared(SshTarget target, SshInteraction interaction, {ConnectProgress? onProgress}) {
    final profileId = target.profileId;
    if (profileId != null) {
      final existing = existingFor(target);
      if (existing != null) return Future.value(existing);
      final pending = _pending[profileId];
      if (pending != null && _sameRoute(pending.$1, target)) return pending.$2;
    }
    final future = connect(target, interaction, onProgress: onProgress);
    if (profileId != null) {
      _pending[profileId] = (target, future);
      future.whenComplete(() {
        if (identical(_pending[profileId]?.$2, future)) _pending.remove(profileId);
      }).ignore();
    }
    return future;
  }

  void _register(SshConnection connection) {
    _active[connection.id] = connection;
    _emit();
    connection.closed.then((failure) async {
      _active.remove(connection.id);
      _emit();
      final target = connection.target;
      final lost = connection.closedByUser ? null : failure;
      await activity?.record(
        ActivityCategory.connection,
        lost != null ? 'connection_lost' : 'disconnect',
        outcome: lost != null ? ActivityOutcome.failure : ActivityOutcome.info,
        summary: lost != null
            ? 'Lost the connection to ${target.label}: ${lost.message}'
            : 'Disconnected from ${target.label}',
        connectionId: target.profileId,
        target: '${target.username}@${target.host}',
        duration: DateTime.now().difference(connection.connectedAt),
      );
      final historyId = connection.historyId;
      if (historyId != null) {
        try {
          await history.finish(historyId, DateTime.now());
        } on Object catch (e) {
          _log.warn('Could not record session end', error: e);
        }
      }
    }).ignore();
  }

  Future<void> disconnect(String connectionId) async => _active[connectionId]?.close();

  Future<void> disconnectAll() async {
    await Future.wait(_active.values.toList().map((c) => c.close()));
  }

  /// Ends every connection when the app quits, waiting for no server.
  Future<void> shutdownAll() async {
    await Future.wait(_active.values.toList().map((c) => c.shutdown()));
  }

  void _emit() {
    if (!_changes.isClosed) _changes.add(active);
  }

  Future<void> dispose() async {
    await disconnectAll();
    await _changes.close();
  }
}
