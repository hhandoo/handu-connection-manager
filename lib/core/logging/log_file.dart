import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../security/private_files.dart';
import '../security/redaction.dart';
import 'app_logger.dart';

/// What [LogFile.readTail] found.
class LogTail {
  const LogTail(this.entries, {this.unreadable = 0, this.truncated = false});

  static const empty = LogTail([]);

  /// Oldest first.
  final List<LogEntry> entries;

  /// Lines that are not log records: damaged, cut off by a crash, or written
  /// by something else.
  final int unreadable;

  /// Whether older records exist than the ones read.
  final bool truncated;
}

/// Writes the application log to a few size-limited files in the app's data
/// folder, one JSON object per line, so problems from earlier sessions can be
/// looked at and, when the user chooses, exported.
///
/// Records arrive already redacted from [AppLogging]; nothing here uses the
/// network. The current file is [path]; when it would grow past
/// [maxFileBytes] it becomes `<path>.1`, the previous `.1` becomes `.2`, and
/// so on up to [keptFiles] files in all, so the log never takes more than
/// about `maxFileBytes * keptFiles` bytes.
///
/// Writing never throws: the first failure closes the file, is kept in
/// [failure] and is reported once through [onFailure]. Records are written
/// in order through one queue, without blocking the caller.
///
/// On Linux and macOS the folder and each file it starts are made readable by
/// the user alone.
class LogFile {
  LogFile(this.directory, {this.maxFileBytes = 1024 * 1024, this.keptFiles = 3, this.level = Level.INFO})
    : assert(maxFileBytes >= 1024, 'a log file must hold at least a few records'),
      assert(keptFiles >= 1);

  static const folderName = 'logs';
  static const fileName = 'handu-link.log';

  final Directory directory;
  final int maxFileBytes;
  final int keptFiles;

  /// Records below this level stay in memory only.
  final Level level;

  /// Called when writing fails, after the file is closed.
  void Function(String problem)? onFailure;

  /// The queue runs here, whatever zone a caller is in, so a short-lived
  /// zone (a test's fake clock, a request scope) cannot stall it.
  final Zone _zone = Zone.current;

  RandomAccessFile? _file;
  int _size = 0;
  bool _active = false;
  String? _failure;
  Future<void> _queue = Future.value();

  /// The file being written to.
  String get path => p.join(directory.path, fileName);

  /// Whether records are being written (opened and not failed or closed).
  bool get isActive => _active;

  /// Why writing stopped, if it failed.
  String? get failure => _failure;

  String _numbered(int n) => n == 0 ? path : '$path.$n';

  /// Starts writing, creating the folder if needed. A failure is kept in
  /// [failure]; calling this again tries again.
  Future<void> open() {
    _active = true;
    return _serial(() async {
      if (_file == null) await _openFile();
    });
  }

  /// Queues [entry] to be written, if its level is high enough.
  void write(LogEntry entry) {
    if (!_active || entry.level < level) return;
    final bytes = utf8.encode('${jsonEncode(entry.toJson())}\n');
    unawaited(_serial(() => _append(bytes)));
  }

  /// Completes when everything queued so far has been handed to the
  /// operating system.
  Future<void> flush() => _serial(() async {});

  /// Stops writing and closes the file. Records queued before still go in.
  Future<void> close() {
    _active = false;
    return _serial(_closeFile);
  }

  /// The log files that exist, newest first.
  Future<List<File>> existingFiles() => _serial(_existing);

  /// Size of all log files together, in bytes.
  Future<int> totalBytes() => _serial(() async {
    var total = 0;
    for (final f in await _existing()) {
      total += await f.length();
    }
    return total;
  });

  /// Deletes every log file in [directory], including ones left by other
  /// settings of [keptFiles]. If the file was being written, a new one is
  /// started, so this session goes on being logged.
  Future<void> deleteFiles() => _serial(() async {
    final reopen = _file != null;
    await _closeFile();
    try {
      if (await directory.exists()) {
        await for (final entity in directory.list(followLinks: false)) {
          if (entity is File && isLogFileName(p.basename(entity.path))) await entity.delete();
        }
      }
    } finally {
      if (reopen) await _openFile();
    }
  });

