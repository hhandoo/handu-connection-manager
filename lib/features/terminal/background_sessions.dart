import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/platform/android_bridge.dart';
import '../../core/platform/platform_info.dart';
import '../ssh/ssh_connection.dart';
import 'terminal_session.dart';
import 'workspace_controller.dart';

/// Android only: runs the background service exactly while something is
/// connected, connecting or waiting to reconnect. SSH terminals, SFTP
/// transfers and port forwards all hold an [SshConnection]; Telnet and
/// serial terminals are watched themselves.
class BackgroundSessions {
  BackgroundSessions(this._ref) {
    if (!PlatformInfo.isAndroid) return;
    AndroidBridge.listen(onDisconnectAll: disconnectAll);
    _ref.listen(activeConnectionsProvider, (_, _) => _update());
    _ref.listen(workspaceProvider, (_, _) => _watchSessions(), fireImmediately: true);
    _ref.onDispose(() {
      _stopTimer?.cancel();
      for (final s in _watched) {
        s.removeListener(_update);
      }
    });
  }

  final Ref _ref;
  final _watched = <TerminalSession>{};
  Timer? _stopTimer;
  String? _shown;

  /// What the notification says, or null when nothing needs to stay alive.
  static String? describe(Iterable<String> connected, Iterable<String> pending) {
    final names = {...connected, ...pending};
    if (names.isEmpty) return null;
    final list = names.length <= 3 ? names.join(', ') : '${names.take(2).join(', ')} and ${names.length - 2} more';
    return connected.isEmpty ? 'Connecting to $list' : 'Connected to $list';
  }

  void disconnectAll() {
    _ref.read(workspaceProvider.notifier).closeAll();
    unawaited(_ref.read(connectionManagerProvider).disconnectAll());
  }

  void _watchSessions() {
    final sessions = _ref.read(workspaceProvider.notifier).sessions.toSet();
    for (final s in sessions.difference(_watched)) {
      s.addListener(_update);
    }
    // Closed sessions are disposed only after the next frame.
    for (final s in _watched.difference(sessions)) {
      s.removeListener(_update);
    }
    _watched
      ..clear()
      ..addAll(sessions);
    _update();
  }

  void _update() {
    final connected = [
      ..._ref.read(connectionManagerProvider).active.map((c) => c.target.label),
      // Telnet and serial sessions hold no SSH connection.
      for (final s in _watched)
        if (s.target == null && s.status == TerminalStatus.connected) s.origin.label,
    ];
    final text = describe(
      connected,
      _watched.where((s) => s.status == TerminalStatus.connecting || s.isReconnecting).map((s) => s.origin.label),
    );
    if (text == null) {
      if (_shown == null) return;
      // A short wait avoids flicker between two connections. Android also
      // treats stopping a service that is still starting as a crash.
      _stopTimer ??= Timer(const Duration(seconds: 3), () {
        _stopTimer = null;
        _shown = null;
        unawaited(AndroidBridge.stopSessions());
      });
      return;
    }
    _stopTimer?.cancel();
    _stopTimer = null;
    if (text == _shown) return;
    _shown = text;
    unawaited(AndroidBridge.startSessions(text, connected: connected.isNotEmpty));
  }
}

final backgroundSessionsProvider = Provider<BackgroundSessions>(BackgroundSessions.new);
