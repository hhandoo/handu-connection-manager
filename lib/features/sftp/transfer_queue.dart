import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/security/path_guard.dart';
import '../../domain/entities/activity_event.dart';
import '../activity/activity_recorder.dart';
import '../ssh/ssh_connection.dart';
import 'remote_fs.dart';

final _log = Logger('sftp.transfers');

enum TransferDirection { upload, download }

enum TransferStatus { queued, running, completed, failed, cancelled }

class TransferTask {
  TransferTask({
    required this.id,
    required this.direction,
    required this.localPath,
    required this.remotePath,
    required this.isDirectory,
    required this.connection,
    this.preserveTimestamps = true,
  });

  final String id;
  final TransferDirection direction;
  final String localPath;
  final String remotePath;
  final bool isDirectory;
  final SshConnection connection;

  /// Give each copied file the modification time of its source.
  final bool preserveTimestamps;

  TransferStatus status = TransferStatus.queued;
  int totalBytes = 0;
  int transferredBytes = 0;
  int filesTotal = 0;
  int filesDone = 0;
  String? currentFile;
  String? error;
  DateTime? startedAt;
  DateTime? finishedAt;

  bool _cancelRequested = false;
  Future<void> Function()? _abortCurrent;

  String get name => p.basename(direction == TransferDirection.upload ? localPath : remotePath);
  double get progress => totalBytes == 0 ? (status == TransferStatus.completed ? 1 : 0) : transferredBytes / totalBytes;
  bool get isActive => status == TransferStatus.queued || status == TransferStatus.running;

  double get bytesPerSecond {
    final start = startedAt;
    if (start == null) return 0;
    final end = finishedAt ?? DateTime.now();
    final secs = end.difference(start).inMilliseconds / 1000;
    return secs <= 0 ? 0 : transferredBytes / secs;
  }

  /// Time left at the average speed so far; null until it can be told.
  Duration? get remaining {
    if (status != TransferStatus.running || totalBytes == 0) return null;
    final rate = bytesPerSecond;
    if (rate <= 0) return null;
    final left = (totalBytes - transferredBytes).clamp(0, totalBytes);
    return Duration(milliseconds: (left / rate * 1000).round());
  }

  /// A failed or cancelled transfer can be tried again while its server is
  /// still connected.
  bool get canRetry =>
      (status == TransferStatus.failed || status == TransferStatus.cancelled) && connection.isConnected;
}

/// Queue of SFTP uploads/downloads with progress, cancellation and
/// bounded concurrency. Streams data in chunks (never loads whole files in
/// memory) and writes downloads to a `.part` file that is renamed only on
/// success, so a cancelled or failed download never leaves a truncated file
/// under the real name.
class TransferQueue extends ChangeNotifier {
  TransferQueue({int maxConcurrent = 2, this.activity}) : _maxConcurrent = maxConcurrent.clamp(1, 8);

  int _maxConcurrent;

  /// How many transfers run at once. Raising it starts waiting transfers;
  /// lowering it lets running ones finish.
  int get maxConcurrent => _maxConcurrent;
  set maxConcurrent(int value) {
    final v = value.clamp(1, 8);
    if (v == _maxConcurrent) return;
    _maxConcurrent = v;
    _pump();
  }

  /// Records finished transfers in the local activity history.
  final ActivityRecorder? activity;
  final _tasks = <TransferTask>[];
  int _running = 0;
  Timer? _notifyTimer;
  static const _uuid = Uuid();

  List<TransferTask> get tasks => List.unmodifiable(_tasks);
  List<TransferTask> get active => _tasks.where((t) => t.isActive).toList();
  int get activeCount => _tasks.where((t) => t.isActive).length;

  /// Combined throughput of running transfers, bytes per second.
  double get totalRate =>
      _tasks.where((t) => t.status == TransferStatus.running).fold(0.0, (sum, t) => sum + t.bytesPerSecond);

  TransferTask enqueue({
    required TransferDirection direction,
    required String localPath,
    required String remotePath,
    required bool isDirectory,
    required SshConnection connection,
    bool preserveTimestamps = true,
  }) {
    final task = TransferTask(
      id: _uuid.v4(),
      direction: direction,
      localPath: localPath,
      remotePath: remotePath,
      isDirectory: isDirectory,
      connection: connection,
      preserveTimestamps: preserveTimestamps,
    );
    _tasks.insert(0, task);
    connection.retain();
    notifyListeners();
    _pump();
    return task;
  }

  Future<void> cancel(TransferTask task) async {
    if (!task.isActive) return;
    task._cancelRequested = true;
    if (task.status == TransferStatus.queued) {
      _finish(task, TransferStatus.cancelled);
      return;
    }
    await task._abortCurrent?.call();
  }

