import 'dart:collection';
import 'dart:convert';

import 'package:logging/logging.dart';

import '../security/redaction.dart';
import 'log_file.dart';

/// A structured, redacted log record, kept in memory for the diagnostics
/// screen and diagnostic exports and, when the log file is on, written to it.
class LogEntry {
  LogEntry({
    required this.time,
    required this.level,
    required this.logger,
    required this.message,
    this.error,
    this.stack,
    this.context = const {},
  });

  final DateTime time;
  final Level level;
  final String logger;
  final String message;
  final String? error;

  /// The first frames of the stack trace, for records that carry one.
  final String? stack;
  final Map<String, Object?> context;

  Map<String, Object?> toJson() => {
    'time': time.toUtc().toIso8601String(),
    'level': level.name,
    'logger': logger,
    'message': message,
    if (error != null) 'error': error,
    if (stack != null) 'stack': stack,
    if (context.isNotEmpty) 'context': context,
  };

  /// Reads one line written by [LogFile]; null when it is not a record.
  static LogEntry? tryParse(String line) {
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    if (decoded case {
      'time': final String time,
      'level': final String levelName,
      'logger': final String logger,
      'message': final String message,
    }) {
      final at = DateTime.tryParse(time);
      final level = _levels[levelName];
      if (at == null || level == null) return null;
      return LogEntry(
        time: at.toLocal(),
        level: level,
        logger: logger,
        message: message,
        error: switch (decoded['error']) {
          final String e => e,
          _ => null,
        },
        stack: switch (decoded['stack']) {
          final String st => st,
          _ => null,
        },
        context: switch (decoded['context']) {
          final Map<String, Object?> c => c,
          _ => const {},
        },
      );
    }
    return null;
  }

  static final _levels = {for (final l in Level.LEVELS) l.name: l};

  /// [toString], followed by the stack trace, indented, when there is one.
  String toText() {
    final st = stack;
    if (st == null) return toString();
    return [toString(), for (final line in st.split('\n')) '    $line'].join('\n');
  }

  @override
  String toString() {
    final ctx = context.isEmpty ? '' : ' ${jsonEncode(context)}';
    final err = error == null ? '' : ' error=$error';
    return '${time.toIso8601String()} ${level.name.padRight(7)} [$logger] $message$ctx$err';
  }
}

/// Central logging setup. All records pass through [redact] before they are
/// stored or printed, so an accidental secret in a message never persists.
///
/// Records are kept in memory for this session and, once [attachFile] is
/// called, also written to a [LogFile] in the data folder. Nothing is sent
/// anywhere; a diagnostic report leaves the computer only when the user
/// copies or saves it.
class AppLogging {
  AppLogging._();

  static const _capacity = 2000;

  /// Longest message or error kept; longer ones are cut, with a note.
  static const maxTextLength = 8000;

  /// Longest context value kept.
  static const maxContextValueLength = 2000;

  /// Stack frames kept for a record that has a stack trace.
  static const maxStackLines = 40;

  static final _buffer = ListQueue<LogEntry>(_capacity);
  static bool _initialised = false;
  static DateTime _sessionStart = DateTime.now();
  static LogFile? _file;

  static List<LogEntry> get entries => List.unmodifiable(_buffer);

  /// When logging started in this process. Records in the log file from
  /// before it belong to earlier sessions.
  static DateTime get sessionStart => _sessionStart;

  /// The log file records are being written to, if any.
  static LogFile? get file => _file;

  static void init({Level level = Level.INFO, bool echoToConsole = false}) {
    if (_initialised) return;
    _initialised = true;
    _sessionStart = DateTime.now();
    hierarchicalLoggingEnabled = true;
    Logger.root.level = level;
    Logger.root.onRecord.listen((record) {
      final obj = record.object;
      final ctx = obj is _StructuredMessage ? _redactMap(obj.context) : const <String, Object?>{};
      final entry = LogEntry(
        time: record.time,
        level: record.level,
        logger: record.loggerName,
        message: _clean(record.message),
        error: record.error == null ? null : _clean(record.error.toString()),
        stack: record.stackTrace == null ? null : _stackText(record.stackTrace!),
        context: ctx,
      );
      if (_buffer.length >= _capacity) _buffer.removeFirst();
      _buffer.addLast(entry);
      _file?.write(entry);
      if (echoToConsole) {
        // ignore: avoid_print
        print(entry);
      }
    });
  }

