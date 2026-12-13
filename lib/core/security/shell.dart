/// Quoting for values placed into command lines that a shell will parse.
///
/// Every module that builds a remote command from user input or from data a
/// server returned (a service name, a process id, a path, a container name)
/// quotes it with these functions after validating it with `Validators`.
/// Building commands by string interpolation without them is a bug.
library;

final _plain = RegExp(r'^[A-Za-z0-9_@%+=:,./-]+$');

/// Quotes [value] for a POSIX shell (sh, bash, zsh, dash).
///
/// Values made only of safe characters are returned unchanged so commands
/// stay readable; anything else is wrapped in single quotes, inside which a
/// POSIX shell interprets nothing. A single quote is written as `'\''`.
/// NUL cannot be passed in a command line and is rejected.
String shellQuote(String value) {
  _rejectNul(value);
  if (value.isEmpty) return "''";
  if (_plain.hasMatch(value)) return value;
  return "'${value.replaceAll("'", r"'\''")}'";
}

/// Quotes and joins [args] into one POSIX shell command line.
String shellJoin(Iterable<String> args) => args.map(shellQuote).join(' ');

/// Quotes [value] as a PowerShell single-quoted string.
///
/// PowerShell treats the typographic single quotes (U+2018, U+2019, U+201A,
/// U+201B) like `'`, so all of them are doubled, which is how PowerShell
/// escapes a quote inside a single-quoted string. Nothing else is special
/// inside one: no variables, no subexpressions, no backtick escapes.
String powerShellQuote(String value) {
  _rejectNul(value);
  final out = StringBuffer("'");
  for (final rune in value.runes) {
    final c = String.fromCharCode(rune);
    out.write(c);
    if (_powerShellQuotes.contains(rune)) out.write(c);
  }
  out.write("'");
  return out.toString();
}

const _powerShellQuotes = {0x27, 0x2018, 0x2019, 0x201A, 0x201B};

void _rejectNul(String value) {
  if (value.contains('\u0000')) {
    throw ArgumentError.value(value.replaceAll('\u0000', r'\0'), 'value', 'contains a NUL character');
  }
}