  /// Reads the newest records, at most [maxBytes] of the files, oldest
  /// first. Only that much is read, however large the files are.
  Future<LogTail> readTail({int maxBytes = 512 * 1024}) => _serial(() async {
    var budget = maxBytes;
    var unreadable = 0;
    var truncated = false;
    final perFile = <List<LogEntry>>[];
    for (final f in await _existing()) {
      if (budget <= 0) {
        truncated = true;
        break;
      }
      final length = await f.length();
      final start = length > budget ? length - budget : 0;
      budget -= length - start;
      final raf = await f.open();
      final List<int> bytes;
      try {
        await raf.setPosition(start);
        bytes = await raf.read(length - start);
      } finally {
        await raf.close();
      }
      var text = utf8.decode(bytes, allowMalformed: true);
      if (start > 0) {
        // The first line was cut by the budget: drop it, it is not damage.
        truncated = true;
        final newline = text.indexOf('\n');
        text = newline < 0 ? '' : text.substring(newline + 1);
      }
      final entries = <LogEntry>[];
      for (final line in const LineSplitter().convert(text)) {
        if (line.trim().isEmpty) continue;
        final entry = LogEntry.tryParse(line);
        if (entry == null) {
          unreadable++;
        } else {
          entries.add(entry);
        }
      }
      perFile.add(entries);
    }
    return LogTail([for (final list in perFile.reversed) ...list], unreadable: unreadable, truncated: truncated);
  });

  /// Whether [name] is the name of a current or rotated log file.
  static bool isLogFileName(String name) => name == fileName || _rotatedName.hasMatch(name);
  static final _rotatedName = RegExp('^${RegExp.escape(fileName)}\\.[0-9]+\$');

  // ------------------------------------------------------------------ inside

  /// Runs [op] after everything queued before it. Its error goes to its own
  /// caller and does not stop the queue.
  Future<T> _serial<T>(Future<T> Function() op) => _zone.run(() {
    final result = _queue.then((_) => op());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  });

  Future<List<File>> _existing() async => [
    for (var n = 0; n < keptFiles; n++)
      if (await File(_numbered(n)).exists()) File(_numbered(n)),
  ];

  Future<void> _openFile() async {
    try {
      await directory.create(recursive: true);
      final f = await File(path).open(mode: FileMode.writeOnlyAppend);
      await PrivateFiles.restrict([directory.path, path]);
      _size = await f.length();
      _file = f;
      _failure = null;
    } on Object catch (e) {
      await _fail(e);
    }
  }

  Future<void> _closeFile() async {
    final f = _file;
    _file = null;
    if (f == null) return;
    try {
      await f.close();
    } on Object catch (e) {
      await _fail(e);
    }
  }

  Future<void> _append(List<int> bytes) async {
    if (_file == null) return;
    try {
      if (_size > 0 && _size + bytes.length > maxFileBytes) await _rotate();
      await _file!.writeFrom(bytes);
      _size += bytes.length;
    } on Object catch (e) {
      await _fail(e);
    }
  }

  Future<void> _rotate() async {
    await _file!.close();
    _file = null;
    if (keptFiles == 1) {
      await File(path).delete();
    } else {
      for (var n = keptFiles - 1; n >= 1; n--) {
        final from = File(_numbered(n - 1));
        if (!await from.exists()) continue;
        final to = File(_numbered(n));
        // Not every platform replaces an existing file on rename.
        if (await to.exists()) await to.delete();
        await from.rename(to.path);
      }
    }
    _file = await File(path).open(mode: FileMode.writeOnlyAppend);
    await PrivateFiles.restrict([path]);
    _size = 0;
  }

  Future<void> _fail(Object error) async {
    _active = false;
    final f = _file;
    _file = null;
    try {
      await f?.close();
    } on Object {
      // Already failing; the first problem is the one worth reporting.
    }
    final problem = _describe(error);
    _failure = problem;
    onFailure?.call(problem);
  }

  static String _describe(Object error) => redact(switch (error) {
    FileSystemException(:final message, :final path, :final osError) => [
      message,
      if (osError != null && osError.message.isNotEmpty) osError.message,
      if (path != null && path.isNotEmpty) path,
    ].join(': '),
    _ => '$error',
  });
}
