import 'dart:io';

import 'package:path/path.dart' as p;

import '../../app/configuration/app_identity.dart';

/// On Windows the data folder is named after the product name
/// (`%APPDATA%\<company>\<product>`). Releases up to 0.3.0 used another
/// product name, so their data sits in a sibling folder: this moves it into
/// [current] once, the first time a newer release starts.
///
/// When [current] already holds a database (0.3.1 started there with an
/// empty list), its files are kept in a `set-aside-<time>` folder inside
/// [current] instead of being deleted. Returns whether anything moved.
Future<bool> moveEarlierDataFolder({required Directory earlier, required Directory current, DateTime? now}) async {
  final earlierDb = File(p.join(earlier.path, AppIdentity.databaseFileName));
  if (!earlierDb.existsSync()) return false;
  await current.create(recursive: true);
  if (File(p.join(current.path, AppIdentity.databaseFileName)).existsSync()) {
    final stamp = (now ?? DateTime.now()).toUtc().toIso8601String().replaceAll(RegExp(r'[^0-9]'), '').substring(0, 14);
    final aside = Directory(p.join(current.path, 'set-aside-$stamp'));
    await aside.create();
    for (final e in current.listSync()) {
      if (p.equals(e.path, aside.path) || p.basename(e.path).startsWith('set-aside-')) continue;
      await e.rename(p.join(aside.path, p.basename(e.path)));
    }
  }
  for (final e in earlier.listSync()) {
    await e.rename(p.join(current.path, p.basename(e.path)));
  }
  await earlier.delete();
  return true;
}

/// The folder that releases up to 0.3.0 kept their data in on Windows, next
/// to [current].
Directory earlierWindowsDataFolder(Directory current) =>
    Directory(p.join(p.dirname(current.path), 'Handu Connection Manager'));
