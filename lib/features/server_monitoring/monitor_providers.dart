import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../remote/remote_providers.dart';
import 'server_monitor.dart';

/// How monitors reach servers: over SSH. Tests put a fake in its place.
final monitorSourceProvider = Provider<MonitorSource>(
  (ref) =>
      SshMonitorSource(access: ref.watch(remoteAccessProvider), loadProfile: ref.watch(effectiveProfileLoaderProvider)),
);

/// Whether the app's window is hidden: minimised, behind another app on a
/// phone, or the screen locked. Monitors do not poll while it is.
final appHiddenProvider = NotifierProvider<AppHidden, bool>(AppHidden.new);

class AppHidden extends Notifier<bool> {
  @override
  bool build() {
    final listener = AppLifecycleListener(onStateChange: (s) => state = hiddenIn(s));
    ref.onDispose(listener.dispose);
    return hiddenIn(WidgetsBinding.instance.lifecycleState);
  }

  /// Inactive (a dialog of the system in front, a window losing focus) still
  /// shows the app; hidden, paused and detached do not.
  static bool hiddenIn(AppLifecycleState? s) => switch (s) {
    AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => true,
    AppLifecycleState.resumed || AppLifecycleState.inactive || null => false,
  };
}

/// The monitor of one saved server, by connection id. It polls only while
/// something on screen watches it: leaving the page disposes it, which
/// stops polling, saves the minute in progress and releases the connection.
final serverMonitorProvider = NotifierProvider.autoDispose.family<MonitorController, MonitorState, String>(
  MonitorController.new,
);

class MonitorController extends Notifier<MonitorState> {
  MonitorController(this.connectionId);

  final String connectionId;
  late ServerMonitor _monitor;

  @override
  MonitorState build() {
    // Read, not watched: a change to any of these must not restart the
    // monitor (and with it the connection). The interval is followed below.
    final load = ref.read(effectiveProfileLoaderProvider);
    final monitor = _monitor = ServerMonitor(
      connectionId: connectionId,
      // As it is used: a policy the server takes from its group applies.
      loadProfile: () => load(connectionId),
      source: ref.read(monitorSourceProvider),
      history: ref.read(metricRepositoryProvider),
      interval: Duration(seconds: ref.read(settingsProvider).monitorIntervalSeconds),
    );
    final changes = monitor.changes.listen((s) => state = s);
    ref.onDispose(() {
      unawaited(changes.cancel());
      unawaited(monitor.dispose());
    });
    ref.listen(
      settingsProvider.select((s) => s.monitorIntervalSeconds),
      (_, seconds) => monitor.interval = Duration(seconds: seconds),
    );
    ref.listen(appHiddenProvider, (_, hidden) => monitor.hidden = hidden);
    monitor
      ..hidden = ref.read(appHiddenProvider)
      ..start();
    return monitor.state;
  }

  void pause() => _monitor.pause();

  void resume() => _monitor.resume();

  void retry() => _monitor.retry();

  /// Whether polls read the process list: on while a process list is shown.
  set processes(bool value) => _monitor.processes = value;
}
