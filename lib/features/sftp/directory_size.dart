import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_exception.dart';

/// One entry as the size walk sees it: metadata only, links not followed.
class SizeWalkEntry {
  const SizeWalkEntry({required this.name, required this.kind, this.size = 0});
  final String name;
  final SizeWalkKind kind;
  final int size;
}

enum SizeWalkKind { file, directory, symlink, other }

/// Lists one folder for a size walk. Implementations never follow links and
/// never open a file: only the listing's metadata is used.
abstract interface class SizeWalkSource {
  Future<List<SizeWalkEntry>> listForSize(String dir);
  String join(String dir, String name);
}

/// Reads a remote folder over SFTP. One `READDIR` round trip per folder,
/// no `stat` per entry: the listing already carries type and size.
class SftpSizeWalkSource implements SizeWalkSource {
  SftpSizeWalkSource(this.client);
  final SftpClient client;

  @override
  Future<List<SizeWalkEntry>> listForSize(String dir) async {
    final names = await client.listdir(dir);
    return [
      for (final n in names)
        if (n.filename != '.' && n.filename != '..' && !n.filename.contains('/') && n.filename.isNotEmpty)
          SizeWalkEntry(
            name: n.filename,
            kind: n.attr.isSymbolicLink
                ? SizeWalkKind.symlink
                : n.attr.isDirectory
                ? SizeWalkKind.directory
                : n.attr.isFile
                ? SizeWalkKind.file
                : SizeWalkKind.other,
            size: n.attr.size ?? 0,
          ),
    ];
  }

  @override
  String join(String dir, String name) => p.posix.join(dir, name);
}

/// Reads a local folder. `followLinks: false`, so a link is reported as a
/// link and never walked into.
class LocalSizeWalkSource implements SizeWalkSource {
  const LocalSizeWalkSource();

  @override
  Future<List<SizeWalkEntry>> listForSize(String dir) async {
    final out = <SizeWalkEntry>[];
    await for (final e in Directory(dir).list(followLinks: false)) {
      final name = p.basename(e.path);
      if (e is Link) {
        out.add(SizeWalkEntry(name: name, kind: SizeWalkKind.symlink));
      } else if (e is Directory) {
        out.add(SizeWalkEntry(name: name, kind: SizeWalkKind.directory));
      } else if (e is File) {
        int size;
        try {
          size = (await e.stat()).size;
        } on FileSystemException {
          size = 0;
        }
        out.add(SizeWalkEntry(name: name, kind: SizeWalkKind.file, size: size));
      }
    }
    return out;
  }

  @override
  String join(String dir, String name) => p.join(dir, name);
}

enum DirectorySizeStatus {
  running('Calculating'),
  complete('Complete'),

  /// Finished, but some folders could not be read: the total is a lower bound.
  incomplete('Incomplete'),
  cancelled('Cancelled'),
  failed('Failed');

  const DirectorySizeStatus(this.label);
  final String label;

  bool get finished => this != running;
}

/// The progress or result of one calculation.
class DirectorySizeResult {
  const DirectorySizeResult({
    required this.path,
    required this.name,
    required this.status,
    required this.bytes,
    required this.files,
    required this.directories,
    required this.symlinks,
    required this.unreadable,
    required this.elapsed,
    required this.startedAt,
    this.currentPath,
    this.error,
    this.cached = false,
  });

  final String path;
  final String name;
  final DirectorySizeStatus status;
  final int bytes;
  final int files;

  /// Folders inside [path], not counting [path] itself.
  final int directories;

  /// Links found and not followed; their targets are not counted.
  final int symlinks;

  /// Folders that could not be listed (permission denied, vanished).
  final List<String> unreadable;
  final Duration elapsed;
  final DateTime startedAt;

  /// The folder being read while running.
  final String? currentPath;
  final String? error;

  /// True when this result is shown again from the cache, not just measured.
  final bool cached;

  DirectorySizeResult asCached() => DirectorySizeResult(
    path: path,
    name: name,
    status: status,
    bytes: bytes,
    files: files,
    directories: directories,
    symlinks: symlinks,
    unreadable: unreadable,
    elapsed: elapsed,
    startedAt: startedAt,
    error: error,
    cached: true,
  );
}

/// Cancels a running calculation.
class SizeCancellation {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Adds up a folder's contents on request.
///
/// * Metadata only: one listing per folder, no file is opened.
/// * Links are counted and skipped, never followed, so a link loop cannot
///   recurse; a path seen twice is skipped as well, and depth is capped.
/// * A folder that cannot be read is listed in [DirectorySizeResult.unreadable]
///   and the result is marked incomplete, never complete.
/// * Up to [parallel] folders are listed at a time; progress is reported at
///   most every [progressInterval].
class DirectorySizeCalculator {
  DirectorySizeCalculator({
    required this.source,
    this.parallel = 4,
    this.maxDepth = 256,
    this.progressInterval = const Duration(milliseconds: 120),
  });

