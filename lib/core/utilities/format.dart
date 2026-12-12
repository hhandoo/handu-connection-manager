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
