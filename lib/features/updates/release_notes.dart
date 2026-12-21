/// The notes of a release as plain lines, for the About page: what changed,
/// without pictures, download tables or install instructions. No I/O.
library;

enum NoteKind { heading, bullet, text }

typedef NoteLine = ({NoteKind kind, String text});

/// Section headings that hold what a release changed. When a release has
/// any of them, only those sections are shown; the rest of its page is the
/// same for every release.
const _changeSections = {"what's new", "what's changed", 'changes', 'highlights', 'fixed', 'added'};

/// [body], the Markdown of a GitHub release, as lines to show.
List<NoteLine> releaseNoteLines(String body) {
  final text = body
      .replaceAll('\r\n', '\n')
      // Pictures and anything else written as HTML: never shown.
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
      .replaceAll(RegExp(r'<img\b[^>]*>', caseSensitive: false), '')
      .replaceAll(RegExp(r'</?[a-zA-Z][^>]*>'), '')
      .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '');

  // Sections by their `##` heading; lines before the first have none.
  final sections = <(String?, List<String>)>[(null, [])];
  for (final line in text.split('\n')) {
    final h = RegExp(r'^##\s+(.*)$').firstMatch(line.trim());
    if (h != null) {
      sections.add((_inline(h.group(1)!), []));
    } else {
      sections.last.$2.add(line);
    }
  }
  bool isChange((String?, List<String>) s) => _changeSections.contains(s.$1?.toLowerCase().trim());
  final kept = sections.any(isChange) ? sections.where(isChange).toList() : sections;
  final several = kept.where((s) => s.$1 != null).length > 1;

  final out = <NoteLine>[];
  for (final (heading, lines) in kept) {
    final body = <NoteLine>[];
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('|') || RegExp(r'^[-*_]{3,}$').hasMatch(line)) continue;
      if (line.toLowerCase().startsWith('**full changelog**')) continue;
      final sub = RegExp(r'^#{1,6}\s+(.*)$').firstMatch(line);
      final bullet = RegExp(r'^(?:[-*+]|\d+\.)\s+(.*)$').firstMatch(line);
      if (sub != null) {
        body.add((kind: NoteKind.heading, text: _inline(sub.group(1)!)));
      } else if (bullet != null) {
        final t = _pullRequestLine(_inline(bullet.group(1)!));
        if (t.isNotEmpty) body.add((kind: NoteKind.bullet, text: t));
      } else {
        final t = _inline(line);
        if (t.isNotEmpty) body.add((kind: NoteKind.text, text: t));
      }
    }
    if (body.isEmpty) continue;
    // One section needs no heading of its own under the version.
    if (heading != null && several) out.add((kind: NoteKind.heading, text: heading));
    out.addAll(body);
  }
  return out;
}

/// Markdown emphasis, code and links as their plain text.
String _inline(String s) => s
    .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1)!)
    .replaceAll(RegExp(r'\*\*|__|`'), '')
    .replaceAllMapped(RegExp(r'(^|\s)[*_]([^*_]+)[*_](?=\s|$|[.,;:!?])'), (m) => '${m.group(1)}${m.group(2)}')
    .trim();

/// GitHub's own lines, `Title by @user in https://…/pull/12`, as the title.
String _pullRequestLine(String s) => s.replaceFirst(RegExp(r'\s+by\s+@[\w-]+\s+in\s+https?://\S+$'), '').trim();