  final SizeWalkSource source;
  final int parallel;
  final int maxDepth;
  final Duration progressInterval;

  Future<DirectorySizeResult> run(
    String root, {
    required String name,
    SizeCancellation? cancellation,
    void Function(DirectorySizeResult progress)? onProgress,
  }) async {
    final started = DateTime.now();
    final watch = Stopwatch()..start();
    final cancel = cancellation ?? SizeCancellation();
    var bytes = 0;
    var files = 0;
    var dirs = 0;
    var links = 0;
    final unreadable = <String>[];
    final seen = <String>{root};
    final queue = Queue<(String, int)>()..add((root, 0));
    var lastReport = Duration.zero;
    String? current;
    var rootFailed = false;
    Object? rootError;

    DirectorySizeResult snapshot(DirectorySizeStatus status, {String? error}) => DirectorySizeResult(
      path: root,
      name: name,
      status: status,
      bytes: bytes,
      files: files,
      directories: dirs,
      symlinks: links,
      unreadable: List.unmodifiable(unreadable),
      elapsed: watch.elapsed,
      startedAt: started,
      currentPath: status == DirectorySizeStatus.running ? current : null,
      error: error,
    );

    void report() {
      if (onProgress == null) return;
      if (watch.elapsed - lastReport < progressInterval) return;
      lastReport = watch.elapsed;
      onProgress(snapshot(DirectorySizeStatus.running));
    }

    Future<void> visit(String dir, int depth) async {
      current = dir;
      List<SizeWalkEntry> entries;
      try {
        entries = await source.listForSize(dir);
      } on Object catch (e) {
        if (dir == root) {
          rootFailed = true;
          rootError = e;
        } else {
          unreadable.add(dir);
        }
        return;
      }
      for (final e in entries) {
        switch (e.kind) {
          case SizeWalkKind.file:
            files++;
            bytes += e.size;
          case SizeWalkKind.directory:
            final child = source.join(dir, e.name);
            if (depth + 1 > maxDepth || !seen.add(child)) {
              unreadable.add(child);
              continue;
            }
            dirs++;
            queue.add((child, depth + 1));
          case SizeWalkKind.symlink:
            links++;
          case SizeWalkKind.other:
            files++;
            bytes += e.size;
        }
      }
      report();
    }

    final running = <Future<void>>{};
    while ((queue.isNotEmpty || running.isNotEmpty) && !cancel.isCancelled) {
      while (queue.isNotEmpty && running.length < parallel) {
        final (dir, depth) = queue.removeFirst();
        late final Future<void> f;
        f = visit(dir, depth).whenComplete(() => running.remove(f));
        running.add(f);
      }
      if (running.isNotEmpty) await Future.any(running);
    }
    if (running.isNotEmpty) await Future.wait(running);
    watch.stop();

    if (rootFailed) {
      return snapshot(DirectorySizeStatus.failed, error: AppException.from(rootError!).message);
    }
    if (cancel.isCancelled) return snapshot(DirectorySizeStatus.cancelled);
    return snapshot(unreadable.isEmpty ? DirectorySizeStatus.complete : DirectorySizeStatus.incomplete);
  }
}

/// Results kept for this run of the app, by pane source and path. Shown
/// again only with a "cached" label; nothing refreshes them in the
/// background.
class DirectorySizeCache extends Notifier<Map<String, DirectorySizeResult>> {
  @override
  Map<String, DirectorySizeResult> build() => const {};

  static String key(String sourceId, String path) => '$sourceId\u0000$path';

  DirectorySizeResult? lookup(String sourceId, String path) => state[key(sourceId, path)]?.asCached();

  void store(String sourceId, DirectorySizeResult result) {
    // Only a finished measurement is worth keeping; a cancelled one is not.
    if (result.status != DirectorySizeStatus.complete && result.status != DirectorySizeStatus.incomplete) return;
    state = {...state, key(sourceId, result.path): result};
  }

  void forget(String sourceId, String path) {
    final k = key(sourceId, path);
    if (!state.containsKey(k)) return;
    state = {...state}..remove(k);
  }
}

final directorySizeCacheProvider = NotifierProvider<DirectorySizeCache, Map<String, DirectorySizeResult>>(
  DirectorySizeCache.new,
);
