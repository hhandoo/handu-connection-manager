import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/platform_info.dart';
import '../../core/security/validators.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/interfaces/secret_store.dart';
import '../../domain/services/ssh_certificate.dart';
import '../../domain/services/ssh_key_codec.dart';
import '../activity/activity_recorder.dart';

final _log = Logger('vault');

/// The secrets that belong to one saved record, under one dotted naming
/// scheme keyed by the record's stable id: `connection.<id>.` or
/// `group.<id>.`. Deleting the record deletes everything under its prefix.
class SecretScope {
  SecretScope._(this.kind, this.ownerId) {
    if (!_id.hasMatch(ownerId)) throw ArgumentError.value(ownerId, 'ownerId', 'not usable in a secret name');
  }

  /// Secrets of the SSH connection [id].
  factory SecretScope.connection(String id) => SecretScope._('connection', id);

  /// Secrets of the group [id] (its settings).
  factory SecretScope.group(String id) => SecretScope._('group', id);

  /// Ids are uuids; anything with a dot or empty could widen the prefix to
  /// other records' secrets.
  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

  /// Whether a record with [id] can have secrets. Records imported from old
  /// or hand-made files may have ids that cannot (`web.prod`); they keep
  /// plain environment variables only.
  static bool isUsableId(String id) => _id.hasMatch(id);

  final String kind;
  final String ownerId;

  /// Every secret of the record starts with this.
  String get prefix => '$kind.$ownerId.';

  /// Where the value of the secret environment variable [varId] is stored.
  String envRef(String varId) {
    if (!ConnectionEnvVar.isValidId(varId)) throw ArgumentError.value(varId, 'varId', 'not usable in a secret name');
    return '${prefix}env.$varId';
  }

  @override
  String toString() => 'SecretScope($prefix)';
}

/// The only place that combines credential metadata (SQLite) with secret
/// material (OS credential store). UI and SSH code go through here.
///
/// Write ordering: the secret is stored first and the metadata row second,
/// so a crash can at worst leave an orphaned secret, never a row that
/// points to nothing. Deletion removes the row first, then the secret.
///
/// A row names its secret, but the vault only ever reads, writes or deletes
/// the name that belongs to that row's id ([passwordRef], [privateKeyRef],
/// [passphraseRef]). A row that names anything else, such as one from a
/// tampered database backup naming the app lock's verifier, gets nothing.
class CredentialVault {
  CredentialVault({
    required this.secrets,
    required this.credentials,
    required this.keys,
    SecretStore? sessionStore,
    this.activity,
    this.connections,
    this.groups,
  }) : _session = sessionStore;

  final SecretStore secrets;
  final CredentialRepository credentials;
  final SshKeyRepository keys;

  /// Needed by [deleteConnection].
  final ConnectionRepository? connections;

  /// Needed by [deleteGroup].
  final GroupRepository? groups;

  /// Records which credentials and keys were added, changed or removed (never
  /// their values) in the local activity history.
  final ActivityRecorder? activity;

  Future<void> _record(String action, String summary, {Map<String, Object?> details = const {}, String? secret}) =>
      activity?.record(
        ActivityCategory.credential,
        action,
        outcome: ActivityOutcome.success,
        summary: summary,
        details: details,
        secrets: [secret],
      ) ??
      Future.value();

  /// Optional in-memory cache for secrets the user entered with
  /// "don't remember" during this session.
  final SecretStore? _session;
  static const _uuid = Uuid();

  /// Where the password of credential [id] is stored.
  static String passwordRef(String id) => 'credential.$id.password';

  /// Where the private key of key [id] is stored.
  static String privateKeyRef(String id) => 'key.$id.private';

  /// The private-key name of a security key: nothing is stored under it,
  /// the key handle stays in the agent and the hardware.
  static String noPrivateKeyRef(String id) => 'key.$id.none';

  /// Where the remembered passphrase of key [id] is stored.
  static String passphraseRef(String id) => 'key.$id.passphrase';

  /// The key that encrypts typed command history. Deleting it makes every
  /// stored command unreadable.
  static const commandHistoryKeyRef = 'command-history.key.v1';

  /// Set while biometric unlock of the app lock is on. The flag lives here,
  /// not in the database, so editing the database cannot turn it on.
  static const appLockBiometricRef = 'app.lock.biometric';