  /// Queues [task] again as a new transfer; the old row is replaced.
  TransferTask? retry(TransferTask task) {
    if (!task.canRetry) return null;
    _tasks.remove(task);
    return enqueue(
      direction: task.direction,
      localPath: task.localPath,
      remotePath: task.remotePath,
      isDirectory: task.isDirectory,
      connection: task.connection,
      preserveTimestamps: task.preserveTimestamps,
    );
  }

  void clearFinished() {
    _tasks.removeWhere((t) => !t.isActive);
    notifyListeners();
  }

  void _pump() {
    while (_running < maxConcurrent) {
      final next = _tasks.reversed.where((t) => t.status == TransferStatus.queued).firstOrNull;
      if (next == null) return;
      _running++;
      unawaited(
        _run(next).whenComplete(() {
          _running--;
          _pump();
        }),
      );
    }
  }

  Future<void> _run(TransferTask task) async {
    task.status = TransferStatus.running;
    task.startedAt = DateTime.now();
    notifyListeners();
    try {
      final sftp = await task.connection.sftp();
      final fs = RemoteFs(sftp);
      if (task.direction == TransferDirection.upload) {
        await _upload(task, sftp, fs);
      } else {
        await _download(task, sftp, fs);
      }
      _finish(task, task._cancelRequested ? TransferStatus.cancelled : TransferStatus.completed);
    } on Object catch (e) {
      if (task._cancelRequested) {
        _finish(task, TransferStatus.cancelled);
      } else {
        final failure = AppException.from(
          e,
          action: task.direction == TransferDirection.upload ? 'Upload' : 'Download',
        );
        task.error = failure.message;
        _log.warn('Transfer failed', error: failure.message, context: {'name': task.name});
        _finish(task, TransferStatus.failed);
      }
    }
  }

  void _finish(TransferTask task, TransferStatus status) {
    task.status = status;
    task.finishedAt = DateTime.now();
    task._abortCurrent = null;
    unawaited(task.connection.release());
    notifyListeners();
    unawaited(_record(task));
  }

  Future<void> _record(TransferTask task) async {
    final up = task.direction == TransferDirection.upload;
    final server = task.connection.target.label;
    final outcome = switch (task.status) {
      TransferStatus.completed => ActivityOutcome.success,
      TransferStatus.cancelled => ActivityOutcome.cancelled,
      _ => ActivityOutcome.failure,
    };
    final summary = switch (task.status) {
      TransferStatus.completed => up ? 'Uploaded ${task.name} to $server' : 'Downloaded ${task.name} from $server',
      TransferStatus.cancelled => '${up ? 'Upload' : 'Download'} of ${task.name} cancelled',
      _ => '${up ? 'Upload' : 'Download'} of ${task.name} failed: ${task.error ?? 'unknown error'}',
    };
    final started = task.startedAt;
    await activity?.record(
      ActivityCategory.transfer,
      up ? 'upload' : 'download',
      outcome: outcome,
      summary: summary,
      connectionId: task.connection.target.profileId,
      target: task.remotePath,
      duration: started == null ? null : task.finishedAt?.difference(started),
      details: {'local': task.localPath, 'bytes': task.transferredBytes, if (task.isDirectory) 'files': task.filesDone},
    );
  }

  void _progress() {
    // Throttle UI updates to ~10 per second during heavy transfers.
    _notifyTimer ??= Timer(const Duration(milliseconds: 100), () {
      _notifyTimer = null;
      notifyListeners();
    });
  }

  // ------------------------------------------------------------------ upload

  Future<void> _upload(TransferTask task, SftpClient sftp, RemoteFs fs) async {
    if (!task.isDirectory) {
      final file = File(task.localPath);
      task.totalBytes = await file.length();
      task.filesTotal = 1;
      await _uploadFile(task, sftp, file, task.remotePath, 0);
      task.filesDone = 1;
      return;
    }
    final root = Directory(task.localPath);
    final files = <File>[];
    final dirs = <Directory>[];
    await for (final e in root.list(recursive: true, followLinks: false)) {
      if (e is File) {
        files.add(e);
      } else if (e is Directory) {
        dirs.add(e);
      }
    }
    task.filesTotal = files.length;
    for (final f in files) {
      task.totalBytes += await f.length();
    }
    await fs.mkdirs(task.remotePath);
    dirs.sort((a, b) => a.path.length.compareTo(b.path.length));
    for (final d in dirs) {
      if (task._cancelRequested) return;
      final rel = p.relative(d.path, from: root.path);
      await fs.mkdirs(posix.joinAll([task.remotePath, ...p.split(rel)]));
    }
    var base = 0;
    for (final f in files) {
      if (task._cancelRequested) return;
      final rel = p.relative(f.path, from: root.path);
      final size = await f.length();
      await _uploadFile(task, sftp, f, posix.joinAll([task.remotePath, ...p.split(rel)]), base);
      base += size;
      task.filesDone++;
    }
  }

