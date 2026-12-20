/// What the app may run on a server without a terminal: the Server Monitor
/// now; runs on several servers, schedules, the local assistant and MCP
/// clients as they arrive. What the user types or pastes into a terminal is
/// not covered: that is theirs.
///
/// Stored per saved connection. Whether a command counts as read-only comes
/// from `CommandPolicy.assess`, which errs towards "changes the system".
enum ExecutionPolicy {
  approval('Ask before changes', 'Commands that may change the system run only after you approve them.'),
  readOnly('Read-only', 'Only commands known to be read-only run; anything else is refused.'),
  off('Off', 'The app runs no commands on this server outside a terminal.');

  const ExecutionPolicy(this.label, this.description);

  final String label;
  final String description;

  /// For new connections, and for ones saved before policies existed.
  static const standard = ExecutionPolicy.approval;

  /// Whether this lets less run than [other].
  bool isStricterThan(ExecutionPolicy other) => _strictness > other._strictness;

  int get _strictness => switch (this) {
    approval => 0,
    readOnly => 1,
    off => 2,
  };

  /// Reads a stored name. A missing one is [standard]; one this version does
  /// not know (written by a newer version) is [off], the safe reading.
  static ExecutionPolicy parse(String? name) {
    if (name == null) return standard;
    for (final p in values) {
      if (p.name == name) return p;
    }
    return off;
  }
}
