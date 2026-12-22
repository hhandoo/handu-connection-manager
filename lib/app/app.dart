import '../features/updates/update_providers.dart';

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../core/logging/app_logger.dart';
import '../core/platform/platform_info.dart';
import '../domain/entities/app_settings.dart';
import '../features/ansible/ansible_session.dart';
import '../features/launch/launch_links.dart';
import '../features/settings/app_lock.dart';
import '../core/platform/app_window.dart';
import '../shared/shell/window_frame.dart';
import '../features/ssh/ssh_connection.dart';
import '../features/terminal/background_sessions.dart';
import '../features/terminal/history/history_providers.dart';
import '../features/terminal/workspace_controller.dart';
import 'configuration/app_identity.dart';
import 'providers.dart';
import 'router.dart';
import 'theme/app_theme.dart';

final _log = Logger('app');

class HanduLinkApp extends ConsumerStatefulWidget {
  const HanduLinkApp({super.key, required this.initialLocation, this.restoreWorkspace = false});
  final String initialLocation;
  final bool restoreWorkspace;

  @override
  ConsumerState<HanduLinkApp> createState() => _HanduLinkAppState();
}

class _HanduLinkAppState extends ConsumerState<HanduLinkApp> {
  late final GoRouter _router = buildRouter(initialLocation: widget.initialLocation);
  final _autoStarted = <String>{};
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    ref.read(backgroundSessionsProvider);
    ref.read(retentionServiceProvider).start();
    // Typed command history keeps to its retention settings.
    unawaited(pruneCommandHistoryAtStart(ref));
    // The first check waits a minute after start, and runs only when the
    // setting is on (Settings → About → Updates).
    ref.read(updateProvider.notifier).start();
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
    if (widget.restoreWorkspace) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // Wait for unlock so prompts are not hidden behind the lock screen.
        if (ref.read(appLockProvider).locked) {
          final unlocked = Completer<void>();
          final watch = ref.listenManual(appLockProvider.select((s) => s.locked), (_, locked) {
            if (!locked && !unlocked.isCompleted) unlocked.complete();
          });
          await unlocked.future;
          watch.close();
        }
        if (!mounted) return;
        try {
          final n = await ref.read(workspaceProvider.notifier).restore();
          if (n > 0) _router.go('/terminal');
        } on Object catch (e) {
          _log.warn('Workspace restore failed', error: e);
        }
      });
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _router.dispose();
    super.dispose();
  }

  /// The app is closing (window closed, Quit, an update): the window goes at
  /// once, and servers are told the connections are ending, without waiting
  /// for their answer. The exit itself is never refused.
  Future<AppExitResponse> _onExitRequested() async {
    final took = Stopwatch()..start();
    await AppWindow.hide();
    final manager = ref.read(connectionManagerProvider);
    _log.event('Closing', {'connections': manager.active.length});
    try {
      // An Ansible run is stopped too: ansible-playbook would otherwise go on
      // without the app's agent and leave hosts half-changed.
      await Future.wait([manager.shutdownAll(), ref.read(ansibleSessionProvider.notifier).shutdown()])
          .timeout(const Duration(milliseconds: 600));
    } on Object catch (e) {
      _log.warn('Shutting down did not finish', error: e);
    }
    _log.event('Closed', {'ms': took.elapsedMilliseconds});
    try {
      await AppLogging.file?.flush().timeout(const Duration(milliseconds: 300));
    } on Object {
      // The log is not worth waiting for.
    }
    return AppExitResponse.exit;
  }

  /// Starts rules marked "auto" when a connection to their profile opens.
  void _autoStartForwards(List<SshConnection> connections) {
    final live = connections.where((c) => c.isConnected).map((c) => c.id).toSet();
    _autoStarted.retainAll(live);
    for (final conn in connections) {
      final profileId = conn.target.profileId;
      if (profileId == null || !conn.isConnected || !_autoStarted.add(conn.id)) continue;
      final rules = (ref.read(forwardRulesProvider).value ?? const []).where(
        (r) => r.connectionId == profileId && r.autoStart,
      );
      final service = ref.read(forwardingServiceProvider);
      for (final rule in rules) {
        if (service.isRunning(rule.id)) continue;
        unawaited(
          service.start(rule, conn).catchError((Object e) {
            _log.warn('Auto-start forward failed', error: e, context: {'rule': rule.displayName});
          }),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeConnectionsProvider, (_, next) => _autoStartForwards(next.value ?? const []));
    ref.listen(
      settingsProvider.select((s) => s.keepLogFile),
      (_, keep) => unawaited(AppLogging.useFile(ref.read(logFileProvider), enabled: keep)),
    );
    ref.listen<bool>(
      settingsProvider.select((s) => s.systemTitleBar),
      (_, system) => unawaited(AppWindow.setCustomFrame(!system)),
    );
    final settings = ref.watch(settingsProvider);
    final mode = switch (settings.themePreference) {
      ThemePreference.system => ThemeMode.system,
      ThemePreference.dark => ThemeMode.dark,
      ThemePreference.light => ThemeMode.light,
    };
    return ShadcnApp.router(
      title: AppIdentity.name,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(settings, Brightness.light),
      darkTheme: AppTheme.build(settings, Brightness.dark),
      themeMode: mode,
      // The library enlarges everything by a quarter on phones. Less is
      // enough here and leaves room for host names and the terminal.
      scaling: PlatformInfo.isAndroid ? const AdaptiveScaling(1.1) : AdaptiveScaling.desktop,
      // The opaque focus outline and field borders reach every screen, also
      // those drawn outside MenuHost: the lock screen and the window frame.
      builder: (context, child) => AppComponentThemes(
        child: WindowFrame(
          child: AppLockGate(child: LaunchLinkListener(child: child ?? const SizedBox.shrink())),
        ),
      ),
    );
  }
}
