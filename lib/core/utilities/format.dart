/// Small, dependency-free formatting helpers used across the UI.
library;

String formatBytes(int bytes, {int decimals = 1}) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB', 'PB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : decimals)} ${units[unit]}';
}

/// [n] and the noun that goes with it: `1 connection`, `3 connections`,
/// `0 entries` (with [many] for a plural that is not [one] plus `s`).
String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';

String formatRelative(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.isNegative || diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 365) return '${(diff.inDays / 7).floor()}w ago';
  return '${(diff.inDays / 365).floor()}y ago';
}

String formatDuration(Duration d) {
  if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
  if (d.inMinutes > 0) return '${d.inMinutes}m ${d.inSeconds.remainder(60)}s';
  return '${d.inSeconds}s';
}

/// A response or connect time: `42 ms`, `1.3 s`.
String formatLatency(Duration d) =>
    d.inMilliseconds < 1000 ? '${d.inMilliseconds} ms' : '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';

String formatDateTime(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final l = t.toLocal();
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// Unix permission bits rendered like `ls -l` (e.g. `rwxr-xr--`).
String formatPermissions(int? mode) {
  if (mode == null) return '—';
  const chars = 'rwxrwxrwx';
  final b = StringBuffer();
  for (var i = 0; i < 9; i++) {
    b.write((mode & (1 << (8 - i))) != 0 ? chars[i] : '-');
  }
  return b.toString();
}

String formatOctal(int? mode) => mode == null ? '—' : (mode & 0x1FF).toRadixString(8).padLeft(3, '0');

/// Transfer rate in bytes per second.
String formatRate(double bytesPerSecond) => '${formatBytes(bytesPerSecond.round())}/s';

/// A count or amount, in full below 10,000 and compact above it:
/// `950`, `1,284`, `12.9K`, `4.2M`, `1.3B`.
String formatCount(num value) {
  final v = value.toDouble();
  if (!v.isFinite) return '—';
  final abs = v.abs();
  if (abs >= 10000) {
    const units = [(1e9, 'B'), (1e6, 'M'), (1e3, 'K')];
    for (final (size, suffix) in units) {
      if (abs >= size) {
        final scaled = v / size;
        return '${scaled.abs() >= 100 ? scaled.toStringAsFixed(0) : scaled.toStringAsFixed(1)}$suffix';
      }
    }
  }
  final whole = abs == abs.roundToDouble();
  final digits = whole ? abs.round().toString() : abs.toStringAsFixed(abs >= 100 ? 0 : (abs >= 1 ? 1 : 2));
  final parts = digits.split('.');
  final grouped = parts.first.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '${v < 0 ? '-' : ''}$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
}

/// A percentage: `42%`, `7.5%`, `<1%` for a small non-zero share.
String formatPercent(double percent) {
  if (!percent.isFinite) return '—';
  if (percent > 0 && percent < 0.5) return '<1%';
  final whole = percent == percent.roundToDouble();
  return whole || percent.abs() >= 10 ? '${percent.round()}%' : '${percent.toStringAsFixed(1)}%';
}

/// [path] with the [home] folder at its start written as `~`, so a report
/// does not carry the user's account name. Unchanged when [path] is not
/// inside [home], or [home] is empty or the root. Windows paths compare
/// without regard to case and accept either slash.
String homeShortened(String path, String? home, {bool windows = false}) {
  if (home == null) return path;
  var h = home;
  while (h.length > 1 && (h.endsWith('/') || (windows && h.endsWith(r'\')))) {
    h = h.substring(0, h.length - 1);
  }
  if (h.isEmpty || h == '/' || (windows && RegExp(r'^[A-Za-z]:\\?$').hasMatch(h))) return path;
  if (path.length < h.length) return path;
  final head = path.substring(0, h.length);
  if (windows ? head.toLowerCase() != h.toLowerCase() : head != h) return path;
  if (path.length == h.length) return '~';
  final next = path[h.length];
  if (next != '/' && !(windows && next == r'\')) return path;
  return '~${path.substring(h.length)}';
}

/// [text] with control characters, and the invisible characters that
/// reorder text (bidirectional overrides and isolates), replaced by
/// [replacement].
///
/// For text that came from a server or from other people on it, such as a
/// banner or a process name: it cannot then break a line, move the cursor,
/// or make what is shown read differently from what it is.
String printable(String text, {String replacement = '?'}) => text.replaceAll(_unprintable, replacement);

final _unprintable = RegExp(r'[\x00-\x1f\x7f-\x9f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]');
