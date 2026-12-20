import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/bootstrap.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/data/database/app_database.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/features/updates/update_model.dart';
import 'package:handu_link/features/updates/update_providers.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../support/fake_releases.dart';

class _NewRelease extends NoReleases {
  const _NewRelease();
  @override
  Future<ReleaseInfo?> latest() async => ReleaseInfo(
    version: const AppVersion(0, 3, 2),
    tag: 'v0.3.2',
    page: Uri.parse('https://github.com/hhandoo/handu-link/releases/tag/v0.3.2'),
    notes: '',
    assets: const [],
  );
}

void main() {
  test('the running version is read from the package', () async {
    final version = await readAppVersion(
      load: () async => PackageInfo(appName: 'a', packageName: 'p', version: '0.3.2', buildNumber: '5'),
    );
    expect(version, ('0.3.2', '5'));
  });

  test('a version that cannot be read is shown as unknown, never as a made-up one', () async {
    final (version, build) = await readAppVersion(load: () async => throw StateError('no platform'));
    expect(version, 'unknown');
    expect(build, isEmpty);
    expect(AppVersion.tryParse(version), isNull);
  });

  test('with an unknown version no release is offered or installed', () async {
    final (version, build) = await readAppVersion(load: () async => throw StateError('no platform'));
    final db = AppDatabase(NativeDatabase.memory());
    final c = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(const AppSettings()),
        startupInfoProvider.overrideWithValue(StartupInfo(version: version, buildNumber: build)),
        releaseSourceProvider.overrideWithValue(const _NewRelease()),
        installKindProvider.overrideWithValue(InstallKind.deb),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });
    await c.read(updateProvider.notifier).check();
    expect(c.read(updateProvider).phase, isNot(UpdatePhase.available));
    expect(await c.read(updateProvider.notifier).install(), isNull);
  });
}
