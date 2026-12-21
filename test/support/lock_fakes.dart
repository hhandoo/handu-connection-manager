import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/data/secure/secure_secret_store.dart';
import 'package:handu_link/domain/interfaces/secret_store.dart';
import 'package:handu_link/features/terminal/workspace_controller.dart';
import 'package:handu_link/features/terminal/workspace_model.dart';

/// A credential store that can be made to fail, as a locked keyring does.
class FlakySecretStore implements SecretStore {
  FlakySecretStore([MemorySecretStore? inner]) : inner = inner ?? MemorySecretStore();
  final MemorySecretStore inner;
  bool failing = false;
  int reads = 0;

  Never _fail() => throw AppException(FailureKind.secureStorageUnavailable, 'The keyring is locked.');

  @override
  Future<String?> read(String key) async {
    reads++;
    if (failing) _fail();
    return inner.read(key);
  }

  @override
  Future<void> write(String key, String value) async => failing ? _fail() : inner.write(key, value);

  @override
  Future<void> delete(String key) async => failing ? _fail() : inner.delete(key);

  @override
  Future<int> deleteByPrefix(String prefix) async => failing ? _fail() : inner.deleteByPrefix(prefix);

  @override
  Future<SecretStoreStatus> probe() => inner.probe();
}

/// A terminal tab is open (its session does not matter here).
class OneTabOpen extends WorkspaceController {
  @override
  WorkspaceState build() {
    super.build();
    return const WorkspaceState(
      tabs: [WorkspaceTab(id: 't', root: PaneLeaf('p', 's'), focusedSessionId: 's')],
    );
  }
}
