import 'dart:async';

import '../../domain/entities/entities.dart';
import '../../domain/interfaces/secret_store.dart';
import '../ssh/connection_manager.dart';
import '../ssh/ssh_connection.dart';
import '../ssh/ssh_interaction.dart';
import '../ssh/ssh_target.dart';
import 'ssh_command_runner.dart';

/// A connection held open for a feature, with a command runner on it.
///
/// Call [release] when the feature no longer needs it (a page closes); the
/// connection closes when nobody else uses it either.
class RemoteLease {
  RemoteLease._(this.connection, this.runner);

  final SshConnection connection;
  final SshCommandRunner runner;
  bool _released = false;

  ConnectionProfile? profile;

  Future<void> release() async {
    if (_released) return;
    _released = true;
    await connection.release();
  }
}

/// Gives administration features a command runner for a saved server,
/// reusing a live connection to it when there is one.
///
/// Nothing connects until a feature asks; a lease is taken when a page
/// opens a server and released when it closes, so many saved servers never
/// mean many open connections.
///
/// This class does not judge commands. Every feature that runs one through
/// it asks `ExecutionGate` first, with the server's policy as saved at that
/// moment, and runs nothing it refuses (see `RunCommandJob`).
class RemoteAccess {
  RemoteAccess({
    required this.manager,
    required this.resolveTarget,
    required this.interaction,
    required this.sessionSecrets,
  });

  final ConnectionManager manager;
  final Future<SshTarget> Function(ConnectionProfile profile) resolveTarget;
  final SshInteraction interaction;

  /// Memory-only store: sudo passwords live here for the life of a
  /// connection and are removed when it closes.
  final SecretStore sessionSecrets;
  final _watched = <String>{};

  Future<RemoteLease> lease(ConnectionProfile profile) async {
    final target = await resolveTarget(profile);
    final connection = await manager.shared(target, interaction);
    connection.retain();
    final runner = SshCommandRunner(
      connection,
      sudoPassword: ({required bool retry}) => _sudoPassword(connection, retry: retry),
    );
    return RemoteLease._(connection, runner)..profile = profile;
  }

  /// A runner for a connection the caller already holds.
  SshCommandRunner runnerFor(SshConnection connection) =>
      SshCommandRunner(connection, sudoPassword: ({required bool retry}) => _sudoPassword(connection, retry: retry));

  Future<String?> _sudoPassword(SshConnection connection, {required bool retry}) async {
    final key = 'sudo:${connection.id}';
    if (!retry) {
      final cached = await sessionSecrets.read(key);
      if (cached != null) return cached;
    }
    final t = connection.target;
    final answer = await interaction.requestPassword(
      PromptTarget(host: t.host, port: t.port, username: t.username, label: 'sudo for ${t.label}'),
      retry: retry,
    );
    if (answer == null) {
      await sessionSecrets.delete(key);
      return null;
    }
    await sessionSecrets.write(key, answer.value);
    if (_watched.add(connection.id)) {
      unawaited(
        connection.closed.then((_) async {
          _watched.remove(connection.id);
          await sessionSecrets.delete(key);
        }),
      );
    }
    return answer.value;
  }
}
