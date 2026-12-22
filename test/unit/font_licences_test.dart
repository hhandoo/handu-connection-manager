import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The fonts shipped with the app (IBM Plex, bundled by the app itself;
/// Geist and the icon fonts from
/// shadcn_flutter, Material Icons from Flutter) have licences that must go
/// with every copy. Flutter collects only each package's root LICENSE, so
/// these are listed under `flutter: licenses:` and end up in the app's
/// open-source licences page.
void main() {
  // Flutter joins licence blocks with this line, then splits each block at
  // its first blank line into package names and text.
  final separator = '\n${'-' * 80}\n';

  List<String> listedLicences() {
    final lines = File('pubspec.yaml').readAsLinesSync();
    final start = lines.indexOf('  licenses:');
    expect(start, isNot(-1), reason: 'pubspec.yaml lists no licences under flutter:');
    return [
      for (final line in lines.skip(start + 1).takeWhile((l) => l.startsWith('    - ') || l.trim().startsWith('#')))
        if (line.startsWith('    - ')) line.substring(6).trim(),
    ];
  }

  test('every bundled font has its licence in the app notices', () {
    final files = listedLicences();
    expect(files, isNotEmpty);
    final names = <String>[];
    final texts = StringBuffer();
    for (final path in files) {
      final file = File(path);
      expect(file.existsSync(), isTrue, reason: path);
      final content = file.readAsStringSync();
      expect(content, isNot(contains('\r')), reason: '$path has Windows line endings');
      for (final block in content.split(separator)) {
        final split = block.indexOf('\n\n');
        expect(split, greaterThan(0), reason: '$path: a block needs names, a blank line, then the licence');
        names.addAll(block.substring(0, split).split('\n'));
        final text = block.substring(split + 2);
        expect(text.trim(), isNotEmpty, reason: path);
        texts.writeln(text);
      }
    }
    final all = texts.toString();
    expect(names, containsAll(['IBM Plex Sans font', 'IBM Plex Mono font']));
    expect(all, contains('IBM Corp'));
    expect(names, containsAll(['Geist font', 'Geist Mono font']));
    expect(all, contains('SIL Open Font License'));
    expect(all, contains('Vercel'));
    expect(names, contains('Lucide icons font'));
    expect(all, contains('ISC License'));
    expect(names, contains('Bootstrap Icons font'));
    expect(all, contains('The Bootstrap Authors'));
    expect(names, contains('Radix Icons font'));
    expect(all, contains('WorkOS'));
    // Flutter bundles this font while pubspec.yaml has uses-material-design.
    expect(names, contains('Material Icons font'));
    expect(all, contains('Attribution 4.0 International'));
  });
}
