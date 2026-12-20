import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/settings/backup_service.dart';

import '../support/test_env.dart';

/// A row names the secret it belongs to, but the vault only touches the
/// name that belongs to the row's id. A tampered database (a restored
/// backup) can't use a row to read, overwrite or delete another secret.
void main() {
  late TestEnv env;
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  final at = DateTime(2026, 1, 2);
  const lockRef = 'app.lock.verifier';

  test('the names are the ones the app has always written', () {
    expect(CredentialVault.passwordRef('c'), 'credential.c.password');
    expect(CredentialVault.privateKeyRef('k'), 'key.k.private');
    expect(CredentialVault.passphraseRef('k'), 'key.k.passphrase');
  });

  test('a password row that names another secret reads and deletes nothing of it', () async {
    await AppLockVault(env.secrets).setPassphrase('open sesame');
    final verifier = env.secrets.debugValues[lockRef];
    await env.credentials.upsert(
      CredentialMetadata(id: 'c', label: 'planted', secretRef: lockRef, createdAt: at, updatedAt: at),
    );

    expect(await env.vault.readPassword('c'), isNull);
    final export = await BackupService(
      connections: env.connections,
      groups: env.groups,
      snippets: env.snippets,
      forwards: env.forwards,
      knownHosts: env.knownHosts,
      credentials: env.credentials,
      keys: env.keys,
      terminalProfiles: env.terminalProfiles,
      secrets: env.secrets,
      transaction: env.db.transaction,
    ).export(const ExportOptions(includeSecrets: true, passphrase: 'long passphrase'));
    final data = (jsonDecode(await BackupService.decrypt(export, 'long passphrase')) as Map<String, Object?>)['data'];
    expect(((data! as Map<String, Object?>)['secrets']! as Map<String, Object?>)['credential:c'], isNull);

    // Saving writes the row's own name and repairs the row.
    await env.vault.savePassword(existingId: 'c', label: 'planted', password: 'new password');
    expect(env.secrets.debugValues[lockRef], verifier);
    expect((await env.credentials.getById('c'))!.secretRef, 'credential.c.password');
    expect(await env.vault.readPassword('c'), 'new password');

    await env.credentials.upsert(
      CredentialMetadata(id: 'c', label: 'planted', secretRef: lockRef, createdAt: at, updatedAt: at),
    );
    await env.vault.deleteCredential('c');
    expect(env.secrets.debugValues[lockRef], verifier);
    expect(env.secrets.debugValues.keys, [lockRef], reason: 'its own password went');
    expect(await AppLockVault(env.secrets).verify('open sesame'), isTrue);
  });

  test('a key row that names other secrets reads, writes and deletes nothing of them', () async {
    await AppLockVault(env.secrets).setPassphrase('open sesame');
    await env.secrets.write('credential.other.password', 'hunter22');
    final before = Map.of(env.secrets.debugValues);
    final key = SshKeyMetadata(
      id: 'k',
      label: 'planted',
      algorithm: 'ssh-ed25519',
      publicKey: 'ssh-ed25519 AAAA',
      fingerprint: 'SHA256:x',
      encrypted: true,
      privateKeyRef: lockRef,
      passphraseRef: 'credential.other.password',
      createdAt: at,
      updatedAt: at,
    );
    await env.keys.upsert(key);

    expect(await env.vault.readPrivateKey('k'), isNull);
    expect(await env.vault.readSavedPassphrase(key), isNull);
    final stored = await env.vault.storePassphrase(key, 'key pass', persist: true);
    expect(stored.passphraseRef, 'key.k.passphrase');
    expect(env.secrets.debugValues['key.k.passphrase'], 'key pass');
    await env.vault.forgetPassphrase(key);
    await env.vault.deleteKey('k');
    expect(env.secrets.debugValues, before);
  });
}