  Future<void> _uploadFile(TransferTask task, SftpClient sftp, File local, String remote, int base) async {
    task.currentFile = p.basename(local.path);
    final handle = await sftp.open(
      remote,
      mode: SftpFileOpenMode.create | SftpFileOpenMode.write | SftpFileOpenMode.truncate,
    );
    try {
      final writer = handle.write(
        local.openRead().map((c) => c is Uint8List ? c : Uint8List.fromList(c)),
        onProgress: (sent) {
          task.transferredBytes = base + sent;
          _progress();
        },
      );
      task._abortCurrent = writer.abort;
      await writer.done;
    } finally {
      await handle.close();
    }
    if (task._cancelRequested) {
      try {
        await sftp.remove(remote);
      } on Object {
        // Best effort: partial upload left behind if removal fails.
      }
      return;
    }
    if (task.preserveTimestamps) {
      try {
        final st = await local.stat();
        final seconds = st.modified.millisecondsSinceEpoch ~/ 1000;
        await sftp.setStat(remote, SftpFileAttrs(accessTime: seconds, modifyTime: seconds));
      } on Object catch (e) {
        // The file is there; only its time could not be set.
        _log.event('Could not keep a modification time', {'name': posix.basename(remote), 'error': '$e'});
      }
    }
  }

  // ---------------------------------------------------------------- download

  Future<void> _download(TransferTask task, SftpClient sftp, RemoteFs fs) async {
    if (!task.isDirectory) {
      final st = await sftp.stat(task.remotePath);
      task.totalBytes = st.size ?? 0;
      task.filesTotal = 1;
      await _downloadFile(task, sftp, task.remotePath, task.localPath, 0);
      task.filesDone = 1;
      return;
    }
    final files = <(String, String, int)>[];
    Future<void> walk(String remoteDir, String localDir) async {
      await Directory(localDir).create(recursive: true);
      for (final e in await fs.list(remoteDir)) {
        if (task._cancelRequested) return;
        // Names come from the server: never let one leave the target folder.
        final local = PathGuard.child(localDir, e.name);
        if (e.isDirectory && !e.isSymlink) {
          await walk(e.path, local);
        } else if (!e.isDirectory) {
          files.add((e.path, local, e.size ?? 0));
        }
      }
    }

    await walk(task.remotePath, task.localPath);
    task.filesTotal = files.length;
    task.totalBytes = files.fold(0, (s, f) => s + f.$3);
    var base = 0;
    for (final (remote, local, size) in files) {
      if (task._cancelRequested) return;
      await _downloadFile(task, sftp, remote, local, base);
      base += size;
      task.filesDone++;
    }
  }

  Future<void> _downloadFile(TransferTask task, SftpClient sftp, String remote, String local, int base) async {
    task.currentFile = posix.basename(remote);
    int? modified;
    if (task.preserveTimestamps) {
      try {
        modified = (await sftp.stat(remote)).modifyTime;
      } on Object {
        modified = null;
      }
    }
    final partial = File('$local.part');
    final sink = partial.openWrite();
    final handle = await sftp.open(remote, mode: SftpFileOpenMode.read);
    final done = Completer<void>();
    StreamSubscription<Uint8List>? sub;
    var ok = false;
    try {
      sub = handle
          .read(
            onProgress: (read) {
              task.transferredBytes = base + read;
              _progress();
            },
          )
          .listen(
            sink.add,
            onError: (Object e, StackTrace st) {
              if (!done.isCompleted) done.completeError(e, st);
            },
            onDone: () {
              if (!done.isCompleted) done.complete();
            },
            cancelOnError: true,
          );
      task._abortCurrent = () async {
        await sub?.cancel();
        if (!done.isCompleted) done.complete();
      };
      await done.future;
      ok = !task._cancelRequested;
    } finally {
      await sink.close();
      await handle.close();
      if (ok) {
        if (await File(local).exists()) await File(local).delete();
        await partial.rename(local);
        if (modified != null) {
          try {
            await File(local).setLastModified(DateTime.fromMillisecondsSinceEpoch(modified * 1000));
          } on FileSystemException catch (e) {
            _log.event('Could not keep a modification time', {'name': p.basename(local), 'error': e.message});
          }
        }
      } else if (await partial.exists()) {
        await partial.delete();
      }
    }
  }

  @override
  void dispose() {
    _notifyTimer?.cancel();
    for (final t in _tasks.where((t) => t.isActive)) {
      t._cancelRequested = true;
      unawaited(t._abortCurrent?.call());
    }
    super.dispose();
  }
}