  /// [ref] when it is the one that belongs to the record, otherwise null
  /// (and a warning in the log).
  static String? _owned(String ref, String expected, String what) {
    if (ref == expected) return ref;
    _log.warn('Ignored a $what reference that does not belong to its record');
    return null;
  }

  // ---------------------------------------------------------------- passwords

  Future<CredentialMetadata> savePassword({
    String? existingId,
    required String label,
    String username = '',
    String? password,
  }) async {
    final now = DateTime.now();
    final existing = existingId == null ? null : await credentials.getById(existingId);
    if (existing == null && (password == null || password.isEmpty)) {
      throw AppException(FailureKind.validation, 'A password is required.');
    }
    final id = existing?.id ?? _uuid.v4();
    final ref = passwordRef(id);
    if (password != null && password.isNotEmpty) {
      await secrets.write(ref, password);
    }
    final meta = existing != null && existing.secretRef == ref
        ? existing.copyWith(label: label, username: username, updatedAt: now)
        : CredentialMetadata(
            id: id,
            label: label,
            username: username,
            secretRef: ref,
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
            lastUsedAt: existing?.lastUsedAt,
          );
    await credentials.upsert(meta);
    _log.event('Password credential saved', {'credentialId': id});
    final changed = password != null && password.isNotEmpty;
    await _record(
      existing == null ? 'credential_added' : 'credential_updated',
      existing == null
          ? 'Saved the password "${meta.label}"'
          : 'Updated the password "${meta.label}"${changed ? ' (new password)' : ''}',
      secret: password,
    );
    return meta;
  }

  Future<String?> readPassword(String credentialId) async {
    final meta = await credentials.getById(credentialId);
    if (meta == null) return null;
    final ref = _owned(meta.secretRef, passwordRef(meta.id), 'password');
    return ref == null ? null : secrets.read(ref);
  }

  Future<void> deleteCredential(String credentialId) async {
    final meta = await credentials.getById(credentialId);
    if (meta == null) return;
    await credentials.delete(credentialId);
    await secrets.delete(passwordRef(meta.id));
    _log.event('Credential deleted', {'credentialId': credentialId});
    await _record('credential_deleted', 'Deleted the password "${meta.label}"');
  }

  // --------------------------------------------------------------------- keys

  Future<SshKeyMetadata> importKey({
    required String label,
    required String privatePem,
    String? passphrase,
    bool rememberPassphrase = false,
    SshKeySource source = SshKeySource.imported,
  }) async {
    final info = SshKeyCodec.inspect(privatePem, passphrase: passphrase);
    if (info.encrypted && passphrase != null && passphrase.isNotEmpty) {
      // Validate the passphrase now rather than at the first connection.
      await SshKeyCodec.decodeInBackground(privatePem, passphrase: passphrase);
    }
    final existing = (await keys.getAll()).where((k) => k.fingerprint == info.fingerprint).firstOrNull;
    if (existing != null) {
      throw AppException(FailureKind.validation, 'This key is already saved as "${existing.label}".');
    }
    final id = _uuid.v4();
    final now = DateTime.now();
    final privateRef = privateKeyRef(id);
    String? passRef;
    await secrets.write(privateRef, privatePem.trim());
    if (info.encrypted && rememberPassphrase && passphrase != null && passphrase.isNotEmpty) {
      passRef = passphraseRef(id);
      await secrets.write(passRef, passphrase);
    }
    final meta = SshKeyMetadata(
      id: id,
      label: label.trim().isEmpty ? (info.comment.isEmpty ? info.algorithm : info.comment) : label.trim(),
      algorithm: info.algorithm,
      publicKey: info.publicKey,
      fingerprint: info.fingerprint,
      comment: info.comment,
      encrypted: info.encrypted,
      privateKeyRef: privateRef,
      passphraseRef: passRef,
      source: source,
      createdAt: now,
      updatedAt: now,
    );
    try {
      await keys.upsert(meta);
    } on Object {
      await secrets.delete(privateRef);
      if (passRef != null) await secrets.delete(passRef);
      rethrow;
    }
    _log.event('SSH key stored', {'keyId': id, 'algorithm': info.algorithm, 'fingerprint': info.fingerprint});
    await _record(
      source == SshKeySource.generated ? 'key_generated' : 'key_imported',
      '${source == SshKeySource.generated ? 'Generated' : 'Imported'} the SSH key "${meta.label}"',
      details: {'algorithm': info.algorithm, 'fingerprint': info.fingerprint},
      secret: passphrase,
    );
    return meta;
  }

