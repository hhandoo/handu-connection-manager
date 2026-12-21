import 'dart:async';
import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../app/providers.dart';
import '../../core/logging/app_logger.dart';
import '../../core/errors/app_exception.dart';
import '../../core/platform/capabilities.dart';
import '../../domain/entities/connection_profile.dart';
import '../../domain/entities/endpoint.dart';
import '../../domain/interfaces/repositories.dart';
import '../ssh/ssh_connection.dart';
import '../ssh/ssh_interaction.dart';
import '../ssh/ssh_target.dart';
import 'backends/endpoint_backends.dart';
import 'backends/serial/serial_port.dart';
import 'backends/ssh_shell_backend.dart';
import 'backends/terminal_backend.dart';
import 'history/history_providers.dart';
import 'session_origin.dart';
import 'terminal_session.dart';
import 'workspace_model.dart';

final _log = Logger('workspace');
const _layoutKey = 'workspace.layout';
const _uuid = Uuid();

/// The UI's [SshInteraction] (dialogs). Overridden in the app; tests can
/// supply scripted implementations.
final sshInteractionProvider = Provider<SshInteraction>((ref) => throw UnimplementedError('provided by the app shell'));

/// Makes the backend of a terminal on a Telnet or serial endpoint, or
/// returns null when this build cannot open [endpoint]. Called once per
/// connection attempt.
typedef EndpointBackendFactory = TerminalBackend? Function(Endpoint endpoint);

/// The serial driver of this computer, or null where serial ports are not
/// supported (the capability registry says where).
final serialDriverProvider = Provider<SerialDriver?>((ref) {
  final level = ref.watch(capabilityRegistryProvider).status(Capability.serialPorts).level;
  return level == SupportLevel.available || level == SupportLevel.limited ? platformSerialDriver() : null;
});

/// How Telnet and serial terminals connect: a Telnet line directly or
/// through a saved SSH connection, a serial port through [serialDriverProvider].
final endpointBackendsProvider = Provider<EndpointBackendFactory>((ref) {
  final backends = EndpointBackends(
    serial: ref.watch(serialDriverProvider),
    sshName: (id) => ref.read(connectionsProvider).value?.where((c) => c.id == id).firstOrNull?.name,
    sshConnect: (id, onProgress, cancel) async {
      final profile = await ref.read(connectionRepositoryProvider).getById(id);
      if (profile == null) {
        throw AppException(
          FailureKind.notFound,
          'The SSH connection this Telnet line goes through no longer exists.',
          hint: 'Edit the endpoint to choose another SSH connection.',
        );
      }
      final target = await ref.read(targetResolverProvider).resolve(profile, ref.read(settingsProvider));
      return ref
          .read(connectionManagerProvider)
          .connect(target, ref.read(sshInteractionProvider), cancellation: cancel, onProgress: onProgress);
    },
  );
  return backends.call;
});

/// Owns terminal sessions and the tab/split layout.
///
/// Sessions are kept in a map outside the immutable [WorkspaceState] so
/// that layout changes (split, resize, reorder) never recreate a terminal.
class WorkspaceController extends Notifier<WorkspaceState> {
  final _sessions = <String, TerminalSession>{};
  Timer? _persistTimer;

  @override
  WorkspaceState build() {
    ref.onDispose(() {
      _persistTimer?.cancel();
      for (final s in _sessions.values) {
        s.dispose();
      }
      _sessions.clear();
    });
    return const WorkspaceState();
  }

  TerminalSession? session(String id) => _sessions[id];

  TerminalSession? get focusedSession {
    final tab = state.activeTab;
    return tab == null ? null : _sessions[tab.focusedSessionId];
  }

  Iterable<TerminalSession> get sessions => _sessions.values;

  TerminalSession _createSession(SshTarget target) {
    final manager = ref.read(connectionManagerProvider);
    final interaction = ref.read(sshInteractionProvider);
    return _newSession(
      SshOrigin(target),
      (reuse) => SshShellBackend(target: target, manager: manager, interaction: interaction, reuse: reuse),
    );
  }

