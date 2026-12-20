import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_exception.dart';
import '../../core/platform/platform_info.dart';
import '../../core/security/path_guard.dart';
import 'directory_size.dart';
import 'remote_fs.dart';

/// One row in a file pane, local or remote.
class FileEntry {
  const FileEntry({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.isSymlink = false,
    this.size,
    this.modified,
    this.mode,
    this.owner,
    this.group,
  });

  final String name;
  final String path;
  final bool isDirectory;
  final bool isSymlink;
  final int? size;
  final DateTime? modified;
  final int? mode;
  final String? owner;
  final String? group;

  bool get isHidden => name.startsWith('.');
}

/// What a file pane can browse.
abstract interface class FileSource {
  bool get isRemote;
  p.Context get pathContext;
  Future<String> home();

  /// The folder the user may not go above, or null when anything is allowed.
  String? get root;

  /// False when changing permissions makes no sense here.
  bool get hasPermissions;
  Future<List<FileEntry>> list(String dir);
  Future<void> mkdir(String path);
  Future<void> rename(String from, String to);
  Future<void> delete(FileEntry entry);
  Future<void> chmod(String path, int mode);
  Future<bool> exists(String path);

  /// Lists folders for an on-demand size calculation.
  SizeWalkSource get sizeWalker;

  /// Names this source in the size cache: the same folder on two servers
  /// must not share a cached size.
  String get cacheId;
}

class LocalFileSource implements FileSource {
  const LocalFileSource({this.startPath = ''});

  /// Where the pane opens; empty for the home folder. Ignored on Android,
  /// where only the app's own folder is shown. The home folder is used
  /// instead when it is missing or a network path.
  final String startPath;

  @override
  SizeWalkSource get sizeWalker => const LocalSizeWalkSource();

  @override
  String get cacheId => 'local';

  /// On Android the app only shows its own folder: the levels above hold the
  /// database and settings, and other folders are closed to apps.
  @override
  String? get root => PlatformInfo.isAndroid ? PlatformInfo.homeDirectory : null;

  @override
  bool get hasPermissions => !Platform.isWindows && !PlatformInfo.isAndroid;

  @override
  bool get isRemote => false;

  @override
  p.Context get pathContext => p.context;

  @override
  Future<String> home() async {
    // A network path is never touched: on Windows, looking at one sends the
    // user's sign-in to that host.
    if (startPath.isEmpty || PlatformInfo.isAndroid || PathGuard.isNetworkPath(startPath)) {
      return PlatformInfo.homeDirectory;
    }
    final start = p.normalize(startPath);
    return await Directory(start).exists() ? start : PlatformInfo.homeDirectory;
  }

  @override
  Future<List<FileEntry>> list(String dir) async {
    final d = Directory(dir);
    if (!await d.exists()) throw AppException(FailureKind.notFound, 'Folder not found: $dir');
    final result = <FileEntry>[];
    try {
      await for (final e in d.list(followLinks: false)) {
        final isLink = e is Link;
        FileStat stat;
        try {
          stat = isLink ? await FileStat.stat(e.path) : await e.stat();
        } on FileSystemException {
          stat = await e.stat();
        }
        final isDir = stat.type == FileSystemEntityType.directory;
        result.add(
          FileEntry(
            name: p.basename(e.path),
            path: e.path,
            isDirectory: isDir,
            isSymlink: isLink,
            size: isDir ? null : stat.size,
            modified: stat.modified,
            mode: Platform.isWindows ? null : stat.mode & 0x1FF,
          ),
        );
      }
    } on FileSystemException catch (e) {
      throw AppException.from(e, action: 'Listing $dir');
    }
    result.sort(_compare);
    return result;
  }

  @override
  Future<void> mkdir(String path) => _wrap('Creating folder', () => Directory(path).create());

  @override
  Future<void> rename(String from, String to) async {
    if (!await exists(to)) return _move(from, to);
    // Where the file system ignores letter case (Windows and macOS by
    // default), "README.md" is found when "readme.md" is there: then it is
    // the item being renamed, and only its spelling changes.
    if (!await _isRespelling(from, to)) {
      throw AppException(FailureKind.validation, '${p.basename(to)} already exists.');
    }
    // By way of a free name, so that no system takes the target for
    // another item to replace.
    final temp = p.join(p.dirname(from), '.${p.basename(from)}.renaming-${DateTime.now().microsecondsSinceEpoch}');
    if (await exists(temp)) throw AppException(FailureKind.storage, 'Could not rename ${p.basename(from)}; try again.');
    await _move(from, temp);
    try {
      await _move(temp, to);
    } on Object {
      // Back to the old name; the first error is the one to report.
      try {
        await _move(temp, from);
      } on Object {
        // Left under the temporary name, next to where it was.
      }
      rethrow;
    }
  }

