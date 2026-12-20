import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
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

  group('renaming', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('rename'));
    tearDown(() => dir.deleteSync(recursive: true));
    String at(String name) => p.join(dir.path, name);
    List<String> names() => dir.listSync().map((e) => p.basename(e.path)).toList()..sort();

    test('changes the name, and never replaces another item', () async {
      File(at('a.txt')).writeAsStringSync('a');
      File(at('b.txt')).writeAsStringSync('b');
      const local = LocalFileSource();
      await local.rename(at('a.txt'), at('c.txt'));
      expect(names(), ['b.txt', 'c.txt']);
      await expectLater(local.rename(at('c.txt'), at('b.txt')), throwsA(isA<AppException>()));
      expect(File(at('b.txt')).readAsStringSync(), 'b');
    });

    test('changes only the letter case where the file system ignores it', () async {
      File(at('readme.md')).writeAsStringSync('text');
      Directory(at('docs')).createSync();
      const local = _CaseBlindSource();
      await local.rename(at('readme.md'), at('README.md'));
      await local.rename(at('docs'), at('Docs'));
      expect(names(), ['Docs', 'README.md']);
      expect(File(at('README.md')).readAsStringSync(), 'text');
    });

    test('still refuses a different item whose name differs only in case', () async {
      File(at('readme.md')).writeAsStringSync('lower');
      File(at('README.md')).writeAsStringSync('upper');
      await expectLater(
        const _CaseBlindSource().rename(at('readme.md'), at('README.md')),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'README.md already exists.')),
      );
      expect(File(at('README.md')).readAsStringSync(), 'upper');
      expect(File(at('readme.md')).readAsStringSync(), 'lower');
    }, skip: Platform.isLinux ? false : 'needs a file system that tells names apart by case');

    test('refuses a second name of the same file', () async {
      File(at('a')).writeAsStringSync('x');
      expect(Process.runSync('ln', [at('a'), at('b')]).exitCode, 0);
      await expectLater(const LocalFileSource().rename(at('a'), at('b')), throwsA(isA<AppException>()));
      expect(names(), ['a', 'b']);
    }, skip: Platform.isWindows ? 'uses ln' : null);
  });
}

/// This computer's files, seen the way Windows and macOS see theirs by
/// default: "README.md" is found when "readme.md" is there.
class _CaseBlindSource extends LocalFileSource {
  const _CaseBlindSource();

  static String? _onDisk(String path) {
    final dir = Directory(p.dirname(path));
    if (!dir.existsSync()) return null;
    final name = p.basename(path).toLowerCase();
    return dir.listSync().map((e) => e.path).where((e) => p.basename(e).toLowerCase() == name).firstOrNull;
  }

  @override
  Future<bool> exists(String path) async => _onDisk(path) != null;

  @override
  Future<bool> sameEntry(String a, String b) async => _onDisk(a) != null && _onDisk(a) == _onDisk(b);
}