  /// A session for [endpoint], or null when this build cannot open it.
  TerminalSession? _createEndpointSession(Endpoint endpoint) {
    final backends = ref.read(endpointBackendsProvider);
    if (backends(endpoint) == null) return null;
    return _newSession(EndpointOrigin(endpoint), (_) => backends(endpoint)!);
  }

  TerminalSession _newSession(SessionOrigin origin, TerminalBackendFactory newBackend) {
    final settings = ref.read(settingsProvider);
    final profile = ref.read(terminalProfileForProvider(origin.terminalProfileId));
    final s = TerminalSession.withBackend(
      id: _uuid.v4(),
      origin: origin,
      newBackend: newBackend,
      scrollback: profile.scrollback,
      autoReconnectAttempts: settings.autoReconnect ? settings.autoReconnectAttempts : 0,
      // Read at each request, so turning the setting off applies at once.
      programsCanSetClipboard: () => ref.read(settingsProvider).programsCanSetClipboard,
    );
    attachCommandHistory(ref, s);
    _sessions[s.id] = s;
    return s;
  }

  Future<SshTarget> targetFor(ConnectionProfile profile) =>
      ref.read(targetResolverProvider).resolve(profile, ref.read(settingsProvider));

  /// Opens a saved connection in a new tab.
  Future<TerminalSession> openProfile(ConnectionProfile profile) async {
    final target = await targetFor(profile);
    return openTarget(target);
  }

  /// Opens a target (saved or quick-connect) in a new tab.
  TerminalSession openTarget(SshTarget target) => _openInNewTab(_createSession(target));

  /// Opens a Telnet or serial endpoint in a new tab. Throws
  /// [FailureKind.unsupported] when this build cannot open it.
  TerminalSession openEndpoint(Endpoint endpoint) {
    final s = _createEndpointSession(endpoint);
    if (s == null) {
      throw AppException(FailureKind.unsupported, 'This build cannot open ${endpoint.uri.scheme} sessions.');
    }
    return _openInNewTab(s);
  }

  TerminalSession _openInNewTab(TerminalSession s, {SshConnection? reuse}) {
    final tab = WorkspaceTab(id: _uuid.v4(), root: s.origin.leaf(_uuid.v4(), s.id), focusedSessionId: s.id);
    state = state.copyWith(tabs: [...state.tabs, tab], activeTabId: () => tab.id);
    unawaited(s.start(reuse: reuse));
    _schedulePersist();
    return s;
  }

  /// A new session to the same place as [current], or null when that place
  /// takes one session at a time (a serial port).
  TerminalSession? _sibling(TerminalSession current) =>
      current.canSplit ? _newSession(current.origin, current.newBackend) : null;

  /// The connection a sibling of [current] may share: an SSH shell's, when
  /// it is still connected, so there is no second login.
  static SshConnection? _shareable(TerminalSession current) =>
      current.origin.splitStrategy == SplitStrategy.shareConnection ? current.connection : null;

  /// Splits the focused pane, opening a second shell on the same SSH
  /// connection (no new authentication) when it is still connected. Does
  /// nothing for a serial port.
  void splitFocused(SplitAxis axis) {
    final tab = state.activeTab;
    final current = focusedSession;
    if (tab == null || current == null) return;
    final s = _sibling(current);
    if (s == null) return;
    final root = PaneTree.split(tab.root, current.id, s.origin.leaf(_uuid.v4(), s.id), axis, _uuid.v4());
    _replaceTab(tab.copyWith(root: root, focusedSessionId: s.id));
    unawaited(s.start(reuse: _shareable(current)));
    _schedulePersist();
  }

  /// Opens a new tab on the same connection as the focused session.
  void duplicateFocused() {
    final current = focusedSession;
    if (current == null) return;
    final s = _sibling(current);
    if (s != null) _openInNewTab(s, reuse: _shareable(current));
  }

  void closeSession(String sessionId) {
    final tab = state.tabs.where((t) => PaneTree.contains(t.root, sessionId)).firstOrNull;
    final s = _sessions.remove(sessionId);
    if (s != null) _retire(s);
    if (tab == null) return;
    final root = PaneTree.remove(tab.root, sessionId);
    if (root == null) {
      _removeTab(tab.id);
    } else {
      final focus = tab.focusedSessionId == sessionId ? PaneTree.leaves(root).first.sessionId : tab.focusedSessionId;
      _replaceTab(tab.copyWith(root: root, focusedSessionId: focus));
    }
    _schedulePersist();
  }

