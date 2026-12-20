import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../../app/configuration/app_identity.dart';
import '../../core/logging/app_logger.dart';

final _log = Logger('data_folder');

/// On Windows the data folder is named after the product name
/// (`%APPDATA%\<company>\<product>`). Releases up to 0.3.0 used another
/// product name, so their data sits in a sibling folder: this moves it into
/// [current] once, the first time a newer release starts.
///
/// When [current] already holds a database (0.3.1 started there with an
/// empty list), its files are kept in a `set-aside-<time>` folder inside
/// [current] instead of being deleted. Returns whether anything moved.
///
/// All or nothing: if one entry cannot be moved (a file another program has
/// open, say), every entry already moved goes back and the error is
/// rethrown, so the saved secrets never end up apart from their database.
/// The database moves last, so until everything else has moved it still
/// marks the earlier folder as the one to move. [rename] replaces
/// [FileSystemEntity.rename] in tests.
Future<bool> moveEarlierDataFolder({
  required Directory earlier,
  required Directory current,
  DateTime? now,
  @visibleForTesting Future<FileSystemEntity> Function(FileSystemEntity entity, String to)? rename,
}) async {
  rename ??= (entity, to) => entity.rename(to);
  final earlierDb = File(p.join(earlier.path, AppIdentity.databaseFileName));
  if (!earlierDb.existsSync()) return false;
  await current.create(recursive: true);
  final moved = <(String from, String to)>[];
  Directory? aside;
  Future<void> move(FileSystemEntity e, Directory into) async {
    final to = p.join(into.path, p.basename(e.path));
    await rename!(e, to);
    moved.add((e.path, to));
  }

  try {
    if (File(p.join(current.path, AppIdentity.databaseFileName)).existsSync()) {
      final stamp = (now ?? DateTime.now())
          .toUtc()
          .toIso8601String()
          .replaceAll(RegExp(r'[^0-9]'), '')
          .substring(0, 14);
      aside = Directory(p.join(current.path, 'set-aside-$stamp'));
      await aside.create();
      for (final e in _databaseLast(current.listSync())) {
        if (p.equals(e.path, aside.path) || p.basename(e.path).startsWith('set-aside-')) continue;
        await move(e, aside);
      }
    }
    for (final e in _databaseLast(earlier.listSync())) {
      await move(e, current);
    }
  } on Object {
    await _putBack(moved, aside);
    rethrow;
  }
  await earlier.delete();
  return true;
}

/// Entries in moving order: the database's -wal and -shm files after the
/// others, and the database itself last.
List<FileSystemEntity> _databaseLast(List<FileSystemEntity> entries) {
  const db = AppIdentity.databaseFileName;
  int rank(FileSystemEntity e) {
    final name = p.basename(e.path);
    return name == db ? 2 : (name.startsWith('$db-') ? 1 : 0);
  }

  return [...entries]..sort((a, b) => rank(a).compareTo(rank(b)));
}

Future<void> _putBack(List<(String from, String to)> moved, Directory? aside) async {
  for (final (from, to) in moved.reversed) {
    try {
      final type = FileSystemEntity.typeSync(to, followLinks: false);
      final entity = switch (type) {
        FileSystemEntityType.directory => Directory(to),
        FileSystemEntityType.link => Link(to),
        _ => File(to),
      };
      await entity.rename(from);
    } on FileSystemException catch (e) {
      _log.warn('Could not move an entry back while undoing the data folder move', error: e);
    }
  }
  try {
    if (aside != null && aside.existsSync() && aside.listSync().isEmpty) await aside.delete();
  } on FileSystemException {
    // An empty folder left behind is harmless.
  }
}

/// The folder that releases up to 0.3.0 kept their data in on Windows, next
/// to [current].
Directory earlierWindowsDataFolder(Directory current) =>
    Directory(p.join(p.dirname(current.path), 'Handu Connection Manager'));
