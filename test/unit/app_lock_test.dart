import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/data/secure/secure_secret_store.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';

import '../support/lock_fakes.dart';
import '../support/test_env.dart';

void main() {
  group('app lock passphrase', () {
    test('no stored verifier opens nothing', () async {
      final lock = AppLockVault(MemorySecretStore());
      expect(await lock.load(), isFalse);
      expect(await lock.verify(''), isFalse);
      expect(await lock.verify('anything'), isFalse);
    });

    test('a damaged verifier opens nothing', () async {
      for (final raw in ['not json', '[]', '{}', '{"salt":"","hash":""}', '{"salt":1,"hash":2}']) {
        final store = MemorySecretStore();
        await store.write('app.lock.verifier', raw);
        final lock = AppLockVault(store);
        expect(await lock.load(), isFalse, reason: raw);
        expect(await lock.verify('anything'), isFalse, reason: raw);
      }
    });

    test('removing the stored verifier later changes nothing', () async {
      final store = FlakySecretStore();
      await AppLockVault(store).setPassphrase('open sesame');
      final lock = AppLockVault(store);
      expect(await lock.load(), isTrue);
      final reads = store.reads;

      await store.inner.delete('app.lock.verifier');
      expect(await lock.verify('anything'), isFalse);
      expect(await lock.verify('open sesame'), isTrue);

      // Replacing it with one for another passphrase changes nothing either.
      await AppLockVault(store.inner).setPassphrase('other passphrase');
      expect(await lock.verify('other passphrase'), isFalse);
      expect(await lock.verify('open sesame'), isTrue);
      expect(store.reads, reads, reason: 'read once');
    });

    test('a passphrase set in this run is kept in memory', () async {
      final store = MemorySecretStore();
      final lock = AppLockVault(store);
      await lock.setPassphrase('open sesame');
      await store.delete('app.lock.verifier');
      expect(await lock.verify('open sesame'), isTrue);
      expect(await lock.verify('wrong'), isFalse);
      await lock.clear();
      expect(await lock.verify('open sesame'), isFalse);
    });

    test('a store that cannot be read throws, and is read again next time', () async {
      final store = FlakySecretStore();
      await AppLockVault(store.inner).setPassphrase('open sesame');
      final lock = AppLockVault(store);
      store.failing = true;
      await expectLater(lock.verify('open sesame'), throwsA(isA<AppException>()));
      store.failing = false;
      expect(await lock.verify('open sesame'), isTrue);
    });
  });

  group('app lock controller', () {
    ProviderContainer container(MemorySecretStore secrets, {bool enabled = true, bool tabOpen = false}) {
      final env = TestEnv();
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(env.db),
          secretStoreProvider.overrideWithValue(secrets),
          initialSettingsProvider.overrideWithValue(AppSettings(appLockEnabled: enabled)),
          if (tabOpen) workspaceProvider.overrideWith(OneTabOpen.new),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await env.dispose();
      });
      return c;
    }

    test('locked at startup; a missing passphrase is found then', () async {
      final c = container(MemorySecretStore());
      expect(c.read(appLockProvider).locked, isTrue);
      await pumpEventQueue();
      expect(c.read(appLockProvider).passphraseMissing, isTrue);
      expect(await c.read(appLockProvider.notifier).unlock('anything'), isFalse);
      expect(c.read(appLockProvider).locked, isTrue);
    });

    test('a missing passphrase turns the lock off only when no session is open', () async {
      final c = container(MemorySecretStore());
      final lock = c.read(appLockProvider.notifier);
      await pumpEventQueue();
      expect(lock.sessionsOpen, isFalse);
      await lock.turnOffWithoutPassphrase();
      expect(c.read(appLockProvider).locked, isFalse);
      expect(c.read(settingsProvider).appLockEnabled, isFalse);
    });

    test('a missing passphrase never turns the lock off while a session is open', () async {
      final c = container(MemorySecretStore(), tabOpen: true);
      final lock = c.read(appLockProvider.notifier);
      await pumpEventQueue();
      expect(c.read(appLockProvider).passphraseMissing, isTrue);
      expect(lock.sessionsOpen, isTrue);
      await expectLater(
        lock.turnOffWithoutPassphrase(),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notAllowed)),
      );
      expect(c.read(appLockProvider).locked, isTrue);
      expect(c.read(settingsProvider).appLockEnabled, isTrue);
    });

    test('a present passphrase cannot be skipped', () async {
      final secrets = MemorySecretStore();
      await AppLockVault(secrets).setPassphrase('open sesame');
      final c = container(secrets);
      await pumpEventQueue();
      expect(c.read(appLockProvider).passphraseMissing, isFalse);
      await c.read(appLockProvider.notifier).turnOffWithoutPassphrase();
      expect(c.read(appLockProvider).locked, isTrue);
      expect(c.read(settingsProvider).appLockEnabled, isTrue);
      expect(await c.read(appLockProvider.notifier).unlock('open sesame'), isTrue);
      expect(c.read(appLockProvider).locked, isFalse);
    });

    test('an unlock that finishes after the app locked again keeps it locked', () async {
      final secrets = MemorySecretStore();
      await AppLockVault(secrets).setPassphrase('open sesame');
      final c = container(secrets);
      final lock = c.read(appLockProvider.notifier);
      final opening = lock.unlock('open sesame');
      lock.lock();
      expect(await opening, isTrue);
      expect(c.read(appLockProvider).locked, isTrue);
    });

    test('locking forgets passwords typed with "don\'t remember"', () async {
      final secrets = MemorySecretStore();
      await AppLockVault(secrets).setPassphrase('open sesame');
      final c = container(secrets);
      final vault = c.read(credentialVaultProvider);
      await vault.cacheSessionPassword('deploy@host:22', 'typed password');
      expect(await vault.sessionPassword('deploy@host:22'), 'typed password');

      c.read(appLockProvider.notifier).lock();
      expect(await vault.sessionPassword('deploy@host:22'), isNull);
      expect(c.read(sessionSecretStoreProvider).debugValues, isEmpty);
    });

    test('without the lock, typed passwords stay for reconnects', () async {
      final c = container(MemorySecretStore(), enabled: false);
      final vault = c.read(credentialVaultProvider);
      await vault.cacheSessionPassword('deploy@host:22', 'typed password');
      c.read(appLockProvider.notifier).lock();
      expect(c.read(appLockProvider).locked, isFalse);
      expect(await vault.sessionPassword('deploy@host:22'), 'typed password');
    });
  });

  group('Linux keyring check', () {
    ProcessResult result(String stdout, {int exitCode = 0}) => ProcessResult(0, exitCode, stdout, '');

    test('a running or startable Secret Service is found with dbus-send', () async {
      final calls = <String>[];
      Future<ProcessResult> running(String tool, List<String> args) async {
        calls.add('$tool ${args.last}');
        return result('method return time=1 sender=org.freedesktop.DBus\n   boolean true\n');
      }

      expect(await linuxSecretServiceAvailable(run: running, environment: const {}), isTrue);
      expect(calls, ['dbus-send string:org.freedesktop.secrets']);

      Future<ProcessResult> startable(String tool, List<String> args) async =>
          args.any((a) => a.endsWith('NameHasOwner'))
          ? result('   boolean false\n')
          : result('array [ string "org.freedesktop.DBus" string "org.freedesktop.secrets" ]');
      expect(await linuxSecretServiceAvailable(run: startable, environment: const {}), isTrue);
    });

    test('none on the bus, or no bus at all', () async {
      Future<ProcessResult> none(String tool, List<String> args) async => args.any((a) => a.endsWith('NameHasOwner'))
          ? result('   boolean false\n')
          : result('array [ string "org.freedesktop.DBus" string "org.freedesktop.secrets.other" ]');
      expect(await linuxSecretServiceAvailable(run: none, environment: const {}), isFalse);

      Future<ProcessResult> noBus(String tool, List<String> args) async =>
          result('Failed to open connection to "session" message bus', exitCode: 1);
      expect(await linuxSecretServiceAvailable(run: noBus, environment: const {}), isFalse);
    });

    test('gdbus is used when dbus-send is not installed', () async {
      Future<ProcessResult> gdbusOnly(String tool, List<String> args) async {
        if (tool == 'dbus-send') throw const ProcessException('dbus-send', [], 'not found');
        return args.any((a) => a.endsWith('NameHasOwner'))
            ? result('(false,)\n')
            : result("(['org.freedesktop.DBus', 'org.freedesktop.secrets'],)\n");
      }

      expect(await linuxSecretServiceAvailable(run: gdbusOnly, environment: const {}), isTrue);
    });

    test('unknown without either tool, and not asked where libsecret may use a file', () async {
      Future<ProcessResult> missing(String tool, List<String> args) async =>
          throw ProcessException(tool, args, 'not found');
      expect(await linuxSecretServiceAvailable(run: missing, environment: const {}), isNull);

      Future<ProcessResult> never(String tool, List<String> args) async => fail('not asked');
      expect(await linuxSecretServiceAvailable(run: never, environment: const {'SECRET_BACKEND': 'file'}), isTrue);
      expect(await linuxSecretServiceAvailable(run: never, environment: const {'SNAP_NAME': 'handu-link'}), isTrue);
      expect(await linuxSecretServiceAvailable(run: never, environment: const {'FLATPAK_ID': 'x'}), isTrue);
    });
  });
}
