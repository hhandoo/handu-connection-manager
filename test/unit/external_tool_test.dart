import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/core/platform/external_tool.dart';

void main() {
  ExternalToolLocator locator(
    HostOs os, {
    Set<String> files = const {},
    Map<String, String>? env,
    Map<String, String> overrides = const {},
  }) => ExternalToolLocator(
    os: os,
    environment: env ?? {'PATH': '/usr/bin:/bin', 'HOME': '/home/me'},
    fileExists: files.contains,
    overrides: overrides,
  );

  group('search', () {
    test('PATH first, then the usual install directories', () {
      final l = locator(
        HostOs.linux,
        files: {'/home/me/.local/bin/ansible-playbook', '/snap/bin/doctl', '/usr/bin/aws'},
      );
      expect(l.locate(ExternalTool.aws).path, '/usr/bin/aws');
      expect(l.locate(ExternalTool.aws).source, ToolSource.path);
      expect(l.locate(ExternalTool.ansiblePlaybook).path, '/home/me/.local/bin/ansible-playbook');
      expect(l.locate(ExternalTool.ansiblePlaybook).source, ToolSource.extraDirectory);
      expect(l.locate(ExternalTool.doctl).path, '/snap/bin/doctl');
      expect(l.locate(ExternalTool.az).found, isFalse);
    });

    test('each system gets its own extra directories', () {
      expect(locator(HostOs.macos).extraDirectories, [
        '/opt/homebrew/bin',
        '/usr/local/bin',
        '/opt/local/bin',
        '/home/me/.local/bin',
      ]);
      expect(locator(HostOs.linux).extraDirectories, ['/usr/local/bin', '/home/me/.local/bin', '/snap/bin']);
      expect(locator(HostOs.windows, env: {'Path': r'C:\x'}).extraDirectories, isEmpty);
      expect(locator(HostOs.android).extraDirectories, isEmpty);
    });

    test('Windows finds az.cmd through PATHEXT', () {
      final l = locator(
        HostOs.windows,
        env: {'Path': r'C:\Windows;C:\Program Files\Azure\bin', 'PATHEXT': '.EXE;.CMD'},
        files: {r'C:\Program Files\Azure\bin\az.cmd'},
      );
      expect(l.locate(ExternalTool.az).path, r'C:\Program Files\Azure\bin\az.cmd');
    });

    test('Windows skips a file without a PATHEXT extension next to the program', () {
      // The Azure CLI installs a bash script "az" beside "az.cmd".
      const dir = r'C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin';
      final l = locator(
        HostOs.windows,
        env: {'Path': dir, 'PATHEXT': '.COM;.EXE;.BAT;.CMD'},
        files: {'$dir\\az', '$dir\\az.cmd'},
      );
      expect(l.locate(ExternalTool.az).path, '$dir\\az.cmd');
      expect(l.findExecutable('az.cmd'), '$dir\\az.cmd', reason: 'a name with its extension is found as it is');
      final only = locator(HostOs.windows, env: {'Path': dir}, files: {'$dir\\az'});
      expect(only.locate(ExternalTool.az).found, isFalse);
    });
  });

  group('saved paths', () {
    test('a saved path wins over PATH', () {
      final l = locator(HostOs.linux, files: {'/usr/bin/aws', '/opt/aws/aws'}, overrides: {'aws': '/opt/aws/aws'});
      expect(l.locate(ExternalTool.aws).path, '/opt/aws/aws');
      expect(l.locate(ExternalTool.aws).source, ToolSource.override);
    });

    test('a bad saved path is reported, not replaced by another copy', () {
      final missing = locator(HostOs.linux, files: {'/usr/bin/aws'}, overrides: {'aws': '/opt/gone/aws'});
      expect(missing.locate(ExternalTool.aws).found, isFalse);
      expect(missing.locate(ExternalTool.aws).problem, contains('does not exist'));
      final relative = locator(HostOs.linux, files: {'/usr/bin/aws', 'aws'}, overrides: {'aws': 'aws'});
      expect(relative.locate(ExternalTool.aws).found, isFalse);
      expect(relative.locate(ExternalTool.aws).problem, contains('full path'));
    });

    test('validation needs a full path without line breaks', () {
      final l = locator(HostOs.linux);
      expect(l.validateOverride(''), isNull);
      expect(l.validateOverride('/usr/local/bin/aws'), isNull);
      expect(l.validateOverride('bin/aws'), isNotNull);
      expect(l.validateOverride('/usr/bin/aws\n--debug'), isNotNull);
      final w = locator(HostOs.windows, env: {'Path': ''});
      expect(w.validateOverride(r'C:\Tools\aws.exe'), isNull);
      expect(w.validateOverride(r'\Tools\aws.exe'), isNotNull);
      expect(w.validateOverride(r'\\server\share\az.cmd'), isNull);
      // A space at the end is trimmed before the path is used.
      for (final ambiguous in [r'C:\Tools\az.cmd.', r'C:\Tools\az.cmd. ', r'C:\Tools\az.exe:x']) {
        expect(w.validateOverride(ambiguous), isNotNull, reason: ambiguous);
      }
    });
  });

  group('environment', () {
    test('AppImage variables and paths inside the AppImage are removed', () {
      final clean = ExternalToolLocator.cleanEnvironment({
        'APPDIR': '/tmp/.mount_handuX',
        'APPIMAGE': '/home/me/handu.AppImage',
        'ARGV0': 'handu',
        'OWD': '/home/me',
        'LD_LIBRARY_PATH': '/tmp/.mount_handuX/usr/lib:/opt/lib',
        'GDK_PIXBUF_MODULE_FILE': '/tmp/.mount_handuX/loaders.cache',
        'PATH': '/tmp/.mount_handuX/usr/bin:/usr/bin',
        'HOME': '/home/me',
        // Only the exact mount, not a sibling with the same prefix.
        'OTHER': '/tmp/.mount_handuXY/lib',
      });
      expect(clean, {
        'LD_LIBRARY_PATH': '/opt/lib',
        'PATH': '/usr/bin',
        'HOME': '/home/me',
        'OTHER': '/tmp/.mount_handuXY/lib',
      });
    });

    test('outside an AppImage only the named variables go', () {
      final clean = ExternalToolLocator.cleanEnvironment({
        'LD_LIBRARY_PATH': '/opt/lib',
        'OWD': '/x',
        'PATH': '/usr/bin',
      });
      expect(clean, {'LD_LIBRARY_PATH': '/opt/lib', 'PATH': '/usr/bin'});
    });

    test('a tool gets the extra directories on PATH and its quiet settings', () {
      final env = locator(
        HostOs.macos,
        env: {'PATH': '/usr/bin:/bin', 'HOME': '/Users/me', 'APPDIR': '/x/y'},
      ).environmentFor(ExternalTool.az);
      expect(env['PATH'], '/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin:/opt/local/bin:/Users/me/.local/bin');
      expect(env['AZURE_CORE_COLLECT_TELEMETRY'], 'false');
      expect(env['DO_NOT_TRACK'], '1');
      expect(env.containsKey('APPDIR'), isFalse);
      final aws = locator(HostOs.linux).environmentFor(ExternalTool.aws);
      // A pager would wait for a key press.
      expect(aws['AWS_PAGER'], '');
    });
  });

  test('tool names are valid settings keys', () {
    for (final t in ExternalTool.values) {
      expect(RegExp(r'^[a-z0-9][a-z0-9_-]{0,31}$').hasMatch(t.program), isTrue, reason: t.program);
      expect(ExternalTool.byProgram(t.program), t);
    }
    expect(ExternalTool.byProgram('git'), isNull);
  });
}
