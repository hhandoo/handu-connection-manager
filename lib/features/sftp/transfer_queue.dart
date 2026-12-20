import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/security/path_guard.dart';
import '../../core/security/private_files.dart';
import '../../core/utilities/format.dart';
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

  /// Remote paths left out of a folder download, with why, shown with the
  /// result: entries that are not regular files (devices, pipes, sockets),
  /// names this computer cannot use, and names that this computer's file
  /// system takes for one already saved by the same download.
  final skipped = <({String path, String reason})>[];

  /// The reason given for an entry that is not a regular file.
  static const notRegularFile = 'not a regular file';

  /// "skipped 2 special files", "skipped 3 items", or null when nothing was
  /// skipped.
  String? get skippedNote {
    final n = skipped.length;
    if (n == 0) return null;
    final special = skipped.every((s) => s.reason == notRegularFile);
    return 'skipped $n ${special ? 'special file' : 'item'}${n == 1 ? '' : 's'}';
  }

  /// A line for each skipped entry, its name and why; the first [limit].
  String skippedDetails({int limit = 12}) => [
    for (final s in skipped.take(limit)) '${printable(posix.basename(s.path))}: ${s.reason}',
    if (skipped.length > limit) 'and ${skipped.length - limit} more',
  ].join('\n');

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
  TransferQueue({
    int maxConcurrent = 2,
    this.activity,
    this.maxDepth = 64,
    this.maxEntries = 100000,
    p.Context? localContext,
    bool? keepPrivateModes,
  }) : _maxConcurrent = maxConcurrent.clamp(1, 8),
       localContext = localContext ?? p.context,
       keepPrivateModes = keepPrivateModes ?? PrivateFiles.applies;

  /// The rules for file names on this computer; another system's in tests.
  final p.Context localContext;

  /// Whether a file only its owner may read stays so when copied. Only where
  /// file modes mean something on this computer: Linux and macOS.
  final bool keepPrivateModes;

  /// How deep a folder transfer may go below the folder being copied.
  final int maxDepth;

  /// How many files and folders a folder transfer may hold in all.
  final int maxEntries;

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

  int _uploadsCompleted = 0;
  int _downloadsCompleted = 0;

  /// How many uploads have completed since the queue was made. It only grows,
  /// so a listener can tell a new completion from a cleared list.
  int get uploadsCompleted => _uploadsCompleted;

  /// How many downloads have completed since the queue was made.
  int get downloadsCompleted => _downloadsCompleted;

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
    if (status == TransferStatus.completed) {
      if (task.direction == TransferDirection.upload) {
        _uploadsCompleted++;
      } else {
        _downloadsCompleted++;
      }
    }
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
      TransferStatus.completed =>
        up
            ? 'Uploaded ${task.name} to $server'
            : 'Downloaded ${task.name} from $server'
                  '${task.skippedNote == null ? '' : ' (${task.skippedNote})'}',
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
      details: {
        'local': task.localPath,
        'bytes': task.transferredBytes,
        if (task.isDirectory) 'files': task.filesDone,
        if (task.skipped.isNotEmpty) 'skipped': task.skipped.length,
      },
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
    var count = 0;
    await for (final e in root.list(recursive: true, followLinks: false)) {
      if (++count > maxEntries) throw _tooMany();
      if (e is File) {
        files.add(e);
      } else if (e is Directory) {
        if (p.split(p.relative(e.path, from: root.path)).length > maxDepth) throw _tooDeep();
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
    final mode = (await local.stat()).mode;
    // Only a file this upload creates: one that is there keeps its mode, as
    // with OpenSSH. The server would make it readable by everyone else.
    final private = keepPrivateModes && _isPrivate(mode) && !await _remoteExists(sftp, remote);
    final handle = await sftp.open(
      remote,
      mode: SftpFileOpenMode.create | SftpFileOpenMode.write | SftpFileOpenMode.truncate,
    );
    try {
      if (private) {
        try {
          // Before any data is written. Owner bits only: never more access.
          await handle.setStat(SftpFileAttrs(mode: SftpFileMode.value(mode & 0x1C0)));
        } on Object catch (e) {
          _log.warn('Could not keep a file private', error: '$e', context: {'name': posix.basename(remote)});
        }
      }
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
      if (!_isRegularFile(st)) {
        throw AppException(FailureKind.validation, 'Not downloaded: ${task.name} is not a regular file.');
      }
      task.totalBytes = st.size ?? 0;
      task.filesTotal = 1;
      final private = keepPrivateModes && _isPrivate(st.mode?.value);
      await _downloadFile(task, sftp, task.remotePath, task.localPath, 0, st, restrictNow: private);
      task.filesDone = 1;
      return;
    }
    final files = <({String remote, String local, int listed, bool existed, bool inPrivateDir})>[];
    // Folders this download makes for folders only their owner may open on
    // the server. Nobody else can read what arrives in them, so the files
    // inside are made private together at the end: chmod is a process of
    // its own, too slow to run for each of thousands of files.
    final privateDirs = <String>[];
    var count = 0;
    Future<void> walk(String remoteDir, String localDir, int depth, {required bool existed, int? mode}) async {
      if (depth > maxDepth) throw _tooDeep();
      await _refuseLink(localDir);
      await Directory(localDir).create(recursive: true);
      final private = keepPrivateModes && !existed && _isPrivate(mode);
      if (private) privateDirs.add(localDir);
      // In name order, so which of two names this computer takes for one is
      // kept does not depend on how the server happened to list them.
      final entries = [...await fs.list(remoteDir)]..sort((a, b) => a.name.compareTo(b.name));
      count += entries.length;
      if (count > maxEntries) throw _tooMany();
      final children = <(RemoteEntry, String, bool)>[];
      for (final e in entries) {
        if (task._cancelRequested) return;
        final String local;
        try {
          // Names come from the server: never let one leave the target folder.
          local = PathGuard.child(localDir, e.name, context: localContext);
        } on AppException catch (err) {
          // A name this computer cannot take, such as "aux.c" on Windows:
          // left out, and the rest of the folder still comes.
          _skip(task, e.path, PathGuard.entryNameError(e.name, context: localContext) ?? err.message);
          continue;
        }
        // Asked before anything is made here, so that a name landing on
        // something this download made under another name is noticed. In a
        // folder that was not there before, nothing was.
        children.add((e, local, existed && await localExists(local)));
      }
      for (final (e, local, was) in children) {
        if (task._cancelRequested) return;
        if (e.isDirectory && !e.isSymlink) {
          await walk(e.path, local, depth + 1, existed: was, mode: e.mode);
        } else if (!e.isDirectory) {
          files.add((remote: e.path, local: local, listed: e.size ?? 0, existed: was, inPrivateDir: private));
        }
      }
    }

    final rootMode = keepPrivateModes ? (await sftp.stat(task.remotePath)).mode?.value : null;
    await walk(task.remotePath, task.localPath, 0, existed: await localExists(task.localPath), mode: rootMode);
    // Before any file arrives in them.
    await _restrictAll(privateDirs);
    task.filesTotal = files.length;
    task.totalBytes = files.fold(0, (s, f) => s + f.listed);
    var base = 0;
    final restrictLater = <String>[];
    try {
      for (final f in files) {
        if (task._cancelRequested) return;
        // Links are followed, so this is what would be read.
        final st = await sftp.stat(f.remote);
        if (!_isRegularFile(st)) {
          // A device, pipe or socket: reading one may never end or never start.
          task.skipped.add((path: f.remote, reason: TransferTask.notRegularFile));
          task.filesTotal--;
          task.totalBytes -= f.listed;
          _log.warn('Skipped an entry that is not a regular file', context: {'name': posix.basename(f.remote)});
          continue;
        }
        if (!f.existed && await localExists(f.local)) {
          // Nothing was there when the folder was listed: another name from
          // this download was saved there, as this computer's file system
          // does not tell the two apart (letter case, or accents written
          // another way). Never replaced without a word.
          _skip(task, f.remote, 'another file of this download has the same name on this computer');
          task.filesTotal--;
          task.totalBytes -= f.listed;
          continue;
        }
        // A link is listed with its own size, not its target's.
        final size = st.size ?? 0;
        task.totalBytes += size - f.listed;
        final private = keepPrivateModes && _isPrivate(st.mode?.value);
        final saved = await _downloadFile(
          task,
          sftp,
          f.remote,
          f.local,
          base,
          st,
          restrictNow: private && !f.inPrivateDir,
        );
        if (saved && private && f.inPrivateDir) restrictLater.add(f.local);
        base += size;
        task.filesDone++;
      }
    } finally {
      await _restrictAll(restrictLater);
    }
  }

  void _skip(TransferTask task, String remote, String reason) {
    task.skipped.add((path: remote, reason: reason));
    _log.warn('Skipped an entry', context: {'name': printable(posix.basename(remote)), 'reason': reason});
  }

  /// Makes [paths] private with a few processes, not one each; each is
  /// given a bounded number of paths so its command line stays short.
  Future<void> _restrictAll(List<String> paths) async {
    for (var i = 0; i < paths.length; i += 200) {
      await restrict(paths.sublist(i, min(i + 200, paths.length)));
    }
  }

  /// Whether a mode gives nothing to the group or to others.
  static bool _isPrivate(int? mode) => mode != null && mode & 0x3F == 0;

  /// Whether [path] is on the server; when that cannot be told, taken as
  /// yes, so that its mode is left alone.
  static Future<bool> _remoteExists(SftpClient sftp, String path) async {
    try {
      await sftp.stat(path);
      return true;
    } on Object catch (e) {
      return e is! SftpStatusError || e.code != SftpStatusCode.noSuchFile;
    }
  }

  /// Regular files are downloaded; so is a file of unknown type, from a
  /// server that does not send it. Reading stops at the stat'd size anyway.
  static bool _isRegularFile(SftpFileAttrs st) {
    final type = st.mode?.type;
    return type == null || type == SftpFileType.regularFile || type == SftpFileType.unknown;
  }

  /// Refuses to write through a link already at [path]: it could point
  /// anywhere, such as a file elsewhere in the user's home folder.
  static Future<void> _refuseLink(String path) async {
    if (await FileSystemEntity.type(path, followLinks: false) == FileSystemEntityType.link) {
      throw AppException(
        FailureKind.validation,
        'Not written: ${p.basename(path)} is a link.',
        hint: 'Downloads never write through links. Remove the link or choose another folder.',
      );
    }
  }

  AppException _tooDeep() => AppException(
    FailureKind.validation,
    'Stopped: folders are nested more than $maxDepth levels deep.',
    hint: 'Transfer a folder further down instead.',
  );

  AppException _tooMany() => AppException(
    FailureKind.validation,
    'Stopped: the folder holds more than ${formatCount(maxEntries)} items.',
    hint: 'Transfer smaller folders one at a time.',
  );

  /// Downloads the regular file [remote], whose stat (links followed) is
  /// [attrs]. Reads no more than the stat'd size, so a file that never ends
  /// cannot fill the disk. With [restrictNow], the file is made private
  /// before any data is written. Returns whether the file was saved.
  Future<bool> _downloadFile(
    TransferTask task,
    SftpClient sftp,
    String remote,
    String local,
    int base,
    SftpFileAttrs attrs, {
    required bool restrictNow,
  }) async {
    task.currentFile = posix.basename(remote);
    final size = attrs.size;
    if (size == null) {
      throw AppException(FailureKind.sftp, 'The server did not give the size of ${posix.basename(remote)}.');
    }
    final modified = task.preserveTimestamps ? attrs.modifyTime : null;
    final partial = File('$local.part');
    await _refuseLink(local);
    await _refuseLink(partial.path);
    // Left behind by an earlier download that did not finish.
    if (await FileSystemEntity.type(partial.path, followLinks: false) == FileSystemEntityType.file) {
      await partial.delete();
    }
    // Exclusive: fails on anything that appeared there since the checks
    // above, a link included, rather than writing through it.
    await partial.create(exclusive: true);
    if (restrictNow) await restrict([partial.path]);
    final sink = partial.openWrite();
    SftpFile? handle;
    final done = Completer<void>();
    StreamSubscription<Uint8List>? sub;
    var ok = false;
    try {
      handle = await sftp.open(remote, mode: SftpFileOpenMode.read);
      sub = handle
          .read(
            length: size,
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
      await handle?.close();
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
    return ok;
  }

  /// Whether anything is at [path] on this computer, links not followed.
  @protected
  @visibleForTesting
  Future<bool> localExists(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) != FileSystemEntityType.notFound;

  /// Makes [paths] on this computer readable by the user alone.
  @protected
  @visibleForTesting
  Future<void> restrict(List<String> paths) => PrivateFiles.restrict(paths);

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
