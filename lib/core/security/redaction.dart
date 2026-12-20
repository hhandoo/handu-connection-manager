/// Removes secrets from text before it reaches logs, error messages shown
/// to the user, or diagnostic exports.
///
/// Redaction is defence in depth: code must never pass secrets to the logger
/// in the first place. These patterns catch the common accidental cases
/// (a PEM block in an exception message, `password=...` in a URL, etc.).
library;

/// Any armoured private key (PEM, OpenSSH, PGP, SSH.com): from the header to
/// its end marker, or to the end of the text when it was cut off.
final _privateKeyBlock = RegExp(
  r'-{4,5} ?BEGIN [^\r\n-]{0,40}PRIVATE KEY[^\r\n-]{0,40}-{4,5}[\s\S]*?'
  r'(?:-{4,5} ?END [^\r\n-]{0,40}PRIVATE KEY[^\r\n-]{0,40}-{4,5}|$)',
);

/// The private half of a PuTTY key file: its header and the base64 lines.
final _puttyPrivateLines = RegExp(r'Private-Lines:[ \t]*\d*(?:\r?\n[ \t]*[A-Za-z0-9+/=]+[ \t]*(?=\r?\n|$))*');
// Repetitions that a match must look past are bounded (a key goes on for at
// most 80 characters after its secret-sounding word, a URL scheme is at most
// 32 long). Unbounded, a long run of letters, such as a hex dump, costs time
// in the square of its length: seconds for 20 KB.
final _keyValueSecret = RegExp(
  r'''((?:pass(?:word|phrase|wd)?|pwd|secret|token|api[_-]?key|private[_-]?key|access[_-]?key|credentials?)(?:[_.-][A-Za-z0-9_.-]{0,80})?["']?\s*[:=]\s*)(?:"[^"]*"?|'[^']*'?|[^\s"',;&]+)''',
  caseSensitive: false,
);

/// Passwords given as command-line options: `--password X`, a password
/// glued to `-p` for the MySQL tools, and `sshpass -p`.
final _passwordOption = RegExp(
  r'''((?:^|[\s"'])--(?:password|passwd|passphrase|pass|secret|token|api-?key)[ \t]+)(?!-)("[^"]*"?|'[^']*'?|[^\s"']+)''',
  caseSensitive: false,
);
// `-P` is the port for both, so these are case-sensitive.
final _mysqlPassword = RegExp(
  r'''(\b(?:mysql|mariadb)[\w-]{0,20}\b[^\r\n]{0,200}?[ \t]-p)("[^"]*"?|'[^']*'?|[^\s"']+)''',
);
final _sshpass = RegExp(r'''(\bsshpass\b[^\r\n]{0,100}?[ \t]-p[ \t]*)("[^"]*"?|'[^']*'?|[^\s"']+)''');

/// What follows a password prompt, as in `Password for u@h: x` or
/// `[sudo] password for alice: x`.
final _afterPrompt = RegExp(r'(\b(?:password|passphrase) for [^\r\n:]{1,200}:[ \t]*)[^\s]+', caseSensitive: false);

/// Cookie headers: the rest of the line.
final _cookie = RegExp(r'''(\b(?:set-)?cookie["']?[ \t]*:[ \t]*)[^\r\n]+''', caseSensitive: false);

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
  RegExp(r'\b[rs]k_(?:live|test)_[A-Za-z0-9]{10,}'), // Stripe
  RegExp(r'\bnpm_[A-Za-z0-9]{20,}'),
  RegExp(r'\bhv[sbr]\.[A-Za-z0-9_-]{20,}'), // HashiCorp Vault
  RegExp(r'\$(?:1|2[abxy]?|5|6|y|gy|7|sha1|md5)\$[^\s:$]*\$[^\s:]+'), // crypt(3) password hashes
];

// The user may be empty (`redis://:pw@host`) and the password may hold a `/`.
// The lookahead takes the longest run at once, so a failed match does not
// try every shorter one.
final _urlCredentials = RegExp(
  r'([a-z][a-z0-9+.-]{0,31}://[^/\s:@]{0,256}:)(?=([^@\s?#]{1,256}))\2@',
  caseSensitive: false,
);

const redactedMarker = '«redacted»';

String redact(String input) {
  var out = input.replaceAll(_privateKeyBlock, '$redactedMarker(private key)');
  out = out.replaceAll(_puttyPrivateLines, 'Private-Lines: $redactedMarker(private key)');
  for (final re in [_passwordOption, _mysqlPassword, _sshpass]) {
    out = out.replaceAllMapped(re, (m) => '${m.group(1)}$redactedMarker');
  }
  out = out.replaceAllMapped(_afterPrompt, (m) => '${m.group(1)}$redactedMarker');
  out = out.replaceAllMapped(_cookie, (m) => '${m.group(1)}$redactedMarker');
  out = out.replaceAllMapped(_keyValueSecret, (m) => '${m.group(1)}$redactedMarker');
  out = out.replaceAllMapped(_authorization, (m) => '${m.group(1)}$redactedMarker');
  if (out.contains('@')) out = out.replaceAllMapped(_urlCredentials, (m) => '${m.group(1)}$redactedMarker@');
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
