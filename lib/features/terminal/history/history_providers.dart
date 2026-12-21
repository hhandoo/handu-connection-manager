import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import '../../../app/providers.dart';
import '../../../core/logging/app_logger.dart';
import '../../settings/app_lock.dart';
import '../session_origin.dart';
import '../terminal_session.dart';
import 'command_history_repository.dart';

final _log = Logger('command_history');

/// Typed command history. Nothing is recorded until the user turns it on
/// in Settings → Terminal and for the server.
///
/// Created at app start (to apply the retention settings once) and kept for
/// the life of the app. Decrypted commands are dropped whenever the app
/// locks.
final commandHistoryProvider = Provider<CommandHistoryRepository>((ref) {
  final repo = CommandHistoryRepository(
    store: ref.watch(commandHistoryStoreProvider),
    secrets: ref.watch(secretStoreProvider),
    settings: () => ref.read(settingsProvider),
    isLocked: () => ref.read(appLockProvider).locked,
  );
  ref.listen(appLockProvider.select((s) => s.locked), (_, locked) {
    if (locked) repo.forget();
  });
  // Turning history off drops what was decrypted for autocomplete.
  ref.listen(settingsProvider.select((s) => s.commandHistoryEnabled), (_, on) {
    if (!on) repo.forget();
  });
  ref.onDispose(() => unawaited(repo.dispose()));
  return repo;
});

/// Applies the retention settings once, at start.
Future<void> pruneCommandHistoryAtStart(WidgetRef ref) async {
  try {
    final ids = [for (final c in await ref.read(connectionRepositoryProvider).getAll()) c.id];
    await ref.read(commandHistoryProvider).prune(connectionIds: ids);
  } on Object catch (e) {
    _log.warn('Could not prune command history', error: e.runtimeType.toString());
  }
}

/// The saved SSH connection a session's commands belong to, or null when
/// they are never recorded: quick connect, Telnet and serial.
String? historyConnectionId(TerminalSession session) => switch (session.origin) {
  SshOrigin(:final target) => target.profileId,
  EndpointOrigin() => null,
};

/// Lets the session's [TerminalSession.capture] hand each command run at
/// the prompt to the history. The repository decides, at each command,
/// whether history is on for the server.
void attachCommandHistory(Ref ref, TerminalSession session) {
  final id = historyConnectionId(session);
  if (id == null) return;
  final repo = ref.read(commandHistoryProvider);
  session.capture.onCommand = (command) => unawaited(repo.record(id, command));
}

/// Whether the session's server remembers commands: drives the toolbar
/// indicator.
enum HistoryState {
  /// Not a saved connection, so nothing is ever recorded.
  unavailable,

  /// History is off for this server (or everywhere).
  off,

  /// Turned on for the server, but off in Settings or the key cannot be
  /// stored.
  paused,

  /// Commands typed at the prompt are remembered.
  recording,
}

final historyStateProvider = Provider.family<HistoryState, String?>((ref, connectionId) {
  if (connectionId == null) return HistoryState.unavailable;
  final (enabled, servers) = ref.watch(
    settingsProvider.select((s) => (s.commandHistoryEnabled, s.commandHistoryServers)),
  );
  if (!servers.contains(connectionId)) return HistoryState.off;
  if (!enabled || !ref.watch(secretStoreStatusProvider).isAvailable) return HistoryState.paused;
  return HistoryState.recording;
});

/// Turns "Remember commands on this server" on or off for [connectionId].
/// Turning it on also turns command history on in Settings.
Future<void> setServerHistory(WidgetRef ref, String connectionId, {required bool on}) =>
    ref.read(settingsProvider.notifier).update((s) {
      final servers = [...s.commandHistoryServers]..remove(connectionId);
      if (on) servers.add(connectionId);
      return s.copyWith(commandHistoryServers: servers, commandHistoryEnabled: on ? true : null);
    });
