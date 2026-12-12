/// A folder of connections. Groups nest through [parentId].
class ConnectionGroup {
  const ConnectionGroup({required this.id, required this.name, this.parentId, this.sortOrder = 0, this.color});

  final String id;
  final String name;
  final String? parentId;
  final int sortOrder;

  /// ARGB colour value, or null for the default.
  final int? color;

  ConnectionGroup copyWith({String? name, String? Function()? parentId, int? sortOrder, int? Function()? color}) =>
      ConnectionGroup(
        id: id,
        name: name ?? this.name,
        parentId: parentId != null ? parentId() : this.parentId,
        sortOrder: sortOrder ?? this.sortOrder,
        color: color != null ? color() : this.color,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'parentId': parentId,
    'sortOrder': sortOrder,
    'color': color,
  };

  static ConnectionGroup fromJson(Map<String, Object?> j) => ConnectionGroup(
    id: j['id']! as String,
    name: j['name']! as String,
    parentId: j['parentId'] as String?,
    sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
    color: (j['color'] as num?)?.toInt(),
  );
}

/// Computes the full path ("Prod / EU / Web") of each group and detects
/// cycles so a corrupted parent chain can never hang the UI.
class GroupTree {
  GroupTree(List<ConnectionGroup> groups) : _byId = {for (final g in groups) g.id: g};

  final Map<String, ConnectionGroup> _byId;

  List<ConnectionGroup> ancestors(String groupId) {
    final chain = <ConnectionGroup>[];
    final seen = <String>{};
    String? current = groupId;
    while (current != null && seen.add(current)) {
      final g = _byId[current];
      if (g == null) break;
      chain.insert(0, g);
      current = g.parentId;
    }
    return chain;
  }

  String path(String? groupId) => groupId == null ? '' : ancestors(groupId).map((g) => g.name).join(' / ');

  /// True if making [parentId] the parent of [groupId] would create a cycle.
  bool wouldCycle(String groupId, String? parentId) {
    if (parentId == null) return false;
    if (parentId == groupId) return true;
    return ancestors(parentId).any((g) => g.id == groupId);
  }

  /// All descendants of [groupId] (not including itself).
  Set<String> descendants(String groupId) {
    final result = <String>{};
    var frontier = {groupId};
    while (frontier.isNotEmpty) {
      final next = <String>{};
      for (final g in _byId.values) {
        if (g.parentId != null && frontier.contains(g.parentId) && result.add(g.id)) {
          next.add(g.id);
        }
      }
      frontier = next;
    }
    return result;
  }

  int depth(String groupId) => ancestors(groupId).length - 1;
}