  /// Writes records to [file] from now on. With [includeEarlier], the records
  /// this session already holds go first, so problems at startup, before the
  /// data folder was known, are kept too.
  static Future<void> attachFile(LogFile file, {bool includeEarlier = false}) async {
    if (identical(_file, file) && file.isActive) return;
    if (!identical(_file, file)) await detachFile();
    final earlier = includeEarlier ? List.of(_buffer) : const <LogEntry>[];
    file.onFailure = (problem) =>
        Logger('logging').warn('The log file stopped', context: {'problem': problem, 'path': file.path});
    _file = file;
    final opening = file.open();
    for (final e in earlier) {
      file.write(e);
    }
    await opening;
  }

  /// Stops writing to the log file. Its files are kept.
  static Future<void> detachFile() async {
    final f = _file;
    _file = null;
    await f?.close();
  }

  /// Attaches [file] when [enabled], otherwise detaches whatever is attached.
  static Future<void> useFile(LogFile? file, {required bool enabled}) =>
      enabled && file != null ? attachFile(file) : detachFile();

  /// Cuts [text] to [max] characters, saying how much was left out.
  static String clip(String text, [int max = maxTextLength]) =>
      text.length <= max ? text : '${text.substring(0, max)}… (${text.length - max} more characters)';

  /// Redacts, then clips. Only the start of a huge text is redacted, which
  /// bounds the work; a secret cut there lies far past what [clip] keeps.
  static String _clean(String text, [int max = maxTextLength]) {
    final head = text.length > max * 4 ? text.substring(0, max * 4) : text;
    final cleaned = redact(head);
    if (head.length == text.length) return clip(cleaned, max);
    // Redaction may have shortened the head, but the rest is still left out.
    return cleaned.length <= max
        ? '$cleaned… (${text.length - head.length} more characters)'
        : '${cleaned.substring(0, max)}… (${text.length - max} more characters)';
  }

  static String _stackText(StackTrace stack) {
    final lines = const LineSplitter().convert('$stack').where((l) => l.trim().isNotEmpty).toList();
    final more = lines.length - maxStackLines;
    final kept = lines.take(maxStackLines).join('\n');
    return _clean(more > 0 ? '$kept\n… $more more frames' : kept);
  }

  static Map<String, Object?> _redactMap(Map<String, Object?> input) => {
    for (final e in input.entries)
      e.key: _isSecretKey(e.key)
          ? redactedMarker
          : e.value == null || e.value is num || e.value is bool
          ? e.value
          : _clean('${e.value}', maxContextValueLength),
  };

  static bool _isSecretKey(String key) {
    final k = key.toLowerCase();
    return k.contains('password') ||
        k.contains('passphrase') ||
        k.contains('secret') ||
        k.contains('token') ||
        k.contains('privatekey');
  }

  /// This session's records as text, with stack traces.
  static String exportText() => _buffer.map((e) => e.toText()).join('\n');

  static void clear() => _buffer.clear();
}

/// Logs a message with structured context. Context values whose key names
/// look like secrets are always replaced by a marker.
extension StructuredLogger on Logger {
  void event(String message, [Map<String, Object?> context = const {}]) {
    log(Level.INFO, _StructuredMessage(message, context));
  }

  void warn(String message, {Object? error, Map<String, Object?> context = const {}}) {
    log(Level.WARNING, _StructuredMessage(message, context), error);
  }

  void failure(String message, {Object? error, StackTrace? stackTrace, Map<String, Object?> context = const {}}) {
    log(Level.SEVERE, _StructuredMessage(message, context), error, stackTrace);
  }
}

/// `Logger.log` accepts an object; `record.object` keeps it, `record.message`
/// uses `toString()`. We keep the message as text and context as a map.
class _StructuredMessage {
  _StructuredMessage(this.message, this.context);
  final String message;
  final Map<String, Object?> context;
  @override
  String toString() => message;
}