  /// Saves a FIDO2 security key (`sk-*`) as a public-only reference, from
  /// its key file or its public key line. The file is only inspected: its
  /// key handle is not decrypted or kept, and nothing goes into the
  /// credential store. Signing happens in the SSH agent.
  Future<SshKeyMetadata> importSecurityKey({required String label, required String text}) async {
    final (blob, comment) = securityKeyPublic(text);
    final fingerprint = SshKeyCodec.fingerprintOfBlob(blob);
    final existing = (await keys.getAll()).where((k) => k.fingerprint == fingerprint).firstOrNull;
    if (existing != null) {
      throw AppException(FailureKind.validation, 'This key is already saved as "${existing.label}".');
    }
    final id = _uuid.v4();
    final now = DateTime.now();
    final algorithm = SSHHostKey.getType(blob);
    final meta = SshKeyMetadata(
      id: id,
      label: label.trim().isEmpty ? (comment.isEmpty ? 'Security key' : comment) : label.trim(),
      algorithm: algorithm,
      publicKey: SshKeyCodec.publicKeyLine(blob, comment: comment),
      fingerprint: fingerprint,
      comment: comment,
      encrypted: false,
      privateKeyRef: noPrivateKeyRef(id),
      source: SshKeySource.securityKey,
      createdAt: now,
      updatedAt: now,
    );
    await keys.upsert(meta);
    _log.event('Security key reference stored', {'keyId': id, 'algorithm': algorithm, 'fingerprint': fingerprint});
    await _record(
      'key_imported',
      'Added the security key "${meta.label}"',
      details: {'algorithm': algorithm, 'fingerprint': fingerprint},
    );
    return meta;
  }

