import 'dart:async';

import 'package:logging/logging.dart';

import '../../core/logging/app_logger.dart';
import '../../domain/entities/activity_event.dart';
import '../../domain/entities/connection_settings.dart';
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
  /// now, the same way. One opened before the profile was edited does not
  /// count: file changes and commands would reach the old server, or reach
  /// it directly when a proxy has been chosen since.
  ///
  /// A connection with agent forwarding is never shared: it belongs to the
  /// terminal that opened it.
  SshConnection? existingFor(SshTarget target) {
    if (target.agentForwarding != AgentForwarding.off) return null;
    return _active.values
        .where(
          (c) =>
              c.target.profileId == target.profileId &&
              c.isConnected &&
              c.target.agentForwarding == AgentForwarding.off &&
              sameRoute(c.target, target),
        )
        .firstOrNull;
  }

  /// Same servers and accounts through the same jump hosts, and the same
  /// proxy, agent forwarding, environment variables and agent key on every
  /// hop ([SshTarget.routeFingerprint]). Keys and passwords may differ:
  /// reusing such a connection reaches the same place the same way.
  static bool sameRoute(SshTarget a, SshTarget b) => a.routeFingerprint == b.routeFingerprint;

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
  ///
  /// Shared connections serve SFTP, port forwards and the app's own
  /// commands, none of which need agent forwarding or environment
  /// variables: they connect without them, so the server never gets the
  /// agent through a connection the user did not open a terminal on.
  Future<SshConnection> shared(SshTarget target, SshInteraction interaction, {ConnectProgress? onProgress}) {
    final pooled = target.withoutSessionOptions();
    final profileId = pooled.profileId;
    if (profileId != null) {
      final existing = existingFor(pooled);
      if (existing != null) return Future.value(existing);
      final pending = _pending[profileId];
      if (pending != null && sameRoute(pending.$1, pooled)) return pending.$2;
    }
    final future = connect(pooled, interaction, onProgress: onProgress);
    if (profileId != null) {
      _pending[profileId] = (pooled, future);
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
