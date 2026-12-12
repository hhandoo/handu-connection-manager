/// Removes secrets from text before it reaches logs, error messages shown
/// to the user, or diagnostic exports.
///
/// Redaction is defence in depth: code must never pass secrets to the logger
/// in the first place. These patterns catch the common accidental cases
/// (a PEM block in an exception message, `password=...` in a URL, etc.).
library;

final _pemBlock = RegExp(r'-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----');
final _pemUnterminated = RegExp(r'-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*');
final _keyValueSecret = RegExp(
  r'''((?:pass(?:word|phrase)?|pwd|secret|token|api[_-]?key|private[_-]?key)["']?\s*[:=]\s*)(?:"[^"]*"?|'[^']*'?|[^\s"',;&]+)''',
  caseSensitive: false,
);
final _urlCredentials = RegExp(r'([a-z][a-z0-9+.-]*://[^/\s:@]+:)[^@\s/]+@', caseSensitive: false);

const redactedMarker = '«redacted»';

String redact(String input) {
  var out = input.replaceAll(_pemBlock, '$redactedMarker(private key)');
  out = out.replaceAll(_pemUnterminated, '$redactedMarker(private key)');
  out = out.replaceAllMapped(_keyValueSecret, (m) => '${m.group(1)}$redactedMarker');
  out = out.replaceAllMapped(_urlCredentials, (m) => '${m.group(1)}$redactedMarker@');
  return out;
}

/// Redacts every occurrence of the given literal secrets, in addition to the
/// pattern-based redaction. Used when an error may echo a value we know.
String redactKnown(String input, Iterable<String?> secrets) {
  var out = input;
  for (final s in secrets) {
    if (s == null || s.length < 3) continue;
    out = out.replaceAll(s, redactedMarker);
  }
  return redact(out);
}