  /// The public key blob and comment of a security key file or public key
  /// line. Throws [AppException] for anything that is not an `sk-*` key.
  static (Uint8List, String) securityKeyPublic(String text) {
    final trimmed = text.trim();
    Uint8List blob;
    var comment = '';
    try {
      if (trimmed.contains('BEGIN OPENSSH PRIVATE KEY')) {
        // The public key sits unencrypted in the file's header.
        final pairs = OpenSSHKeyPairs.decode(SSHPem.decode(trimmed).content);
        if (pairs.publicKeys.isEmpty) throw const FormatException('no key');
        blob = pairs.publicKeys.first;
      } else {
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length < 2) throw const FormatException('not a key line');
        blob = base64.decode(parts[1]);
        comment = parts.skip(2).join(' ');
        if (SSHHostKey.getType(blob) != parts[0]) throw const FormatException('type mismatch');
      }
    } on Object {
      throw AppException(
        FailureKind.keyDecode,
        'This is not a security key file.',
        hint: 'Choose the id_ed25519_sk or id_ecdsa_sk file (or its .pub) that ssh-keygen -t ed25519-sk made.',
      );
    }
    final type = SSHHostKey.getType(blob);
    if (!type.startsWith('sk-')) {
      throw AppException(
        FailureKind.keyDecode,
        'This is a $type key, not a security key.',
        hint: 'Import ordinary keys with "Import key".',
      );
    }
    return (blob, comment);
  }

  /// Attaches a user certificate to [key]: its [certificate] text, or a
  /// [certificatePath] read again at every connection. Passing neither
  /// removes it. The certificate must belong to the key and be a user
  /// certificate; a file is checked now and again at every connection.
  Future<SshKeyMetadata> setCertificate(SshKeyMetadata key, {String? certificate, String? certificatePath}) async {
    final text = certificate?.trim();
    final path = certificatePath?.trim();
    SshCertificate? cert;
    if (text != null && text.isNotEmpty) cert = checkCertificate(key, text);
    if (path != null && path.isNotEmpty) {
      if (Validators.certificatePath(path, windows: PlatformInfo.isWindows) case final problem?) {
        throw AppException(FailureKind.validation, problem);
      }
    }
    final updated = key.copyWith(
      certificate: () => text == null || text.isEmpty ? null : text,
      certificatePath: () => path == null || path.isEmpty ? null : path,
      updatedAt: DateTime.now(),
    );
    await keys.upsert(updated);
    await _record(
      updated.hasCertificate ? 'key_certificate_set' : 'key_certificate_removed',
      updated.hasCertificate
          ? 'Attached a certificate to the SSH key "${key.label}"'
          : 'Removed the certificate of the SSH key "${key.label}"',
      details: {
        'fingerprint': key.fingerprint,
        if (cert != null) 'serial': cert.serial,
        if (cert != null) 'ca': cert.caFingerprint,
        if (path != null && path.isNotEmpty) 'file': true,
      },
    );
    return updated;
  }

  /// Reads [text] as a user certificate for [key]. Throws [AppException]
  /// with what is wrong.
  static SshCertificate checkCertificate(SshKeyMetadata key, String text) {
    final SshCertificate cert;
    try {
      cert = SshCertificate.parse(text);
    } on FormatException catch (e) {
      throw AppException(FailureKind.validation, 'This is not a user certificate: ${e.message}');
    }
    if (cert.publicKeyFingerprint != key.fingerprint) {
      throw AppException(
        FailureKind.validation,
        'This certificate is for another key (${cert.publicKeyFingerprint}).',
        hint: 'Choose the -cert.pub file made for "${key.label}".',
      );
    }
    return cert;
  }

  Future<SshKeyMetadata> generateKey({
    required String label,
    required KeyAlgorithmChoice algorithm,
    String comment = '',
    String? passphrase,
    bool rememberPassphrase = false,
  }) async {
    final generated = await SshKeyCodec.generate(algorithm, comment: comment, passphrase: passphrase);
    return importKey(
      label: label,
      privatePem: generated.privatePem,
      passphrase: passphrase,
      rememberPassphrase: rememberPassphrase,
      source: SshKeySource.generated,
    );
  }

  Future<String?> readPrivateKey(String keyId) async {
    final meta = await keys.getById(keyId);
    if (meta == null) return null;
    final ref = _owned(meta.privateKeyRef, privateKeyRef(meta.id), 'private key');
    return ref == null ? null : secrets.read(ref);
  }

  Future<String?> readSavedPassphrase(SshKeyMetadata key) async {
    final saved = key.passphraseRef;
    if (saved != null) {
      final ref = _owned(saved, passphraseRef(key.id), 'passphrase');
      if (ref != null) return secrets.read(ref);
    }
    return _session?.read('session.key.${key.id}.passphrase');
  }

  /// Remembers a passphrase permanently (keyring) or for this session.
  Future<SshKeyMetadata> storePassphrase(SshKeyMetadata key, String passphrase, {required bool persist}) async {
    if (!persist) {
      await _session?.write('session.key.${key.id}.passphrase', passphrase);
      return key;
    }
    final ref = passphraseRef(key.id);
    await secrets.write(ref, passphrase);
    final updated = key.copyWith(passphraseRef: () => ref, updatedAt: DateTime.now());
    await keys.upsert(updated);
    await _record(
      'key_passphrase_saved',
      'Saved the passphrase of the SSH key "${key.label}" in the system credential store',
      secret: passphrase,
    );
    return updated;
  }

  Future<SshKeyMetadata> forgetPassphrase(SshKeyMetadata key) async {
    if (key.passphraseRef != null) await secrets.delete(passphraseRef(key.id));
    await _session?.delete('session.key.${key.id}.passphrase');
    final updated = key.copyWith(passphraseRef: () => null, updatedAt: DateTime.now());
    await keys.upsert(updated);
    await _record('key_passphrase_forgotten', 'Forgot the saved passphrase of the SSH key "${key.label}"');
    return updated;
  }

  Future<void> renameKey(SshKeyMetadata key, String label) =>
      keys.upsert(key.copyWith(label: label, updatedAt: DateTime.now()));

  Future<void> deleteKey(String keyId) async {
    final meta = await keys.getById(keyId);
    if (meta == null) return;
    await keys.delete(keyId);
    if (meta.privateKeyRef != noPrivateKeyRef(meta.id)) await secrets.delete(privateKeyRef(meta.id));
    if (meta.passphraseRef != null) await secrets.delete(passphraseRef(meta.id));
    _log.event('SSH key deleted', {'keyId': keyId});
    await _record('key_deleted', 'Deleted the SSH key "${meta.label}"', details: {'fingerprint': meta.fingerprint});
  }

  // ----------------------------------------------------------- scoped secrets

  /// Saves the secret environment values of [vars] for [scope] and returns
  /// the list to store in the database: the same variables with secret
  /// values empty.
  ///
  /// A secret variable with an empty value keeps the value saved before (the
  /// editor shows it masked and only sends a new one). Secrets of variables
  /// in [previous] that are gone, or are no longer secret, are deleted.
  Future<List<ConnectionEnvVar>> saveEnvVars(
    SecretScope scope,
    List<ConnectionEnvVar> vars, {
    List<ConnectionEnvVar> previous = const [],
  }) async {
    final problems = ConnectionEnvVar.validateAll(vars);
    if (problems.isNotEmpty) throw AppException(FailureKind.validation, problems.first);
    for (final v in vars) {
      if (v.secret && v.value.isNotEmpty) await secrets.write(scope.envRef(v.id), v.value);
    }
    final kept = {
      for (final v in vars)
        if (v.secret) v.id,
    };
    for (final old in previous) {
      if (old.secret && !kept.contains(old.id) && ConnectionEnvVar.isValidId(old.id)) {
        await secrets.delete(scope.envRef(old.id));
      }
    }
    return [for (final v in vars) v.secret ? v.copyWith(value: '') : v];
  }

  /// The saved value of the secret variable [varId], or null.
  Future<String?> readEnvSecret(SecretScope scope, String varId) => secrets.read(scope.envRef(varId));

  /// Name → value for [vars], with secret values read from the store. A
  /// secret whose value is missing is left out.
  Future<Map<String, String>> envValues(SecretScope scope, List<ConnectionEnvVar> vars) async {
    final out = <String, String>{};
    for (final v in vars) {
      final value = v.secret ? await readEnvSecret(scope, v.id) : v.value;
      if (value != null) out[v.name] = value;
    }
    return out;
  }

  /// Deletes every secret of [scope] and returns how many went.
  Future<int> forgetScope(SecretScope scope) => secrets.deleteByPrefix(scope.prefix);

  /// Deletes the connection [id] and then every secret saved for it. Its
  /// port-forwarding rules and command history go with the row.
  ///
  /// When the credential store cannot be reached the row is still deleted;
  /// the secrets left behind are named after an id nothing uses any more.
  Future<void> deleteConnection(String id) async {
    final repo = connections;
    if (repo == null) throw StateError('CredentialVault.deleteConnection needs the connection repository');
    final saved = await repo.getById(id);
    await repo.delete(id);
    // A record whose id cannot name secrets has none to forget.
    if (SecretScope.isUsableId(id)) await _forgetQuietly(SecretScope.connection(id), saved?.envVars ?? const []);
  }

  /// Deletes the group [id] (its subgroups and connections move up, its
  /// settings go with it) and then every secret saved for it.
  Future<void> deleteGroup(String id) async {
    final repo = groups;
    if (repo == null) throw StateError('CredentialVault.deleteGroup needs the group repository');
    await repo.delete(id);
    if (SecretScope.isUsableId(id)) await _forgetQuietly(SecretScope.group(id), const []);
  }

  /// Deletes the secrets of [known] one by one, then anything else under the
  /// scope's prefix. Failures are logged, not thrown: the record is gone.
  Future<void> _forgetQuietly(SecretScope scope, List<ConnectionEnvVar> known) async {
    try {
      for (final v in known) {
        if (v.secret && ConnectionEnvVar.isValidId(v.id)) await secrets.delete(scope.envRef(v.id));
      }
      await forgetScope(scope);
    } on Object catch (e) {
      _log.warn(
        'Could not delete the saved secrets of a deleted ${scope.kind}',
        error: e is AppException ? e.message : e.runtimeType,
      );
    }
  }

  /// Session-only password cache (used when the user types a password and
  /// chooses not to save it, so reconnects do not ask again).
  Future<void> cacheSessionPassword(String connectionKey, String password) async =>
      _session?.write('session.password.$connectionKey', password);

  Future<String?> sessionPassword(String connectionKey) async => _session?.read('session.password.$connectionKey');

  Future<void> clearSessionPassword(String connectionKey) async => _session?.delete('session.password.$connectionKey');
}
