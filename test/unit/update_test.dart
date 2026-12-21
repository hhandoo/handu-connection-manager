import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/features/updates/update_model.dart';
import 'package:handu_link/features/updates/update_providers.dart';
import 'package:handu_link/features/updates/update_service.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';

const _base = 'https://github.com/hhandoo/handu-link/releases/download/v0.2.0';

Map<String, Object?> _json({String tag = 'v0.2.0', List<String>? files, bool prerelease = false}) => {
  'tag_name': tag,
  'html_url': 'https://github.com/hhandoo/handu-link/releases/tag/$tag',
  'body': 'Notes',
  'draft': false,
  'prerelease': prerelease,
  'published_at': '2026-12-13T10:00:00Z',
  'assets': [
    for (final f
        in files ??
            [
              'handu-link-0.2.0-windows-x64-setup.exe',
              'handu-link-0.2.0-macos.dmg',
              'handu-link-0.2.0-android.apk',
              'handu-link-0.2.0-linux-x64.AppImage',
              'handu-link-0.2.0-linux-x64.deb',
              'handu-link-0.2.0-linux-x64.rpm',
              'handu-link-0.2.0-linux-x64.tar.gz',
              'SHA256SUMS',
            ])
      {'name': f, 'browser_download_url': '$_base/$f', 'size': 4},
  ],
};

class _Source implements ReleaseSource {
  _Source(this.release, {this.files = const {}});
  ReleaseInfo? release;
  final Map<String, List<int>> files;
  int checks = 0;

  /// The limit of each download asked for. The bytes are written whatever
  /// it is, as by a server that sends more than it should.
  final limits = <int>[];

  @override
  Future<List<ReleaseInfo>> recent({int count = 10}) async => const [];

  @override
  Future<ReleaseInfo?> latest() async {
    checks++;
    return release;
  }

  @override
  Future<String> text(Uri url) async => utf8.decode(files[url.pathSegments.last]!);

  @override
  Future<void> download(Uri url, File file, {required int limit, void Function(int received)? onProgress}) async {
    limits.add(limit);
    final bytes = files[url.pathSegments.last]!;
    await file.writeAsBytes(bytes);
    onProgress?.call(bytes.length);
  }
}

