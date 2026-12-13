import 'dart:convert';

import '../../domain/entities/activity_event.dart';

/// Writes activity events to a file the user saves. Events are already
/// redacted when they are recorded.
abstract final class ActivityExport {
  static const _columns = ['time', 'category', 'action', 'outcome', 'server', 'target', 'summary', 'duration_ms'];

  /// CSV (RFC 4180). Cells that a spreadsheet would run as a formula are
  /// prefixed with an apostrophe, since summaries can contain text that came
  /// from a server (file names, messages).
  static String toCsv(List<ActivityEvent> events, {Map<String, String> serverNames = const {}}) {
    final b = StringBuffer()..write('${_columns.join(',')}\r\n');
    for (final e in events) {
      final cells = [
        e.at.toUtc().toIso8601String(),
        e.category.name,
        e.action,
        e.outcome.name,
        e.connectionId == null ? '' : serverNames[e.connectionId] ?? e.connectionId!,
        e.target,
        e.summary,
        e.duration?.inMilliseconds.toString() ?? '',
      ];
      b.write('${cells.map(_cell).join(',')}\r\n');
    }
    return b.toString();
  }

  static String _cell(String value) {
    var v = value;
    if (v.isNotEmpty && '=+-@\t\r'.contains(v[0])) v = "'$v";
    if (v.contains(RegExp('[",\r\n]'))) v = '"${v.replaceAll('"', '""')}"';
    return v;
  }

  static String toJson(List<ActivityEvent> events, {Map<String, String> serverNames = const {}}) =>
      const JsonEncoder.withIndent('  ').convert({
        'format': 'handu-activity',
        'version': 1,
        'events': [
          for (final e in events)
            {
              'time': e.at.toUtc().toIso8601String(),
              'category': e.category.name,
              'action': e.action,
              'outcome': e.outcome.name,
              if (e.connectionId != null) 'server': serverNames[e.connectionId] ?? e.connectionId,
              if (e.target.isNotEmpty) 'target': e.target,
              'summary': e.summary,
              if (e.duration != null) 'durationMs': e.duration!.inMilliseconds,
              if (e.jobId != null) 'jobId': e.jobId,
              if (e.details.isNotEmpty) 'details': e.details,
            },
        ],
      });
}
