import 'dart:async';
import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../app/providers.dart';
import '../../core/logging/app_logger.dart';
import '../../domain/entities/connection_profile.dart';
import '../ssh/ssh_interaction.dart';
import '../ssh/ssh_target.dart';
import 'terminal_session.dart';
import 'workspace_model.dart';

final _log = Logger('workspace');
const _layoutKey = 'workspace.layout';
const _uuid = Uuid();

/// The UI's [SshInteraction] (dialogs). Overridden in the app; tests can
/// supply scripted implementations.
final sshInteractionProvider = Provider<SshInteraction>((ref) => throw UnimplementedError('provided by the app shell'));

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
    final settings = ref.read(settingsProvider);
    final profile = ref.read(terminalProfileForProvider(target.terminalProfileId));
    final s = TerminalSession(
      id: _uuid.v4(),
      target: target,
      manager: ref.read(connectionManagerProvider),
      interaction: ref.read(sshInteractionProvider),
      scrollback: profile.scrollback,
      autoReconnectAttempts: settings.autoReconnect ? settings.autoReconnectAttempts : 0,
      // Read at each request, so turning the setting off applies at once.
      programsCanSetClipboard: () => ref.read(settingsProvider).programsCanSetClipboard,
    );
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
  TerminalSession openTarget(SshTarget target) {
    final s = _createSession(target);
    final tab = WorkspaceTab(
      id: _uuid.v4(),
      root: PaneLeaf(_uuid.v4(), s.id, profileId: target.profileId),
      focusedSessionId: s.id,
    );
    state = state.copyWith(tabs: [...state.tabs, tab], activeTabId: () => tab.id);
    unawaited(s.start());
    _schedulePersist();
    return s;
  }

  /// Splits the focused pane, opening a second shell on the same SSH
  /// connection (no new authentication) when it is still connected.
  void splitFocused(SplitAxis axis) {
    final tab = state.activeTab;
    final current = focusedSession;
    if (tab == null || current == null) return;
    final s = _createSession(current.target);
    final root = PaneTree.split(
      tab.root,
      current.id,
      PaneLeaf(_uuid.v4(), s.id, profileId: current.target.profileId),
      axis,
      _uuid.v4(),
    );
    _replaceTab(tab.copyWith(root: root, focusedSessionId: s.id));
    unawaited(s.start(reuse: current.connection));
    _schedulePersist();
  }

  /// Opens a new tab on the same connection as the focused session.
  void duplicateFocused() {
    final current = focusedSession;
    if (current == null) return;
    final s = _createSession(current.target);
    final tab = WorkspaceTab(
      id: _uuid.v4(),
      root: PaneLeaf(_uuid.v4(), s.id, profileId: current.target.profileId),
      focusedSessionId: s.id,
    );
    state = state.copyWith(tabs: [...state.tabs, tab], activeTabId: () => tab.id);
    unawaited(s.start(reuse: current.connection));
    _schedulePersist();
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

  Future<bool> hasSavedLayout() async {
    final raw = await ref.read(settingsRepositoryProvider).read(_layoutKey);
    if (raw == null) return false;
    try {
      final tabs = (jsonDecode(raw) as Map<String, Object?>)['tabs'] as List<Object?>?;
      return tabs != null && tabs.isNotEmpty;
    } on Object {
      return false;
    }
  }

  /// Recreates the saved layout, reconnecting each pane that refers to a
  /// saved connection profile. Panes without a profile are dropped.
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
    final tabs = <WorkspaceTab>[];
    final toStart = <TerminalSession>[];
    for (final t in (json['tabs'] as List<Object?>? ?? const [])) {
      if (t is! Map<String, Object?>) continue;
      var root = PaneNode.fromJson(t['root']);
      if (root == null) continue;
      for (final leaf in PaneTree.leaves(root)) {
        final profile = leaf.profileId == null ? null : await repo.getById(leaf.profileId!);
        if (profile == null) {
          root = root == null ? null : PaneTree.remove(root, leaf.sessionId);
          continue;
        }
        final s = _createSession(await targetFor(profile));
        toStart.add(s);
        root = _replaceLeaf(root!, leaf.sessionId, PaneLeaf(_uuid.v4(), s.id, profileId: profile.id));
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
      (byProfile[s.target.profileId!] ??= []).add(s);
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

  static PaneNode _replaceLeaf(PaneNode node, String sessionId, PaneLeaf replacement) => switch (node) {
    PaneLeaf() => node.sessionId == sessionId ? replacement : node,
    PaneSplit() => node.copyWith(
      first: _replaceLeaf(node.first, sessionId, replacement),
      second: _replaceLeaf(node.second, sessionId, replacement),
    ),
  };
}

final workspaceProvider = NotifierProvider<WorkspaceController, WorkspaceState>(WorkspaceController.new);