  /// Whether [to] is the item at [from] under another spelling: the same
  /// item, while no entry in its folder is spelled exactly as [to]. Two
  /// hard links are the same file too, but each is an entry of its own.
  Future<bool> _isRespelling(String from, String to) async {
    try {
      if (!await sameEntry(from, to)) return false;
      final name = p.basename(to);
      return !await Directory(p.dirname(to)).list().any((e) => p.basename(e.path) == name);
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _move(String from, String to) async {
    final type = await FileSystemEntity.type(from, followLinks: false);
    await _wrap(
      'Renaming',
      () => switch (type) {
        FileSystemEntityType.directory => Directory(from).rename(to),
        FileSystemEntityType.link => Link(from).rename(to),
        _ => File(from).rename(to),
      },
    );
  }

  @override
  Future<void> delete(FileEntry entry) => _wrap('Deleting ${entry.name}', () async {
    if (entry.isSymlink) {
      await Link(entry.path).delete();
    } else if (entry.isDirectory) {
      await Directory(entry.path).delete(recursive: true);
    } else {
      await File(entry.path).delete();
    }
  });

  @override
  Future<void> chmod(String path, int mode) async {
    if (Platform.isWindows) throw AppException(FailureKind.unsupported, 'Permissions are not supported on Windows.');
    final r = await Process.run('chmod', [mode.toRadixString(8), path]);
    if (r.exitCode != 0) throw AppException(FailureKind.storage, 'chmod failed: ${r.stderr}'.trim());
  }

  @override
  Future<bool> exists(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) != FileSystemEntityType.notFound;

  /// Whether [a] and [b] name the same item, links not followed.
  @protected
  @visibleForTesting
  Future<bool> sameEntry(String a, String b) => FileSystemEntity.identical(a, b);

  static Future<T> _wrap<T>(String action, Future<T> Function() body) async {
    try {
      return await body();
    } on Object catch (e) {
      throw AppException.from(e, action: action);
    }
  }
}

class RemoteFileSource implements FileSource {
  RemoteFileSource(this.fs, {this.cacheId = 'remote', this.startPath = ''});
  final RemoteFs fs;

  /// Where the pane opens; empty for the login folder. `~/x` is taken from
  /// the login folder.
  final String startPath;

  @override
  final String cacheId;

  @override
  SizeWalkSource get sizeWalker => SftpSizeWalkSource(fs.client);

  @override
  String? get root => null;

  @override
  bool get hasPermissions => true;

  @override
  bool get isRemote => true;

  @override
  p.Context get pathContext => posix;

  @override
  Future<String> home() async {
    final start = startPath.trim();
    if (start.isEmpty) return fs.home();
    if (start == '~' || start.startsWith('~/')) {
      final home = await fs.home();
      return start == '~' ? home : posix.join(home, start.substring(2));
    }
    return fs.canonical(start);
  }

  @override
  Future<List<FileEntry>> list(String dir) async {
    final entries = await fs.list(dir);
    return [
      for (final e in entries)
        FileEntry(
          name: e.name,
          path: e.path,
          isDirectory: e.isDirectory,
          isSymlink: e.isSymlink,
          size: e.isDirectory ? null : e.size,
          modified: e.modified,
          mode: e.mode == null ? null : e.mode! & 0x1FF,
          owner: e.owner ?? e.uid?.toString(),
          group: e.group ?? e.gid?.toString(),
        ),
    ];
  }

  @override
  Future<void> mkdir(String path) => fs.mkdir(path);

  @override
  Future<void> rename(String from, String to) async {
    if (await exists(to)) throw AppException(FailureKind.validation, '${posix.basename(to)} already exists.');
    await fs.rename(from, to);
  }

  @override
  Future<void> delete(FileEntry entry) async {
    await fs.delete(
      RemoteEntry(name: entry.name, path: entry.path, isDirectory: entry.isDirectory, isSymlink: entry.isSymlink),
    );
  }

  @override
  Future<void> chmod(String path, int mode) => fs.chmod(path, mode);

  @override
  Future<bool> exists(String path) async => await fs.statOrNull(path) != null;
}

int _compare(FileEntry a, FileEntry b) {
  if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
  return a.name.toLowerCase().compareTo(b.name.toLowerCase());
}