  /// Ends a closed session now and disposes it once its pane is gone.
  ///
  /// The pane's terminal view still uses the session's controller until the
  /// next frame rebuilds the workspace without it, and may even be attached
  /// again first: when the same frame switches between the desktop and the
  /// phone layout, the shell moves the whole workspace to its new place.
  /// Disposing after the next frame's build leaves that view nothing
  /// disposed to touch.
  void _retire(TerminalSession s) {
    unawaited(s.close());
    final scheduler = SchedulerBinding.instance;
    // A frame callback runs at the start of the next frame, so its post-frame
    // callback runs after that frame's build even when closing happens in
    // the middle of one.
    scheduler.scheduleFrameCallback((_) => scheduler.addPostFrameCallback((_) => s.disposeWhenUnused()));
  }

  void closeFocused() {
    final s = focusedSession;
    if (s != null) closeSession(s.id);
  }

  void closeTab(String tabId) {
    final tab = state.tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab == null) return;
    for (final leaf in tab.leaves) {
      final s = _sessions.remove(leaf.sessionId);
      if (s != null) _retire(s);
    }
    _removeTab(tabId);
    _schedulePersist();
  }

  void closeAll() {
    for (final t in List.of(state.tabs)) {
      closeTab(t.id);
    }
  }

  void _removeTab(String tabId) {
    final index = state.tabs.indexWhere((t) => t.id == tabId);
    final tabs = [...state.tabs]..removeAt(index);
    String? active = state.activeTabId;
    if (active == tabId) active = tabs.isEmpty ? null : tabs[(index - 1).clamp(0, tabs.length - 1)].id;
    state = WorkspaceState(tabs: tabs, activeTabId: active);
  }

  void _replaceTab(WorkspaceTab tab) {
    state = state.copyWith(tabs: [for (final t in state.tabs) t.id == tab.id ? tab : t]);
  }

  void activateTab(String tabId) => state = state.copyWith(activeTabId: () => tabId);

  void activateIndex(int index) {
    if (index >= 0 && index < state.tabs.length) activateTab(state.tabs[index].id);
  }

  void cycleTab({bool forward = true}) {
    if (state.tabs.isEmpty) return;
    final i = state.tabs.indexWhere((t) => t.id == state.activeTab?.id);
    final next = (i + (forward ? 1 : -1)) % state.tabs.length;
    activateIndex(next < 0 ? next + state.tabs.length : next);
  }

  void focus(String sessionId) {
    final tab = state.tabs.where((t) => PaneTree.contains(t.root, sessionId)).firstOrNull;
    if (tab == null || (tab.focusedSessionId == sessionId && state.activeTabId == tab.id)) return;
    _replaceTab(tab.copyWith(focusedSessionId: sessionId));
    state = state.copyWith(activeTabId: () => tab.id);
  }

  void focusNeighbour({bool forward = true}) {
    final tab = state.activeTab;
    if (tab == null) return;
    focus(PaneTree.neighbour(tab.root, tab.focusedSessionId, forward: forward));
  }

  void setRatio(String tabId, String splitId, double ratio) {
    final tab = state.tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab == null) return;
    _replaceTab(tab.copyWith(root: PaneTree.setRatio(tab.root, splitId, ratio)));
    _schedulePersist();
  }

  void moveTab(int from, int to) {
    if (from == to || from < 0 || from >= state.tabs.length) return;
    final tabs = [...state.tabs];
    final t = tabs.removeAt(from);
    tabs.insert(to.clamp(0, tabs.length), t);
    state = state.copyWith(tabs: tabs);
    _schedulePersist();
  }

  void renameTab(String tabId, String? title) {
    final tab = state.tabs.where((t) => t.id == tabId).firstOrNull;
    if (tab == null) return;
    _replaceTab(tab.copyWith(customTitle: () => (title == null || title.trim().isEmpty) ? null : title.trim()));
    _schedulePersist();
  }

  // ---------------------------------------------------------- persistence

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 600), () => unawaited(persist()));
  }

  Future<void> persist() async {
    try {
      await ref.read(settingsRepositoryProvider).write(_layoutKey, jsonEncode(state.toJson()));
    } on Object catch (e) {
      _log.warn('Could not save workspace layout', error: e);
    }
  }

  /// Recreates the saved layout, reconnecting each pane that refers to a
  /// saved connection profile or endpoint. Panes without one, or whose
  /// endpoint this build cannot open, are dropped.
  Future<int> restore() async {
    final raw = await ref.read(settingsRepositoryProvider).read(_layoutKey);
    if (raw == null) return 0;
    final Map<String, Object?> json;
    try {
      json = jsonDecode(raw) as Map<String, Object?>;
    } on Object {
      return 0;
    }
    final repo = ref.read(connectionRepositoryProvider);
    final endpoints = ref.read(endpointRepositoryProvider);
    final tabs = <WorkspaceTab>[];
    final toStart = <TerminalSession>[];
    for (final t in (json['tabs'] as List<Object?>? ?? const [])) {
      if (t is! Map<String, Object?>) continue;
      var root = PaneNode.fromJson(t['root']);
      if (root == null) continue;
      for (final leaf in PaneTree.leaves(root)) {
        final s = switch (leaf.kind) {
          PaneKind.ssh => await _restoreSsh(repo, leaf.profileId),
          PaneKind.endpoint => await _restoreEndpoint(endpoints, leaf.endpointId),
        };
        if (s == null) {
          root = root == null ? null : PaneTree.remove(root, leaf.sessionId);
          continue;
        }
        toStart.add(s);
        root = _replaceLeaf(root!, leaf.sessionId, s.origin.leaf(_uuid.v4(), s.id));
      }
      if (root == null) continue;
      tabs.add(
        WorkspaceTab(
          id: _uuid.v4(),
          root: root,
          focusedSessionId: PaneTree.leaves(root).first.sessionId,
          customTitle: t['title'] as String?,
        ),
      );
    }
    if (tabs.isEmpty) return 0;
    state = WorkspaceState(tabs: [...state.tabs, ...tabs], activeTabId: tabs.first.id);
    // Each server is connected at the same time as the others, so a slow or
    // unreachable one holds up no other. Sessions sharing a profile reuse the
    // first one's connection. Questions (passwords, host keys) still come
    // one at a time.
    final byProfile = <String, List<TerminalSession>>{};
    for (final s in toStart) {
      // A serial port waits for the user: the device on it may have changed.
      if (!s.origin.connectsOnRestore) {
        s.waitForConnect();
        continue;
      }
      // Only SSH shells share a connection; other sessions start alone.
      final key = s.origin.splitStrategy == SplitStrategy.shareConnection ? 'ssh:${s.origin.savedId}' : s.id;
      (byProfile[key] ??= []).add(s);
    }
    await Future.wait(
      byProfile.values.map((sessions) async {
        final first = sessions.first;
        await first.start();
        for (final s in sessions.skip(1)) {
          unawaited(s.start(reuse: first.connection));
        }
      }),
    );
    return toStart.length;
  }

  Future<TerminalSession?> _restoreSsh(ConnectionRepository repo, String? profileId) async {
    final profile = profileId == null ? null : await repo.getById(profileId);
    return profile == null ? null : _createSession(await targetFor(profile));
  }

  Future<TerminalSession?> _restoreEndpoint(EndpointRepository repo, String? endpointId) async {
    final endpoint = endpointId == null ? null : await repo.getById(endpointId);
    return endpoint == null ? null : _createEndpointSession(endpoint);
  }

  static PaneNode _replaceLeaf(PaneNode node, String sessionId, PaneLeaf replacement) => switch (node) {
    PaneLeaf() => node.sessionId == sessionId ? replacement : node,
    PaneSplit() => node.copyWith(
      first: _replaceLeaf(node.first, sessionId, replacement),
      second: _replaceLeaf(node.second, sessionId, replacement),
    ),
  };
}

final workspaceProvider = NotifierProvider<WorkspaceController, WorkspaceState>(WorkspaceController.new);
