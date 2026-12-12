/// A `{{name}}` / `{{name:default}}` placeholder in a snippet.
class SnippetPlaceholder {
  const SnippetPlaceholder(this.name, this.defaultValue);
  final String name;
  final String defaultValue;
}

/// Placeholder parsing, substitution and destructive-command detection.
class SnippetTemplate {
  const SnippetTemplate._();

  static final _pattern = RegExp(r'\{\{\s*([A-Za-z_][A-Za-z0-9_.-]*)\s*(?::([^}]*))?\}\}');

  /// Unique placeholders in order of first appearance.
  static List<SnippetPlaceholder> placeholders(String command) {
    final seen = <String>{};
    final result = <SnippetPlaceholder>[];
    for (final m in _pattern.allMatches(command)) {
      final name = m.group(1)!;
      if (seen.add(name)) result.add(SnippetPlaceholder(name, m.group(2)?.trim() ?? ''));
    }
    return result;
  }

  /// Replaces placeholders with [values]; missing values use defaults.
  static String render(String command, Map<String, String> values) {
    return command.replaceAllMapped(_pattern, (m) {
      final name = m.group(1)!;
      return values[name] ?? m.group(2)?.trim() ?? '';
    });
  }

  static final List<(RegExp, String)> _destructive = [
    (RegExp(r'\brm\s+(-[a-zA-Z]*[rf][a-zA-Z]*\s+)+'), 'recursive or forced file deletion (rm -r/-f)'),
    (RegExp(r'\bmkfs(\.\w+)?\b'), 'formats a filesystem (mkfs)'),
    (RegExp(r'\bdd\s+.*\bof='), 'raw disk write (dd of=)'),
    (RegExp(r'>\s*/dev/(sd|nvme|hd|xvd|vd|disk)'), 'writes directly to a block device'),
    (RegExp(r'\b(shutdown|poweroff|halt|reboot)\b'), 'shuts down or reboots the machine'),
    (RegExp(r'\binit\s+[06]\b'), 'changes runlevel to halt/reboot'),
    (RegExp(r'\bdrop\s+(database|table|schema)\b', caseSensitive: false), 'drops a database object'),
    (RegExp(r'\btruncate\s+table\b', caseSensitive: false), 'truncates a database table'),
    (RegExp(r':\(\)\s*\{\s*:\|:&\s*\};:'), 'fork bomb'),
    (RegExp(r'\bchmod\s+(-R\s+)?[0-7]*777\s+/(\s|$)'), 'makes the root filesystem world-writable'),
    (RegExp(r'\bchown\s+-R\s+\S+\s+/(\s|$)'), 'recursively changes ownership of /'),
    (RegExp(r'\b(wipefs|shred|fdisk|parted|sgdisk)\b'), 'modifies or wipes disks/partitions'),
    (RegExp(r'\bgit\s+(push\s+.*--force|reset\s+--hard|clean\s+-[a-z]*f)'), 'discards or overwrites git history'),
    (RegExp(r'\bkubectl\s+delete\b'), 'deletes Kubernetes resources'),
    (RegExp(r'\bdocker\s+(system\s+prune|rm\s+-f|volume\s+rm)'), 'removes Docker data'),
    (RegExp(r'\bsystemctl\s+(stop|disable|mask)\b'), 'stops or disables a service'),
    (RegExp(r'\biptables\s+(-F|--flush)\b'), 'flushes firewall rules'),
  ];

  /// Reasons the command looks destructive; empty when none matched.
  static List<String> destructiveReasons(String command) => [
    for (final (re, reason) in _destructive)
      if (re.hasMatch(command)) reason,
  ];
}
