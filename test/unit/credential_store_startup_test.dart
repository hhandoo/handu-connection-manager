import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/bootstrap.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/data/secure/secure_secret_store.dart';
import 'package:handu_link/domain/interfaces/secret_store.dart';

void main() {
  final unavailable = isA<AppException>().having((e) => e.kind, 'kind', FailureKind.secureStorageUnavailable);

  test('Linux without a Secret Service starts with saving turned off', () async {
    var opened = false;
    final (store, status) = await openCredentialStore(
      linux: true,
      secretServiceAvailable: () async => false,
      open: () {
        opened = true;
        return MemorySecretStore();
      },
    );
    expect(opened, isFalse, reason: 'without a keyring the plugin aborts the process at its first use');
    expect(status.state, SecretStoreState.unavailable);
    expect(status.detail, allOf(contains('GNOME Keyring'), contains('KWallet'), contains('KeePassXC')));
    expect((await store.probe()).state, SecretStoreState.unavailable);
  });

  test('without a keyring nothing is kept anywhere, and nothing reads as missing', () async {
    final (store, _) = await openCredentialStore(linux: true, secretServiceAvailable: () async => false);
    await expectLater(store.write('k', 'v'), throwsA(unavailable));
    // A null read would tell the app lock that its passphrase is gone, and
    // the lock screen would then offer to turn the lock off.
    await expectLater(store.read('k'), throwsA(unavailable));
    await expectLater(store.delete('k'), throwsA(unavailable));
    await expectLater(
      store.read('k'),
      throwsA(isA<AppException>().having((e) => e.hint, 'hint', contains('KeePassXC'))),
    );
  });

  test('with a Secret Service, or when that cannot be told, the store is used as before', () async {
    for (final answer in [true, null]) {
      final memory = MemorySecretStore();
      final (store, status) = await openCredentialStore(
        linux: true,
        secretServiceAvailable: () async => answer,
        open: () => memory,
      );
      expect(store, same(memory), reason: 'answer $answer');
      expect(status.isAvailable, isTrue);
    }
  });

  test('other systems never ask for a Secret Service', () async {
    final memory = MemorySecretStore();
    final (store, status) = await openCredentialStore(
      linux: false,
      secretServiceAvailable: () => fail('asked'),
      open: () => memory,
    );
    expect(store, same(memory));
    expect(status.isAvailable, isTrue);
  });
}