void main() {
  group('versions', () {
    test('are compared by number, and a release comes after its pre-releases', () {
      AppVersion v(String s) => AppVersion.tryParse(s)!;
      expect(v('v0.2.0') > v('0.1.0'), isTrue);
      expect(v('0.10.0') > v('0.9.9'), isTrue);
      expect(v('1.0.0') > v('1.0.0-beta.2'), isTrue);
      expect(v('1.0.0-beta.2') > v('1.0.0-beta.1'), isTrue);
      expect(v('0.1.0+7'), v('0.1.0'));
      expect(AppVersion.tryParse('latest'), isNull);
    });

    test('pre-releases are ordered as Semantic Versioning orders them', () {
      AppVersion v(String s) => AppVersion.tryParse(s)!;
      expect(v('1.2.0-beta.10') > v('1.2.0-beta.2'), isTrue);
      expect(v('1.2.0-beta.2') > v('1.2.0-beta.10'), isFalse);
      expect(v('1.2.0') > v('1.2.0-rc.1'), isTrue);
      expect(v('1.2.0-beta.99999999999999999999') > v('1.2.0-beta.9'), isTrue, reason: 'numbers of any size');
      expect(v('1.2.0-beta.1+5'), v('1.2.0-beta.1'));
      // The example from semver.org, item 11.
      const ordered = [
        '1.0.0-alpha',
        '1.0.0-alpha.1',
        '1.0.0-alpha.beta',
        '1.0.0-beta',
        '1.0.0-beta.2',
        '1.0.0-beta.11',
        '1.0.0-rc.1',
        '1.0.0',
      ];
      final sorted = [...ordered.reversed].map(v).toList()..sort();
      expect(sorted.map((x) => '$x'), ordered);
    });
  });

  group('releases', () {
    test('are read from the GitHub answer, with files only from GitHub over HTTPS', () {
      final json = _json();
      (json['assets']! as List).add({
        'name': 'evil.AppImage',
        'browser_download_url': 'http://example.com/x',
        'size': 1,
      });
      final r = ReleaseInfo.fromJson(json)!;
      expect(r.version, AppVersion.tryParse('0.2.0'));
      expect(r.assets.map((a) => a.name), isNot(contains('evil.AppImage')));
      expect(ReleaseInfo.fromJson(_json(prerelease: true)), isNull);
      expect(ReleaseInfo.fromJson(_json(tag: 'nightly')), isNull);
      expect(ReleaseInfo.fromJson('nope'), isNull);
    });

    test('each kind of installation gets its own file', () {
      final r = ReleaseInfo.fromJson(_json())!;
      expect(
        {for (final k in InstallKind.values) k: assetFor(r, k)?.name},
        {
          InstallKind.windowsSetup: 'handu-link-0.2.0-windows-x64-setup.exe',
          InstallKind.macDmg: 'handu-link-0.2.0-macos.dmg',
          InstallKind.androidApk: 'handu-link-0.2.0-android.apk',
          InstallKind.appImage: 'handu-link-0.2.0-linux-x64.AppImage',
          InstallKind.deb: 'handu-link-0.2.0-linux-x64.deb',
          InstallKind.rpm: 'handu-link-0.2.0-linux-x64.rpm',
          InstallKind.tarball: 'handu-link-0.2.0-linux-x64.tar.gz',
          InstallKind.manual: null,
        },
      );
      expect(assetFor(r, InstallKind.deb, arch: 'arm64'), isNull);
      expect(assetFor(r, InstallKind.tarball, arch: null), isNull, reason: 'no release is built for this CPU');
      expect(assetFor(r, InstallKind.windowsSetup, arch: null)?.name, 'handu-link-0.2.0-windows-x64-setup.exe');
    });

    test('a Linux copy picks the file built for its own CPU', () {
      expect(linuxArch(Abi.linuxX64), 'x64');
      expect(linuxArch(Abi.linuxArm64), 'arm64');
      expect(linuxArch(Abi.linuxRiscv64), isNull);
      expect(linuxArch(Abi.linuxArm), isNull);
    });

    test('only a file named with the version of the release is picked', () {
      final r = ReleaseInfo.fromJson(
        _json(
          files: [
            'handu-link-0.1.0-linux-x64.deb',
            'handu-link-0.2.01-linux-x64.deb',
            'handu-link-linux-x64.deb',
            'handu-link-0.1.0-android.apk',
            'handu-link-0.2.0-android.apk',
          ],
        ),
      )!;
      expect(assetFor(r, InstallKind.deb), isNull, reason: 'an older version cannot be passed off as this one');
      expect(assetFor(r, InstallKind.androidApk)?.name, 'handu-link-0.2.0-android.apk');
    });

    test('a Linux installation is recognised by where it runs from', () {
      bool none(String _) => false;
      expect(
        linuxInstallKind(
          {'APPIMAGE': '/home/u/app.AppImage', 'APPDIR': '/tmp/.mount_x'},
          '/tmp/.mount_x/handu_link',
          none,
          isFile: (p) => p == '/home/u/app.AppImage',
        ),
        InstallKind.appImage,
      );
      const exe = '/opt/handu-link/handu_link';
      expect(linuxInstallKind({}, exe, (p) => p.endsWith('handu-link.list')), InstallKind.deb);
      expect(linuxInstallKind({}, exe, (p) => p == '/usr/bin/rpm' || p == '/usr/bin/dnf'), InstallKind.rpm);
      expect(
        linuxInstallKind(
          {},
          '/home/u/hcm/handu_link',
          (p) => p.endsWith('flutter_assets'),
          entries: (_) => _bundle,
          writable: (_) => true,
        ),
        InstallKind.tarball,
      );
      expect(linuxInstallKind({}, '/home/u/src/build/x', none), InstallKind.manual);
    });

    test('an RPM install updates itself only where dnf installs it', () {
      expect(linuxInstallKind({}, '/opt/handu-link/handu_link', (p) => p == '/usr/bin/rpm'), InstallKind.manual);
    });

    test('an unpacked archive updates itself only from a folder of its own that can be changed', () {
      bool bundle(String p) => p.endsWith('flutter_assets');
      bool yes(String _) => true;
      InstallKind kind(String exe, {List<String>? Function(String)? entries, bool Function(String)? writable}) =>
          linuxInstallKind({}, exe, bundle, entries: entries ?? (_) => _bundle, writable: writable ?? yes);

      expect(kind('/home/u/hcm/handu_link'), InstallKind.tarball);
      // Unpacked next to other files, which replacing the folder would delete.
      expect(kind('/home/u/bin/handu_link', entries: (_) => [..._bundle, 'notes.txt']), InstallKind.manual);
      expect(kind('/home/u/hcm/handu_link', entries: (_) => null), InstallKind.manual, reason: 'not readable');
      expect(kind('/home/u/hcm/handu_link', writable: (p) => p != '/home/u'), InstallKind.manual);
      // A release build of the source: replacing it would swap a developer's build.
      expect(kind('/home/u/src/build/linux/x64/release/bundle/handu_link'), InstallKind.manual);
    });

    test('the folder of an unpacked archive is read as it is on disk', () {
      final dir = Directory.systemTemp.createTempSync('hcm-bundle');
      addTearDown(() => dir.deleteSync(recursive: true));
      for (final name in _bundle) {
        Directory(p.join(dir.path, name)).createSync();
      }
      expect(folderEntries(dir.path), unorderedEquals(_bundle));
      expect(folderEntries(p.join(dir.path, 'missing')), isNull);
      expect(isWritable(dir.path), isTrue);
      expect(isWritable(p.join(dir.path, 'missing')), isFalse);
    });

    test('a Mac app updates itself only from a folder that can be changed, not a disk image or quarantine', () {
      bool yes(String _) => true;
      const app = '/Applications/handuLINK.app/Contents/MacOS/handuLINK';
      expect(macInstallKind(app, yes), InstallKind.macDmg);
      expect(macInstallKind('/Volumes/handuLINK/handuLINK.app/Contents/MacOS/handuLINK', yes), InstallKind.manual);
      expect(
        macInstallKind('/private/var/folders/x/T/AppTranslocation/0A1B/d/handuLINK.app/Contents/MacOS/handuLINK', yes),
        InstallKind.manual,
      );
      expect(macInstallKind(app, (p) => p != '/Applications'), InstallKind.manual);
      expect(macInstallKind('/usr/local/bin/handuLINK', yes), InstallKind.manual);
    });

    test('APPIMAGE counts only when the app runs from inside that AppImage', () {
      bool none(String _) => false;
      bool image(String p) => p == '/home/u/other.AppImage';
      // Started by another AppImage, which passed on its own variables.
      const inherited = {'APPIMAGE': '/home/u/other.AppImage', 'APPDIR': '/tmp/.mount_other'};
      const deb = '/opt/handu-link/handu_link';
      expect(linuxInstallKind(inherited, deb, (p) => p.endsWith('handu-link.list'), isFile: image), InstallKind.deb);
      expect(linuxInstallKind(inherited, '/home/u/src/build/x', none, isFile: image), InstallKind.manual);
      expect(runningAppImage(inherited, '/tmp/.mount_other/handu_link', isFile: image), '/home/u/other.AppImage');
      // Not a file, no APPDIR, or not a full path.
      const inside = '/tmp/.mount_x/handu_link';
      expect(
        runningAppImage({'APPIMAGE': '/home/u/gone.AppImage', 'APPDIR': '/tmp/.mount_x'}, inside, isFile: image),
        isNull,
      );
      expect(runningAppImage({'APPIMAGE': '/home/u/other.AppImage'}, inside, isFile: image), isNull);
      expect(
        runningAppImage({'APPIMAGE': 'other.AppImage', 'APPDIR': '/tmp/.mount_x'}, inside, isFile: (_) => true),
        isNull,
      );
    });

    test('only a regular file counts as an AppImage, not a folder or a link', () {
      final dir = Directory.systemTemp.createTempSync('hcm-appimage');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, 'app.AppImage'))..writeAsStringSync('x');
      expect(isPlainFile(file.path), isTrue);
      expect(isPlainFile(dir.path), isFalse);
      expect(isPlainFile(p.join(dir.path, 'missing')), isFalse);
      if (!Platform.isWindows) {
        final link = Link(p.join(dir.path, 'link.AppImage'))..createSync(file.path);
        expect(isPlainFile(link.path), isFalse);
      }
    });

    test('SHA256SUMS lines are read as sha256sum writes them', () {
      final sums = parseSha256Sums('${'a' * 64}  one.deb\n${'B' * 64} *two.rpm\nrubbish\n');
      expect(sums, {'one.deb': 'a' * 64, 'two.rpm': 'b' * 64});
    });
  });

  group('putting an update in place', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('hcm-helper'));
    tearDown(() => dir.deleteSync(recursive: true));

    /// A copy of the app in [folder] that, when started, notes its [version].
    void app(String folder, String version) {
      Directory(p.join(folder, 'lib')).createSync(recursive: true);
      Directory(p.join(folder, 'data')).createSync();
      File(p.join(folder, 'handu_link'))
        ..writeAsStringSync('#!/bin/sh\necho $version > ${p.join(dir.path, 'started')}\n')
        ..createSync();
      Process.runSync('chmod', ['755', p.join(folder, 'handu_link')]);
    }

    /// Runs the helper for [archive] and waits for the app it starts.
    Future<String?> run(String archive) async {
      final download = Directory(p.join(dir.path, 'download'))..createSync();
      final script = UpdateInstaller.tarballScript(
        archive: archive,
        download: download.path,
        folder: p.join(dir.path, 'apps', 'hcm'),
        marker: p.join(dir.path, 'update-failed'),
      );
      final result = await Process.run('/bin/sh', ['-c', script]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(download.existsSync(), isFalse, reason: 'the download is deleted');
      final started = File(p.join(dir.path, 'started'));
      for (var i = 0; i < 50 && !started.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return started.existsSync() ? started.readAsStringSync().trim() : null;
    }

    String archive(void Function(String root) fill) {
      final root = Directory(p.join(dir.path, 'archive'))..createSync();
      fill(root.path);
      final file = p.join(dir.path, 'new.tar.gz');
      Process.runSync('tar', ['-czf', file, '-C', root.path, '.']);
      return file;
    }

    List<String> apps() => [for (final e in Directory(p.join(dir.path, 'apps')).listSync()) p.basename(e.path)];

    test('an archive replaces the folder the app runs from, and the new version starts', () async {
      app(p.join(dir.path, 'apps', 'hcm'), 'old');
      final file = archive((root) => app(p.join(root, 'handu-link-0.2.0-linux-x64'), 'new'));
      expect(await run(file), 'new');
      expect(apps(), ['hcm'], reason: 'nothing is left beside it');
      expect(File(p.join(dir.path, 'update-failed')).existsSync(), isFalse);
    }, skip: Platform.isLinux ? false : 'the archive is the Linux package');

    test('a broken archive leaves the app as it was, says so, and starts it again', () async {
      app(p.join(dir.path, 'apps', 'hcm'), 'old');
      final file = archive((root) => Directory(p.join(root, 'handu-link-0.2.0-linux-x64')).createSync());
      expect(await run(file), 'old');
      expect(apps(), ['hcm']);
      expect(File(p.join(dir.path, 'update-failed')).existsSync(), isTrue);
    }, skip: Platform.isLinux ? false : 'the archive is the Linux package');

    test('neither helper replaces a fixed ".old" path, and both put the app back if the new one fails', () {
      const folder = '/home/u/hcm';
      final tarball = UpdateInstaller.tarballScript(
        archive: '/tmp/x/new.tar.gz',
        download: '/tmp/x',
        folder: folder,
        marker: '/data/update-failed',
      );
      expect(tarball, isNot(contains("'$folder.old'")));
      expect(tarball, contains('mv "\$old/app" \'$folder\''));
      expect(tarball, isNot(contains('exit')), reason: 'the app is always started again');
      expect(tarball.trim().split('\n').last, startsWith("nohup '$folder/handu_link'"));

      const bundle = '/Applications/handuLINK.app';
      final mac = UpdateInstaller.macScript(
        image: '/tmp/x/new.dmg',
        download: '/tmp/x',
        bundle: bundle,
        marker: '/data/update-failed',
      );
      expect(mac, isNot(contains("'$bundle.old'")));
      expect(mac, contains('mv "\$old/app" \'$bundle\''));
      expect(mac, contains(": > '/data/update-failed'"));
      expect(mac, isNot(contains('exit')));
      expect(mac.trim().split('\n').last, "open '$bundle'");
    });

    group('a package', () {
      late StagedUpdate staged;
      setUp(() async {
        final folder = Directory(p.join(dir.path, 'download'))..createSync();
        final file = File(p.join(folder.path, 'handu-link-0.2.0-linux-x64.deb'))..writeAsBytesSync([1, 2, 3]);
        staged = StagedUpdate(file: file, sha256: await sha256OfFile(file), size: 3);
      });

      test('installed without a password prompt says how to install it from a terminal, and is kept', () async {
        final calls = <List<String>>[];
        final installer = UpdateInstaller(
          run: (exe, args) async {
            calls.add([exe, ...args]);
            return ProcessResult(0, 127, '', 'Error executing command as another user: Not authorized');
          },
        );
        await expectLater(
          installer.install(InstallKind.deb, staged),
          throwsA(
            isA<AppException>()
                .having((e) => e.message, 'message', contains('administrator rights'))
                .having((e) => e.hint, 'hint', contains('sudo apt-get install ${staged.file.path}')),
          ),
        );
        expect(calls.single.take(2), ['pkexec', 'apt-get']);
        expect(staged.file.existsSync(), isTrue);
      });

      test('cancelled at the password prompt, is deleted', () async {
        final calls = <List<String>>[];
        final installer = UpdateInstaller(
          run: (exe, args) async {
            calls.add([exe, ...args]);
            return ProcessResult(0, 126, '', '');
          },
        );
        await expectLater(
          installer.install(InstallKind.rpm, staged),
          throwsA(isA<AppException>().having((e) => e.message, 'message', 'Installing was cancelled.')),
        );
        expect(calls.single.take(2), ['pkexec', 'dnf']);
        expect(staged.file.existsSync(), isFalse);
      });
    });
  });

  group('downloads', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('hcm-update'));
    tearDown(() => dir.deleteSync(recursive: true));

    const name = 'handu-link-0.2.0-linux-x64.AppImage';
    const good = [1, 2, 3, 4];

    Future<String> hex(List<int> bytes) async {
      final f = File('${dir.path}/h')..writeAsBytesSync(bytes);
      return sha256OfFile(f);
    }

    /// The release, its AppImage, and a source that sends [bytes] for it
    /// while SHA256SUMS lists the checksum of [good].
    Future<(ReleaseInfo, ReleaseAsset, _Source)> release({List<int> bytes = good}) async {
      final r = ReleaseInfo.fromJson(_json())!;
      final sums = utf8.encode('${await hex(good)}  $name\n');
      return (r, assetFor(r, InstallKind.appImage)!, _Source(r, files: {name: bytes, 'SHA256SUMS': sums}));
    }

    List<FileSystemEntity> staging(Directory root) =>
        root.listSync().where((e) => p.basename(e.path).startsWith(UpdateDownloader.folderPrefix)).toList();

    test('a file that matches the release checksum is kept, and one that does not is deleted', () async {
      final (r, asset, source) = await release();
      final out = Directory('${dir.path}/updates');

      final staged = await UpdateDownloader(source, root: () async => out).fetch(r, asset);
      expect(staged.file.readAsBytesSync(), good);

      final (_, _, other) = await release(bytes: [9, 9, 9, 9]);
      await expectLater(UpdateDownloader(other, root: () async => out).fetch(r, asset), throwsA(isA<AppException>()));
      expect(out.listSync(), isEmpty, reason: 'nothing unchecked is left to run');
    });

    test('each download gets a new folder that only this user can open, and earlier ones go', () async {
      final (r, asset, source) = await release();
      final d = UpdateDownloader(source, root: () async => dir);
      final first = await d.fetch(r, asset);
      expect(first.folder.parent.path, dir.path);
      expect(p.basename(first.folder.path), startsWith(UpdateDownloader.folderPrefix));
      expect(p.basename(first.file.path), name);
      if (!Platform.isWindows) expect(first.folder.statSync().mode & 0x1ff, 0x1c0, reason: 'mode 0700');

      final second = await d.fetch(r, asset);
      expect(second.folder.path, isNot(first.folder.path));
      expect(first.folder.existsSync(), isFalse);
      expect(staging(dir).map((e) => e.path), [second.folder.path]);
      expect(second.file.readAsBytesSync(), good);
    });

    test('removing earlier downloads follows no links and leaves other files alone', () async {
      final (r, asset, source) = await release();
      final victim = Directory('${dir.path}/victim')..createSync();
      final kept = File('${victim.path}/keep')..writeAsStringSync('x');
      final planted = Link('${dir.path}/${UpdateDownloader.folderPrefix}planted')..createSync(victim.path);
      final other = File('${dir.path}/unrelated')..writeAsStringSync('y');

      await UpdateDownloader(source, root: () async => dir).fetch(r, asset);
      expect(kept.existsSync(), isTrue);
      expect(other.existsSync(), isTrue);
      expect(planted.existsSync(), isTrue);
    }, skip: Platform.isWindows ? 'needs symbolic links' : null);

    test('the file is checked again before it is installed, and refused if it changed', () async {
      final (r, asset, source) = await release();
      final d = UpdateDownloader(source, root: () async => dir);

      final staged = await d.fetch(r, asset);
      // Checked, then nothing to do for a manual installation.
      await expectLater(const UpdateInstaller().install(InstallKind.manual, staged), throwsA(isA<StateError>()));
      staged.file.writeAsBytesSync([4, 3, 2, 1]);
      await expectLater(const UpdateInstaller().install(InstallKind.manual, staged), throwsA(isA<AppException>()));
      expect(staged.folder.existsSync(), isFalse, reason: 'a file that fails the check is deleted');
    });

    test('a file swapped for a link is refused, even to a file with the right content', () async {
      final (r, asset, source) = await release();
      final staged = await UpdateDownloader(source, root: () async => dir).fetch(r, asset);
      final copy = File('${dir.path}/copy')..writeAsBytesSync(good);
      staged.file.deleteSync();
      Link(staged.file.path).createSync(copy.path);
      await expectLater(staged.verify(), throwsA(isA<AppException>()));
      expect(copy.existsSync(), isTrue);
      expect(staging(dir), isEmpty);
    }, skip: Platform.isWindows ? 'needs symbolic links' : null);

    test('a download is limited to the size the release gives, which the file must have', () async {
      final (r, asset, source) = await release(bytes: [1, 2, 3, 4, 5, 6]);
      final d = UpdateDownloader(source, root: () async => dir);
      await expectLater(d.fetch(r, asset), throwsA(isA<AppException>()));
      expect(source.limits, [asset.size]);
      expect(staging(dir), isEmpty);

      final huge = ReleaseAsset(name: asset.name, url: asset.url, size: maxReleaseFileBytes + 1);
      await expectLater(d.fetch(r, huge), throwsA(isA<AppException>()));
      expect(source.limits, hasLength(1), reason: 'nothing more was downloaded');
    });

    test('reading stops as soon as the limit is passed', () async {
      Stream<List<int>> endless() async* {
        while (true) {
          yield List.filled(64 * 1024, 97);
        }
      }

      await expectLater(readLimited(endless()), throwsA(isA<AppException>()));
      expect(await readLimited(Stream.value(utf8.encode('ok'))), 'ok');
      expect(maxReleaseTextBytes, 1 << 20);

      final sink = File('${dir.path}/out').openWrite();
      final seen = <int>[];
      await expectLater(
        copyLimited(endless(), sink, limit: 100 * 1024, onProgress: seen.add),
        throwsA(isA<AppException>()),
      );
      await sink.close();
      expect(seen, [64 * 1024]);
      expect(File('${dir.path}/out').lengthSync(), 64 * 1024);
    });

    test('a release without checksums is not installed', () async {
      final r = ReleaseInfo.fromJson(_json(files: ['handu-link-0.2.0-linux-x64.AppImage']))!;
      final d = UpdateDownloader(_Source(r), root: () async => dir);
      await expectLater(d.fetch(r, r.assets.single), throwsA(isA<AppException>()));
    });
  });

  group('GitHub', () {
    late HttpServer server;
    late Map<String, Future<void> Function(HttpResponse)> routes;
    late List<String> requests;
    late _ToLocal net;

    setUp(() async {
      routes = {};
      requests = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requests.add('${request.headers.host}${request.uri.path}');
        final route = routes[request.uri.path];
        try {
          if (route == null) {
            request.response.statusCode = HttpStatus.notFound;
            await request.response.close();
          } else {
            await route(request.response);
          }
        } on IOException {
          // The app hung up, as it does on an answer it refuses.
        }
      });
      net = _ToLocal(server.port);
    });
    tearDown(() => server.close(force: true));

    Future<T> run<T>(Future<T> Function() body) => HttpOverrides.runWithHttpOverrides(body, net);
    Future<void> redirect(HttpResponse r, String to, [int status = HttpStatus.found]) =>
        r.redirect(Uri.parse(to), status: status);
    Future<void> send(HttpResponse r, List<int> bytes, {bool length = true}) async {
      if (length) r.contentLength = bytes.length;
      r.add(bytes);
      await r.close();
    }

    final source = GitHubReleaseSource(repository: 'o/r');
    final sums = Uri.parse('https://github.com/o/r/releases/download/v1/SHA256SUMS');

    test('the release and its files come over redirects within GitHub', () async {
      routes['/repos/o/r/releases/latest'] = (r) =>
          redirect(r, 'https://api.github.com/repositories/1/releases/latest', HttpStatus.movedPermanently);
      routes['/repositories/1/releases/latest'] = (r) => send(r, utf8.encode(jsonEncode(_json())));
      routes[sums.path] = (r) => redirect(r, 'https://release-assets.githubusercontent.com/sums?x=1');
      routes['/sums'] = (r) => send(r, utf8.encode('sums'));

      expect((await run(source.latest))?.version, AppVersion.tryParse('0.2.0'));
      expect(await run(() => source.text(sums)), 'sums');
      expect(requests, [
        'api.github.com/repos/o/r/releases/latest',
        'api.github.com/repositories/1/releases/latest',
        'github.com${sums.path}',
        'release-assets.githubusercontent.com/sums',
      ]);
    });

    test('a redirect away from GitHub, to plain HTTP, or past five is not followed', () async {
      routes['/sums'] = (r) => send(r, utf8.encode('sums'));
      routes[sums.path] = (r) => redirect(r, 'https://example.com/sums');
      await expectLater(run(() => source.text(sums)), throwsA(isA<AppException>()));
      routes[sums.path] = (r) => redirect(r, 'http://github.com/sums');
      await expectLater(run(() => source.text(sums)), throwsA(isA<AppException>()));
      expect(net.hosts, isNot(contains('example.com')));
      expect(requests.where((r) => !r.startsWith('github.com/')), isEmpty);

      requests.clear();
      routes[sums.path] = (r) => redirect(r, '/loop');
      routes['/loop'] = (r) => redirect(r, '/loop');
      await expectLater(run(() => source.text(sums)), throwsA(isA<AppException>()));
      expect(requests, hasLength(1 + GitHubReleaseSource.maxRedirects));
    });

    test('only HTTPS addresses at GitHub are asked', () {
      for (final ok in [
        'https://api.github.com/repos/o/r/releases/latest',
        'https://github.com/o/r/releases/download/v1/x',
        'https://objects.githubusercontent.com/x',
        'https://release-assets.githubusercontent.com/x',
      ]) {
        expect(GitHubReleaseSource.checkUrl(Uri.parse(ok)), Uri.parse(ok));
      }
      for (final bad in [
        'http://github.com/x',
        'https://example.com/x',
        'https://github.com.example.com/x',
        'https://evil.github.com/x',
        'https://user@github.com/x',
        'https://github.com:8443/x',
      ]) {
        expect(() => GitHubReleaseSource.checkUrl(Uri.parse(bad)), throwsA(isA<AppException>()), reason: bad);
      }
      final from = Uri.parse('https://github.com/o/r/x');
      expect(GitHubReleaseSource.redirect(from, '/y', 0), Uri.parse('https://github.com/y'));
      expect(() => GitHubReleaseSource.redirect(from, '/y', 5), throwsA(isA<AppException>()));
      expect(() => GitHubReleaseSource.redirect(from, null, 0), throwsA(isA<AppException>()));
      expect(() => GitHubReleaseSource.redirect(from, ' ', 0), throwsA(isA<AppException>()));
    });

    test('text is read up to 1 MiB, and a download up to its limit', () async {
      routes['/big'] = (r) => send(r, List.filled(maxReleaseTextBytes + 1, 97), length: false);
      routes['/fits'] = (r) => send(r, List.filled(maxReleaseTextBytes, 97));
      final big = Uri.parse('https://github.com/big');
      await expectLater(run(() => source.text(big)), throwsA(isA<AppException>()));
      expect(await run(() => source.text(Uri.parse('https://github.com/fits'))), hasLength(maxReleaseTextBytes));

      final file = File('${Directory.systemTemp.createTempSync('hcm-download').path}/f');
      addTearDown(() => file.parent.deleteSync(recursive: true));
      final url = Uri.parse('https://github.com/file');
      for (final length in [true, false]) {
        routes['/file'] = (r) => send(r, List.filled(10, 1), length: length);
        await expectLater(run(() => source.download(url, file, limit: 4)), throwsA(isA<AppException>()));
        expect(file.lengthSync(), lessThanOrEqualTo(4));
      }
      await run(() => source.download(url, file, limit: 10));
      expect(file.lengthSync(), 10);
    });
  });

  group('checking', () {
    ProviderContainer container(
      _Source source, {
      AppSettings settings = const AppSettings(),
      String Function()? running,
      Directory? root,
      UpdateInstaller? installer,
      String? arch = 'x64',
      String? marker,
    }) {
      final env = TestEnv();
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          initialSettingsProvider.overrideWithValue(settings),
          startupInfoProvider.overrideWith((ref) => StartupInfo(version: running?.call() ?? '0.1.0')),
          releaseSourceProvider.overrideWithValue(source),
          installKindProvider.overrideWithValue(InstallKind.deb),
          if (root != null) updateStagingRootProvider.overrideWithValue(() async => root),
          if (installer != null) updateInstallerProvider.overrideWithValue(installer),
          linuxArchProvider.overrideWithValue(arch),
          updateFailureMarkerProvider.overrideWithValue(marker),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await env.db.close();
      });
      return c;
    }

    test('a newer release is announced, and the time of the check is saved', () async {
      final c = container(_Source(ReleaseInfo.fromJson(_json())));
      await c.read(updateProvider.notifier).check();
      expect(c.read(updateProvider).phase, UpdatePhase.available);
      expect(c.read(settingsProvider).lastUpdateCheckMs, greaterThan(0));
    });

    test('the same or an older version is not announced', () async {
      final c = container(_Source(ReleaseInfo.fromJson(_json(tag: 'v0.1.0'))));
      await c.read(updateProvider.notifier).check();
      expect(c.read(updateProvider).phase, UpdatePhase.upToDate);
    });

    test('a skipped version is not announced by the automatic check, but is when asked', () async {
      final c = container(
        _Source(ReleaseInfo.fromJson(_json())),
        settings: const AppSettings(skippedUpdateVersion: '0.2.0'),
      );
      await c.read(updateProvider.notifier).check(manual: false);
      expect(c.read(updateProvider).phase, UpdatePhase.upToDate);
      await c.read(updateProvider.notifier).check();
      expect(c.read(updateProvider).phase, UpdatePhase.available);
    });

    test('a failed update the helper left word of is reported once at the next start', () async {
      final dir = Directory.systemTemp.createTempSync('hcm-marker');
      addTearDown(() => dir.deleteSync(recursive: true));
      final marker = File(p.join(dir.path, 'update-failed'))..writeAsStringSync('');
      final c = container(_Source(null), marker: marker.path);
      c.read(updateProvider.notifier).start();
      final s = c.read(updateProvider);
      expect((s.phase, s.lastInstallFailed), (UpdatePhase.failed, true));
      expect(s.error?.message, contains('could not be installed'));
      expect(marker.existsSync(), isFalse);

      final again = container(_Source(null), marker: marker.path);
      again.read(updateProvider.notifier).start();
      expect(again.read(updateProvider).lastInstallFailed, isFalse);
    });

    test('a failed automatic check stays quiet; a check the user asked for says why', () async {
      final c = container(_FailingSource());
      await c.read(updateProvider.notifier).check(manual: false);
      expect(c.read(updateProvider).phase, UpdatePhase.idle);
      await c.read(updateProvider.notifier).check();
      expect(c.read(updateProvider).phase, UpdatePhase.failed);
      expect(c.read(updateProvider).error?.message, contains('offline'));
    });

    group('installing', () {
      late Directory root;
      setUp(() => root = Directory.systemTemp.createTempSync('hcm-install'));
      tearDown(() => root.deleteSync(recursive: true));

      Future<_Source> source() async {
        const deb = 'handu-link-0.2.0-linux-x64.deb';
        final sum = await sha256OfFile(File('${root.path}/h')..writeAsBytesSync([1, 2, 3, 4]));
        return _Source(
          ReleaseInfo.fromJson(_json()),
          files: {
            deb: [1, 2, 3, 4],
            'SHA256SUMS': utf8.encode('$sum  $deb\n'),
          },
        );
      }

      test('Update now hands the installer a checked file in a new private folder', () async {
        final installer = _Installer();
        final c = container(await source(), root: root, installer: installer);
        await c.read(updateProvider.notifier).check();
        expect(await c.read(updateProvider.notifier).install(), InstallOutcome.closeApp);
        final staged = installer.got!;
        expect(installer.kind, InstallKind.deb);
        expect(staged.folder.parent.path, root.path);
        expect(p.basename(staged.folder.path), startsWith(UpdateDownloader.folderPrefix));
        expect(staged.file.readAsBytesSync(), [1, 2, 3, 4]);
        if (!Platform.isWindows) expect(staged.folder.statSync().mode & 0x1ff, 0x1c0);
      });

      test('a Linux copy on a CPU the release has no file for cannot update itself', () async {
        final installer = _Installer();
        final s = await source();
        final c = container(s, root: root, installer: installer, arch: 'arm64');
        await c.read(updateProvider.notifier).check();
        expect(await c.read(updateProvider.notifier).install(), isNull);
        expect(c.read(updateProvider).error?.message, contains('cannot update itself'));
        expect(s.limits, isEmpty, reason: 'nothing was downloaded');
        expect(installer.got, isNull);
      });

      test('a release that is no longer newer than the running version is not installed', () async {
        var running = '0.1.0';
        final installer = _Installer();
        final s = await source();
        final c = container(s, running: () => running, root: root, installer: installer);
        await c.read(updateProvider.notifier).check();
        expect(c.read(updateProvider).phase, UpdatePhase.available);

        running = '0.2.0';
        c.invalidate(startupInfoProvider);
        expect(await c.read(updateProvider.notifier).install(), isNull);
        expect(c.read(updateProvider).phase, UpdatePhase.failed);
        expect(c.read(updateProvider).error?.message, contains('not newer'));
        expect(s.limits, isEmpty, reason: 'nothing was downloaded');
        expect(installer.got, isNull);
      });
    });

    test('the setting survives a round trip', () {
      const s = AppSettings(checkForUpdates: false, lastUpdateCheckMs: 42, skippedUpdateVersion: '0.3.0');
      final back = AppSettings.fromJson(s.toJson());
      expect((back.checkForUpdates, back.lastUpdateCheckMs, back.skippedUpdateVersion), (false, 42, '0.3.0'));
      expect(const AppSettings().checkForUpdates, isTrue);
    });
  });
}

class _Installer implements UpdateInstaller {
  StagedUpdate? got;
  InstallKind? kind;

  @override
  Future<InstallOutcome> install(InstallKind kind, StagedUpdate update) async {
    await update.verify();
    got = update;
    this.kind = kind;
    return InstallOutcome.closeApp;
  }
}

/// Sends every connection the update code opens to a local plain-HTTP
/// server instead, and notes the hosts they were meant for.
class _ToLocal extends HttpOverrides {
  _ToLocal(this.port);
  final int port;
  final hosts = <String>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (uri, proxyHost, proxyPort) {
          hosts.add(uri.host);
          return Socket.startConnect(InternetAddress.loopbackIPv4, port);
        };
}

class _FailingSource extends _Source {
  _FailingSource() : super(null);
  @override
  Future<ReleaseInfo?> latest() async => throw AppException(FailureKind.network, 'offline');
}

/// What a Linux release bundle holds.
const _bundle = ['handu_link', 'lib', 'data'];
