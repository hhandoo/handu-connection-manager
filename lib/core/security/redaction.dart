/// Removes secrets from text before it reaches logs, error messages shown
/// to the user, or diagnostic exports.
///
/// Redaction is defence in depth: code must never pass secrets to the logger
/// in the first place. These patterns catch the common accidental cases
/// (a PEM block in an exception message, `password=...` in a URL, etc.).
library;

final _pemBlock = RegExp(r'-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----');
final _pemUnterminated = RegExp(r'-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*');
// Repetitions that a match must look past are bounded (a key goes on for at
// most 80 characters after its secret-sounding word, a URL scheme is at most
// 32 long). Unbounded, a long run of letters, such as a hex dump, costs time
// in the square of its length: seconds for 20 KB.
final _keyValueSecret = RegExp(
  r'''((?:pass(?:word|phrase|wd)?|pwd|secret|token|api[_-]?key|private[_-]?key|access[_-]?key|credentials?)(?:[_.-][A-Za-z0-9_.-]{0,80})?["']?\s*[:=]\s*)(?:"[^"]*"?|'[^']*'?|[^\s"',;&]+)''',
  caseSensitive: false,
);
final _authorization = RegExp(
  r'''(authorization["']?\s*[:=]\s*["']?(?:(?:bearer|basic|token|digest)\s+)?)[^\s"',;]+''',
  caseSensitive: false,
);

/// Formats of well-known tokens and hashes, redacted wherever they appear.
final _knownTokens = [
  RegExp(r'eyJ[A-Za-z0-9_-]{5,}\.eyJ[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]*'), // JSON Web Token
  RegExp(r'\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|glpat-[A-Za-z0-9_-]{20,})'),
  RegExp(r'\b(?:AKIA|ASIA)[A-Z0-9]{16}\b'),
  RegExp(r'\bxox[abprs]-[A-Za-z0-9-]{10,}'),
  RegExp(r'\bsk-(?:proj-|ant-)?[A-Za-z0-9_-]{20,}'),
  RegExp(r'\bAIza[0-9A-Za-z_-]{35}'),
  RegExp(r'\$(?:1|2[abxy]?|5|6|y|gy|7|sha1|md5)\$[^\s:$]*\$[^\s:]+'), // crypt(3) password hashes
];

final _urlCredentials = RegExp(r'([a-z][a-z0-9+.-]{0,31}://[^/\s:@]+:)[^@\s/]+@', caseSensitive: false);

const redactedMarker = '«redacted»';

String redact(String input) {
  var out = input.replaceAll(_pemBlock, '$redactedMarker(private key)');
  out = out.replaceAll(_pemUnterminated, '$redactedMarker(private key)');
  out = out.replaceAllMapped(_keyValueSecret, (m) => '${m.group(1)}$redactedMarker');
  out = out.replaceAllMapped(_authorization, (m) => '${m.group(1)}$redactedMarker');
  out = out.replaceAllMapped(_urlCredentials, (m) => '${m.group(1)}$redactedMarker@');
  for (final re in _knownTokens) {
    out = out.replaceAll(re, redactedMarker);
  }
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
