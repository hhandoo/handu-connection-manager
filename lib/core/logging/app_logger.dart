import 'dart:collection';
import 'dart:convert';

import 'package:logging/logging.dart';

import '../security/redaction.dart';

/// A structured, redacted log record kept in memory for the diagnostics
/// screen and diagnostic exports.
class LogEntry {
  LogEntry({
    required this.time,
    required this.level,
    required this.logger,
    required this.message,
    this.error,
    this.context = const {},
  });

  final DateTime time;
  final Level level;
  final String logger;
  final String message;
  final String? error;
  final Map<String, Object?> context;

  Map<String, Object?> toJson() => {
    'time': time.toUtc().toIso8601String(),
    'level': level.name,
    'logger': logger,
    'message': message,
    if (error != null) 'error': error,
    if (context.isNotEmpty) 'context': context,
  };

  @override
  String toString() {
    final ctx = context.isEmpty ? '' : ' ${jsonEncode(context)}';
    final err = error == null ? '' : ' error=$error';
    return '${time.toIso8601String()} ${level.name.padRight(7)} [$logger] $message$ctx$err';
  }
}

/// Central logging setup. All records pass through [redact] before they are
/// stored or printed, so an accidental secret in a message never persists.
class AppLogging {
  AppLogging._();

  static const _capacity = 2000;
  static final _buffer = ListQueue<LogEntry>(_capacity);
  static bool _initialised = false;

  static List<LogEntry> get entries => List.unmodifiable(_buffer);

  static void init({Level level = Level.INFO, bool echoToConsole = false}) {
    if (_initialised) return;
    _initialised = true;
    hierarchicalLoggingEnabled = true;
    Logger.root.level = level;
    Logger.root.onRecord.listen((record) {
      final obj = record.object;
      final ctx = obj is _StructuredMessage ? _redactMap(obj.context) : const <String, Object?>{};
      final entry = LogEntry(
        time: record.time,
        level: record.level,
        logger: record.loggerName,
        message: redact(record.message),
        error: record.error == null ? null : redact(record.error.toString()),
        context: ctx,
      );
      if (_buffer.length >= _capacity) _buffer.removeFirst();
      _buffer.addLast(entry);
      if (echoToConsole) {
        // ignore: avoid_print
        print(entry);
      }
    });
  }

  static Map<String, Object?> _redactMap(Map<String, Object?> input) => {
    for (final e in input.entries)
      e.key: _isSecretKey(e.key)
          ? redactedMarker
          : e.value == null || e.value is num || e.value is bool
          ? e.value
          : redact('${e.value}'),
  };

  static bool _isSecretKey(String key) {
    final k = key.toLowerCase();
    return k.contains('password') ||
        k.contains('passphrase') ||
        k.contains('secret') ||
        k.contains('token') ||
        k.contains('privatekey');
  }

  static String exportText() => _buffer.map((e) => e.toString()).join('\n');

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
