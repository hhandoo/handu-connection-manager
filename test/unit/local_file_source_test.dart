import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/platform/platform_info.dart';
import 'package:handu_link/features/sftp/file_source.dart';
import 'package:path/path.dart' as p;

void main() {
  test('the local side opens at its start folder when it exists', () async {
    final dir = Directory.systemTemp.createTempSync('start');
    addTearDown(() => dir.deleteSync());
    expect(await LocalFileSource(startPath: dir.path).home(), p.normalize(dir.path));
    expect(await const LocalFileSource().home(), PlatformInfo.homeDirectory);
  });

  test('a missing start folder falls back to the home folder', () async {
    final missing = p.join(Directory.systemTemp.path, 'no-such-folder-${DateTime.now().microsecondsSinceEpoch}');
    expect(await LocalFileSource(startPath: missing).home(), PlatformInfo.homeDirectory);
  });

  test('a network start folder falls back to the home folder', () async {
    final dir = Directory.systemTemp.createTempSync('start');
    addTearDown(() => dir.deleteSync());
    for (final path in [
      r'\\attacker\share',
      '//attacker/share',
      r'\??\UNC\attacker\share',
      // An existing folder on Linux and macOS, but a network path on Windows.
      if (!Platform.isWindows) '/${dir.absolute.path}',
    ]) {
      expect(await LocalFileSource(startPath: path).home(), PlatformInfo.homeDirectory, reason: path);
    }
  });
}
