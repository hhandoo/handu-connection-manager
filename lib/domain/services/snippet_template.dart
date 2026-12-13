import '../../core/security/command_policy.dart';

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

  /// Reasons the command looks destructive; empty when none matched.
  /// The rules live in [CommandPolicy], shared with automation, the
  /// assistant and MCP.
  static List<String> destructiveReasons(String command) => CommandPolicy.destructiveReasons(command);
}
