import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/domain/entities/app_settings.dart';
import 'package:handu_connection_manager/features/updates/update_model.dart';
import 'package:handu_connection_manager/features/updates/update_providers.dart';
import 'package:handu_connection_manager/features/updates/update_service.dart';

import '../support/test_env.dart';

const _base = 'https://github.com/hhandoo/handu-connection-manager/releases/download/v0.2.0';

Map<String, Object?> _json({String tag = 'v0.2.0', List<String>? files, bool prerelease = false}) => {
  'tag_name': tag,
  'html_url': 'https://github.com/hhandoo/handu-connection-manager/releases/tag/$tag',
  'body': 'Notes',
  'draft': false,
  'prerelease': prerelease,
  'published_at': '2026-12-13T10:00:00Z',
  'assets': [
    for (final f
        in files ??
            [
              'handu-connection-manager-0.2.0-windows-x64-setup.exe',
              'handu-connection-manager-0.2.0-macos.dmg',
              'handu-connection-manager-0.2.0-android.apk',
              'handu-connection-manager-0.2.0-linux-x64.AppImage',
              'handu-connection-manager-0.2.0-linux-x64.deb',
              'handu-connection-manager-0.2.0-linux-x64.rpm',
              'handu-connection-manager-0.2.0-linux-x64.tar.gz',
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

  @override
  Future<ReleaseInfo?> latest() async {
    checks++;
    return release;
  }

  @override
  Future<String> text(Uri url) async => utf8.decode(files[url.pathSegments.last]!);

  @override
  Future<void> download(Uri url, File file, {void Function(int received)? onProgress}) async {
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
          InstallKind.windowsSetup: 'handu-connection-manager-0.2.0-windows-x64-setup.exe',
          InstallKind.macDmg: 'handu-connection-manager-0.2.0-macos.dmg',
          InstallKind.androidApk: 'handu-connection-manager-0.2.0-android.apk',
          InstallKind.appImage: 'handu-connection-manager-0.2.0-linux-x64.AppImage',
          InstallKind.deb: 'handu-connection-manager-0.2.0-linux-x64.deb',
          InstallKind.rpm: 'handu-connection-manager-0.2.0-linux-x64.rpm',
          InstallKind.tarball: 'handu-connection-manager-0.2.0-linux-x64.tar.gz',
          InstallKind.manual: null,
        },
      );
      expect(assetFor(r, InstallKind.deb, arch: 'arm64'), isNull);
    });

    test('a Linux installation is recognised by where it runs from', () {
      bool none(String _) => false;
      expect(linuxInstallKind({'APPIMAGE': '/home/u/app.AppImage'}, '/tmp/.mount_x/app', none), InstallKind.appImage);
      const exe = '/opt/handu-connection-manager/handu_connection_manager';
      expect(linuxInstallKind({}, exe, (p) => p.endsWith('handu-connection-manager.list')), InstallKind.deb);
      expect(linuxInstallKind({}, exe, (p) => p == '/usr/bin/rpm'), InstallKind.rpm);
      expect(
        linuxInstallKind({}, '/home/u/hcm/handu_connection_manager', (p) => p.endsWith('flutter_assets')),
        InstallKind.tarball,
      );
      expect(linuxInstallKind({}, '/home/u/src/build/x', none), InstallKind.manual);
    });

    test('SHA256SUMS lines are read as sha256sum writes them', () {
      final sums = parseSha256Sums('${'a' * 64}  one.deb\n${'B' * 64} *two.rpm\nrubbish\n');
      expect(sums, {'one.deb': 'a' * 64, 'two.rpm': 'b' * 64});
    });
  });

  group('downloads', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('hcm-update'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<String> hex(List<int> bytes) async {
      final f = File('${dir.path}/h')..writeAsBytesSync(bytes);
      return sha256OfFile(f);
    }

    test('a file that matches the release checksum is kept, and one that does not is deleted', () async {
      const name = 'handu-connection-manager-0.2.0-linux-x64.AppImage';
      final good = [1, 2, 3, 4];
      final r = ReleaseInfo.fromJson(_json())!;
      final asset = assetFor(r, InstallKind.appImage)!;
      final sums = utf8.encode('${await hex(good)}  $name\n');
      final out = Directory('${dir.path}/updates');

      final ok = UpdateDownloader(_Source(r, files: {name: good, 'SHA256SUMS': sums}), directory: () async => out);
      final file = await ok.fetch(r, asset);
      expect(file.readAsBytesSync(), good);

      final bad = UpdateDownloader(
        _Source(
          r,
          files: {
            name: [9, 9],
            'SHA256SUMS': sums,
          },
        ),
        directory: () async => out,
      );
      await expectLater(bad.fetch(r, asset), throwsA(isA<AppException>()));
      expect(out.listSync(), isEmpty, reason: 'nothing unchecked is left to run');
    });

    test('a release without checksums is not installed', () async {
      final r = ReleaseInfo.fromJson(_json(files: ['handu-connection-manager-0.2.0-linux-x64.AppImage']))!;
      final d = UpdateDownloader(_Source(r), directory: () async => dir);
      await expectLater(d.fetch(r, r.assets.single), throwsA(isA<AppException>()));
    });
  });

  group('checking', () {
    ProviderContainer container(_Source source, {AppSettings settings = const AppSettings()}) {
      final env = TestEnv();
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          initialSettingsProvider.overrideWithValue(settings),
          startupInfoProvider.overrideWithValue(const StartupInfo(version: '0.1.0')),
          releaseSourceProvider.overrideWithValue(source),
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

    test('a failed automatic check stays quiet; a check the user asked for says why', () async {
      final c = container(_FailingSource());
      await c.read(updateProvider.notifier).check(manual: false);
      expect(c.read(updateProvider).phase, UpdatePhase.idle);
      await c.read(updateProvider.notifier).check();
      expect(c.read(updateProvider).phase, UpdatePhase.failed);
      expect(c.read(updateProvider).error?.message, contains('offline'));
    });

    test('the setting survives a round trip', () {
      const s = AppSettings(checkForUpdates: false, lastUpdateCheckMs: 42, skippedUpdateVersion: '0.3.0');
      final back = AppSettings.fromJson(s.toJson());
      expect((back.checkForUpdates, back.lastUpdateCheckMs, back.skippedUpdateVersion), (false, 42, '0.3.0'));
      expect(const AppSettings().checkForUpdates, isTrue);
    });
  });
}

class _FailingSource extends _Source {
  _FailingSource() : super(null);
  @override
  Future<ReleaseInfo?> latest() async => throw AppException(FailureKind.network, 'offline');
}
