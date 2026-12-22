// The licence files at the repository root. THIRD_PARTY_NOTICES.txt is made by
// tool/third_party_notices.py; when a test here says it is out of date, run
// `python3 tool/third_party_notices.py` after `flutter pub get`.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// Git may check text files out with CRLF on Windows.
String _read(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');

typedef _LockEntry = ({String version, String source});

/// Every package in pubspec.lock.
Map<String, _LockEntry> _lockEntries() {
  final lock = _read('pubspec.lock');
  final packages = lock.substring(0, lock.indexOf('\nsdks:') + 1);
  final entry = RegExp(r'^  ([a-z0-9_]+):\n((?:    .*\n)+)', multiLine: true);
  return {
    for (final m in entry.allMatches(packages))
      m.group(1)!: (
        version: RegExp(r'^    version: "([^"]+)"$', multiLine: true).firstMatch(m.group(2)!)!.group(1)!,
        source: RegExp(r'^    source: (\S+)$', multiLine: true).firstMatch(m.group(2)!)!.group(1)!,
      ),
  };
}

/// Packages reachable from `dependencies` in pubspec.yaml, leaving out what
/// only `dev_dependencies` bring in (as `flutter pub deps --no-dev` does).
Set<String> _runtimePackages() {
  final file = File('.dart_tool/package_graph.json');
  expect(file.existsSync(), isTrue, reason: 'Run flutter pub get first.');
  final graph = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final packages = {
    for (final p in (graph['packages']! as List<Object?>).cast<Map<String, Object?>>()) p['name']! as String: p,
  };
  final root = packages[(graph['roots']! as List<Object?>).single]!;
  final seen = <String>{};
  final pending = [...(root['dependencies']! as List<Object?>).cast<String>()];
  while (pending.isNotEmpty) {
    final name = pending.removeLast();
    if (seen.add(name)) pending.addAll(((packages[name]!['dependencies'] as List<Object?>?) ?? []).cast<String>());
  }
  return seen;
}

/// Where `flutter pub get` put each package.
Map<String, Directory> _packageDirs() {
  final config = File('.dart_tool/package_config.json');
  final json = jsonDecode(config.readAsStringSync()) as Map<String, Object?>;
  return {
    for (final p in (json['packages']! as List<Object?>).cast<Map<String, Object?>>())
      p['name']! as String: Directory.fromUri(config.absolute.uri.resolve(p['rootUri']! as String)),
  };
}

void main() {
  test('LICENSE is the unmodified Apache License 2.0', () {
    final licence = _read('LICENSE');
    expect(
      licence,
      startsWith('\n                                 Apache License\n                           Version 2.0,'),
    );
    // The canonical text from apache.org, appendix included.
    expect(
      sha256.convert(utf8.encode(licence)).toString(),
      'cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30',
    );
  });

  test('NOTICE names the product, the copyright holder and the third-party notices', () {
    final notice = _read('NOTICE');
    expect(notice, startsWith('handuLINK\nCopyright 2026 Harsh Handoo\n'));
    expect(notice, contains('THIRD_PARTY_NOTICES.txt'));
    expect(notice, contains('Settings > About > Open-source licenses'));
  });

  test('NOTICE repeats the NOTICE file of every runtime package that has one', () {
    // Apache-2.0 section 4(d): a NOTICE that comes with a dependency must be passed on.
    final notice = _read('NOTICE');
    final dirs = _packageDirs();
    final runtime = _runtimePackages();
    final missing = [
      for (final name in runtime)
        if (File('${dirs[name]!.path}/NOTICE').existsSync() && !notice.contains(name)) name,
    ];
    expect(missing, isEmpty, reason: 'Copy these packages\' NOTICE text into NOTICE.');
  });

  test('THIRD_PARTY_NOTICES.txt lists every runtime package in pubspec.lock, and only those', () {
    final lock = _lockEntries();
    final runtime = _runtimePackages();
    final lines = const LineSplitter().convert(_read('THIRD_PARTY_NOTICES.txt'));
    final listed = <String, String>{};
    for (var i = 0; i < lines.length; i++) {
      final m = RegExp(r'^Package: ([a-z0-9_]+) (.+)$').firstMatch(lines[i]);
      if (m == null) continue;
      listed[m.group(1)!] = m.group(2)!;
      expect(lines[i + 1], matches(RegExp(r'^Licence: \S')), reason: '${m.group(1)} has no licence line');
    }
    final wrong = [
      for (final name in runtime)
        if (lock[name] == null)
          '$name is not in pubspec.lock'
        else if (lock[name]!.source == 'sdk'
            ? !(listed[name]?.startsWith('(Flutter SDK ') ?? false)
            : listed[name] != lock[name]!.version)
          '$name ${lock[name]!.version} (listed: ${listed[name]})',
    ];
    expect(wrong, isEmpty, reason: 'Run python3 tool/third_party_notices.py');
    expect(listed.keys.toSet().difference(runtime), isEmpty, reason: 'Listed but no longer a runtime dependency');
  });

  test('THIRD_PARTY_NOTICES.txt gives a path package its own licence and its folder as the source', () {
    // A package kept in this repository (packages/...) is not on pub.dev:
    // tool/third_party_notices.py names its folder and copies its LICENSE,
    // whose copyright lines must reach the file.
    final lock = _lockEntries();
    final dirs = _packageDirs();
    final text = _read('THIRD_PARTY_NOTICES.txt');
    final root = Directory.current.absolute.uri;
    for (final name in _runtimePackages().where((n) => lock[n]?.source == 'path')) {
      final folder = dirs[name]!.absolute.uri
          .toString()
          .replaceFirst(root.toString(), '')
          .replaceAll(RegExp(r'/$'), '');
      expect(
        text,
        contains('Package: $name ${lock[name]!.version}\n'),
        reason: 'Run python3 tool/third_party_notices.py',
      );
      expect(text, contains('Source: $folder in the handuLINK source repository'));
      final licence = File('${dirs[name]!.path}/LICENSE');
      expect(licence.existsSync(), isTrue, reason: '$name needs a LICENSE file');
      for (final line in _read(licence.path).split('\n').where((l) => l.trimLeft().startsWith('Copyright'))) {
        expect(text, contains(line.trim()), reason: '$name: $line');
      }
    }
  });

  test('THIRD_PARTY_NOTICES.txt covers what is shipped but is not a Dart package', () {
    final text = _read('THIRD_PARTY_NOTICES.txt');
    final components = RegExp(
      r'^Component: (.+)$',
      multiLine: true,
    ).allMatches(text).map((m) => m.group(1)!).join('\n');
    for (final name in [
      'IBM Plex',
      'Geist',
      'Lucide',
      'Bootstrap Icons',
      'Radix Icons',
      'Material Icons',
      'dbus',
      'scrypt',
      'SQLite',
      'Microsoft Visual C++',
      'Android',
      'email_validator',
      'phonecodes',
      'AppImage runtime',
    ]) {
      expect(components, contains(name));
    }
    // LGPL-2.1: the AppImage runtime's libfuse comes with its licence and a
    // pointer to the source published with each release.
    expect(text, contains('GNU LESSER GENERAL PUBLIC LICENSE'));
    expect(text, contains('appimage-runtime-source.tar.gz'));
    expect(text, contains('No Dart package is under the GPL, LGPL or AGPL.'));
    expect(text, contains('SIL OPEN FONT LICENSE Version 1.1'));
    expect(text, contains('Will Glozer'));
    // MPL-2.0 section 3.2(a): say where the source of the dbus package is.
    expect(text, contains('https://pub.dev/packages/dbus/versions/${_lockEntries()['dbus']!.version}'));
  });

  test('the Windows and macOS copyright strings match the licence', () {
    expect(
      _read('windows/runner/Runner.rc'),
      contains('VALUE "LegalCopyright", "Copyright (C) 2026 Harsh Handoo" "\\0"'),
    );
    expect(
      _read('macos/Runner/Configs/AppInfo.xcconfig'),
      contains('PRODUCT_COPYRIGHT = Copyright © 2026 Harsh Handoo\n'),
    );
  });

  test('the app shows the Part 2 texts and the NOTICE file, also where no notices file is shipped', () {
    final app = _read('assets/licenses/other_components.txt');
    expect(_read('pubspec.yaml'), contains('    - assets/licenses/other_components.txt'));
    expect(app, startsWith('handuLINK NOTICE file\n\nhanduLINK\nCopyright 2026 Harsh Handoo\n'));
    for (final name in ['Android libraries', 'scrypt', 'SQLite', 'AppImage runtime', 'email_validator', 'phonecodes']) {
      expect(app, contains(name));
    }
    // The fonts have files of their own; not twice.
    expect(app, isNot(contains('IBM Plex Sans and IBM Plex Mono fonts')));
  });

  test('the AppImage runtime pins agree across its scripts', () {
    final fetch = _read('tool/fetch_appimage_tools.sh');
    final source = _read('tool/appimage_runtime_source.sh');
    final commit = RegExp(r'runtime_commit=([0-9a-f]{40})').firstMatch(source)!.group(1)!;
    expect(fetch, contains('type2-runtime/releases/download/20251108/'));
    expect(fetch, contains('(commit ${commit.substring(0, 7)})'));
    expect(source, contains('runtime_release=20251108'));
    expect(_read('THIRD_PARTY_NOTICES.txt'), contains(commit));
  });
}
