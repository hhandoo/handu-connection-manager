/// Immutable model of the terminal workspace: tabs, each holding a binary
/// tree of panes. Pure functions only, so layout logic is unit-testable and
/// widgets rebuild from value changes.
library;

enum SplitAxis {
  /// Panes side by side (divider is vertical).
  horizontal,

  /// Panes stacked (divider is horizontal).
  vertical,
}

/// What a pane shows. Saved in the layout; a pane saved before kinds
/// existed has none and is an SSH shell.
enum PaneKind {
  /// A shell on a saved SSH connection ([PaneLeaf.profileId]).
  ssh,

  /// A Telnet line or serial port saved as an endpoint
  /// ([PaneLeaf.endpointId]).
  endpoint;

  static PaneKind fromJson(Object? json) => values.firstWhere((k) => k.name == json, orElse: () => ssh);
}

sealed class PaneNode {
  const PaneNode(this.id);
  final String id;

  Map<String, Object?> toJson();

  static PaneNode? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    switch (json['type']) {
      case 'leaf':
        final id = json['id'];
        final session = json['session'];
        if (id is! String || session is! String) return null;
        final profileId = json['profileId'];
        final endpointId = json['endpointId'];
        return PaneLeaf(
          id,
          session,
          profileId: profileId is String ? profileId : null,
          kind: PaneKind.fromJson(json['kind']),
          endpointId: endpointId is String ? endpointId : null,
        );
      case 'split':
        final a = fromJson(json['first']);
        final b = fromJson(json['second']);
        final id = json['id'];
        if (a == null || b == null || id is! String) return a ?? b;
        return PaneSplit(
          id,
          json['axis'] == 'vertical' ? SplitAxis.vertical : SplitAxis.horizontal,
          a,
          b,
          ratio: ((json['ratio'] as num?)?.toDouble() ?? 0.5).clamp(0.1, 0.9),
        );
    }
    return null;
  }
}

class PaneLeaf extends PaneNode {
  const PaneLeaf(super.id, this.sessionId, {this.profileId, this.kind = PaneKind.ssh, this.endpointId});
  final String sessionId;

  /// Saved profile shown in this pane, used to restore the layout.
  final String? profileId;

  final PaneKind kind;

  /// Saved endpoint shown in this pane when [kind] is [PaneKind.endpoint].
  final String? endpointId;

  /// An SSH pane is written as before, so an older version reads the layout.
  @override
  Map<String, Object?> toJson() => {
    'type': 'leaf',
    'id': id,
    'session': sessionId,
    'profileId': profileId,
    if (kind != PaneKind.ssh) 'kind': kind.name,
    if (endpointId != null) 'endpointId': endpointId,
  };
}

class PaneSplit extends PaneNode {
  const PaneSplit(super.id, this.axis, this.first, this.second, {this.ratio = 0.5});
  final SplitAxis axis;
  final PaneNode first;
  final PaneNode second;

  /// Fraction of space given to [first], clamped to [0.1, 0.9].
  final double ratio;

  PaneSplit copyWith({PaneNode? first, PaneNode? second, double? ratio}) =>
      PaneSplit(id, axis, first ?? this.first, second ?? this.second, ratio: ratio ?? this.ratio);

  @override
  Map<String, Object?> toJson() => {
    'type': 'split',
    'id': id,
    'axis': axis.name,
    'ratio': ratio,
    'first': first.toJson(),
    'second': second.toJson(),
  };
}

class WorkspaceTab {
  const WorkspaceTab({required this.id, required this.root, required this.focusedSessionId, this.customTitle});
  final String id;
  final PaneNode root;
  final String focusedSessionId;
  final String? customTitle;

  WorkspaceTab copyWith({PaneNode? root, String? focusedSessionId, String? Function()? customTitle}) => WorkspaceTab(
    id: id,
    root: root ?? this.root,
    focusedSessionId: focusedSessionId ?? this.focusedSessionId,
    customTitle: customTitle != null ? customTitle() : this.customTitle,
  );

  List<PaneLeaf> get leaves => PaneTree.leaves(root);

  Map<String, Object?> toJson() => {'id': id, 'root': root.toJson(), 'focused': focusedSessionId, 'title': customTitle};
}

class WorkspaceState {
  const WorkspaceState({this.tabs = const [], this.activeTabId});
  final List<WorkspaceTab> tabs;
  final String? activeTabId;

  WorkspaceTab? get activeTab {
    for (final t in tabs) {
      if (t.id == activeTabId) return t;
    }
    return tabs.isEmpty ? null : tabs.last;
  }

  bool get isEmpty => tabs.isEmpty;

  WorkspaceState copyWith({List<WorkspaceTab>? tabs, String? Function()? activeTabId}) =>
      WorkspaceState(tabs: tabs ?? this.tabs, activeTabId: activeTabId != null ? activeTabId() : this.activeTabId);

  Map<String, Object?> toJson() => {'tabs': tabs.map((t) => t.toJson()).toList(), 'active': activeTabId};
}

/// Tree operations.
class PaneTree {
  const PaneTree._();

  static List<PaneLeaf> leaves(PaneNode node) => switch (node) {
    PaneLeaf() => [node],
    PaneSplit(:final first, :final second) => [...leaves(first), ...leaves(second)],
  };

  static bool contains(PaneNode node, String sessionId) => leaves(node).any((l) => l.sessionId == sessionId);

  /// Replaces the leaf showing [sessionId] with a split containing it and
  /// [newLeaf] (placed second: right or below).
  static PaneNode split(PaneNode node, String sessionId, PaneLeaf newLeaf, SplitAxis axis, String splitId) {
    return switch (node) {
      PaneLeaf() when node.sessionId == sessionId => PaneSplit(splitId, axis, node, newLeaf),
      PaneLeaf() => node,
      PaneSplit() => node.copyWith(
        first: split(node.first, sessionId, newLeaf, axis, splitId),
        second: split(node.second, sessionId, newLeaf, axis, splitId),
      ),
    };
  }

  /// Removes the leaf showing [sessionId]; its sibling takes the space.
  /// Returns null if the tree becomes empty.
  static PaneNode? remove(PaneNode node, String sessionId) {
    switch (node) {
      case PaneLeaf():
        return node.sessionId == sessionId ? null : node;
      case PaneSplit():
        final a = remove(node.first, sessionId);
        final b = remove(node.second, sessionId);
        if (a == null) return b;
        if (b == null) return a;
        return node.copyWith(first: a, second: b);
    }
  }

  static PaneNode setRatio(PaneNode node, String splitId, double ratio) => switch (node) {
    PaneLeaf() => node,
    PaneSplit() when node.id == splitId => node.copyWith(ratio: ratio.clamp(0.1, 0.9)),
    PaneSplit() => node.copyWith(
      first: setRatio(node.first, splitId, ratio),
      second: setRatio(node.second, splitId, ratio),
    ),
  };

  /// Leaf after/before [sessionId] in reading order, wrapping around.
  static String neighbour(PaneNode node, String sessionId, {bool forward = true}) {
    final all = leaves(node);
    final i = all.indexWhere((l) => l.sessionId == sessionId);
    if (i < 0 || all.isEmpty) return all.isEmpty ? sessionId : all.first.sessionId;
    final next = (i + (forward ? 1 : -1)) % all.length;
    return all[next < 0 ? next + all.length : next].sessionId;
  }
}
