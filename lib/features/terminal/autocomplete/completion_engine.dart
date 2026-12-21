import '../../../domain/entities/snippet.dart';
import '../history/command_history_repository.dart';

enum CompletionKind { history, snippet }

/// One suggestion for the command line.
class Completion {
  const Completion._({required this.kind, required this.text, required this.label, this.detail, this.snippet});

  factory Completion.history(HistoryEntry e) => Completion._(
    kind: CompletionKind.history,
    text: e.command,
    label: e.command,
    detail: e.useCount > 1 ? 'used ${e.useCount}×' : null,
  );

  factory Completion.snippet(CommandSnippet s) =>
      Completion._(kind: CompletionKind.snippet, text: s.command, label: s.name, detail: s.command, snippet: s);

  final CompletionKind kind;

  /// The command line this suggestion makes. For a snippet with
  /// placeholders, its template: the placeholders are filled in first.
  final String text;
  final String label;
  final String? detail;
  final CommandSnippet? snippet;

  bool get hasPlaceholders => snippet != null && text.contains('{{');

  /// What is left to type after [input] when this suggestion continues it;
  /// null when it does not start with [input].
  String? suffixAfter(String input) =>
      !hasPlaceholders && text.startsWith(input) && text.length > input.length ? text.substring(input.length) : null;

  @override
  String toString() => 'Completion(${kind.name}: $text)';
}

/// Ranks suggestions for the line being typed. Pure.
///
/// * History first: commands that start with what is typed, the most
///   frequently and recently used first ("frecency").
/// * Then snippets: matched loosely (the letters in order) on their name
///   and command.
/// Multi-line snippets are never offered: inserting one would run its first
/// line. Neither is anything with control characters.
abstract final class CompletionEngine {
  static const defaultLimit = 8;

  static List<Completion> suggest({
    required String input,
    required List<HistoryEntry> history,
    required List<CommandSnippet> snippets,
    required DateTime now,
    int limit = defaultLimit,
  }) {
    final out = <Completion>[];
    final seen = <String>{input};

    final scored = <(HistoryEntry, double)>[];
    for (final e in history) {
      if (!e.command.startsWith(input) || e.command == input || !_insertable(e.command)) continue;
      scored.add((e, frecency(e, now)));
    }
    scored.sort((a, b) {
      final byScore = b.$2.compareTo(a.$2);
      return byScore != 0 ? byScore : b.$1.lastUsedAt.compareTo(a.$1.lastUsedAt);
    });
    for (final (e, _) in scored) {
      if (out.length >= limit) return out;
      if (seen.add(e.command)) out.add(Completion.history(e));
    }

    final query = input.trim().toLowerCase();
    final matches = <(CommandSnippet, int)>[];
    for (final s in snippets) {
      if (!_insertable(s.command)) continue;
      final score = query.isEmpty ? s.useCount : _fuzzy(query, s);
      if (score != null) matches.add((s, score));
    }
    matches.sort((a, b) {
      final byScore = b.$2.compareTo(a.$2);
      return byScore != 0 ? byScore : a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase());
    });
    for (final (s, _) in matches) {
      if (out.length >= limit) break;
      if (seen.add(s.command)) out.add(Completion.snippet(s));
    }
    return out;
  }

  /// Uses weighted by how recent the last one was.
  static double frecency(HistoryEntry e, DateTime now) {
    final age = now.difference(e.lastUsedAt);
    final weight = age < const Duration(hours: 1)
        ? 4.0
        : age < const Duration(days: 1)
        ? 2.0
        : age < const Duration(days: 7)
        ? 1.0
        : age < const Duration(days: 30)
        ? 0.5
        : 0.25;
    return e.useCount * weight;
  }

  /// A single line without control characters (a tab would complete in the
  /// shell).
  static bool _insertable(String text) => !RegExp(r'[\x00-\x1f\x7f]').hasMatch(text);

  /// A score when the letters of [query] appear in order in the snippet's
  /// name or command; null otherwise. A command that starts with the query
  /// scores highest, then a plain substring, then a loose match.
  static int? _fuzzy(String query, CommandSnippet s) {
    final command = s.command.toLowerCase();
    final name = s.name.toLowerCase();
    if (command.startsWith(query)) return 3000 + s.useCount;
    final hay = '$name $command';
    final at = hay.indexOf(query);
    if (at >= 0) return 2000 - at;
    var score = 0;
    var from = 0;
    var last = -2;
    for (final ch in query.split('')) {
      if (ch == ' ') continue;
      final i = hay.indexOf(ch, from);
      if (i < 0) return null;
      score += i == last + 1 ? 8 : 1;
      if (i == 0 || hay[i - 1] == ' ') score += 5;
      last = i;
      from = i + 1;
    }
    return score;
  }
}
