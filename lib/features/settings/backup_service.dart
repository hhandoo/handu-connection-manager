import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:logging/logging.dart';

import '../../app/configuration/app_identity.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/interfaces/secret_store.dart';
import '../../domain/protocols/protocol.dart';
import '../activity/activity_recorder.dart';

final _log = Logger('backup');

class ExportOptions {
  const ExportOptions({this.includeSecrets = false, this.passphrase});

  /// Include passwords and private keys. Requires [passphrase].
  final bool includeSecrets;

  /// Encrypts the whole export when non-empty.
  final String? passphrase;
}

class ImportSummary {
  int connections = 0;
  int groups = 0;
  int snippets = 0;
  int forwards = 0;
  int knownHosts = 0;
  int credentials = 0;
  int keys = 0;
  int terminalProfiles = 0;
  int endpoints = 0;
  int sftpServers = 0;
  final warnings = <String>[];

  @override
  String toString() =>
      '$connections connections, $groups groups, $credentials credentials, $keys keys, '
      '$snippets snippets, $forwards forwards, $knownHosts known hosts'
      '${endpoints > 0 ? ', $endpoints endpoints' : ''}'
      '${sftpServers > 0 ? ', $sftpServers SFTP servers' : ''}';
}

/// Portable export/import of the user's configuration.
///
/// Plain exports contain metadata only (connections reference credentials
/// by id). Secrets are only ever exported inside an encrypted envelope:
/// AES-256-GCM with a key derived by Argon2id (19 MiB, t=2, p=1 — the
/// OWASP minimum profile) from a user passphrase, random 16-byte salt and
/// 12-byte nonce.
class BackupService {
  BackupService({
    required this.connections,
    required this.groups,
    required this.snippets,
    required this.forwards,
    required this.knownHosts,
    required this.credentials,
    required this.keys,
    required this.terminalProfiles,
    required this.secrets,
    required this.transaction,
    this.endpoints,
    this.sftpProfiles,
    this.activity,
  });

  /// Saved SFTP servers. Exports from before 0.3 simply have none.
  final SftpProfileRepository? sftpProfiles;

  /// Saved endpoints. Exports from versions without them simply have none.
  final EndpointRepository? endpoints;

  /// Records exports and imports (never their content) in the local
  /// activity history.
  final ActivityRecorder? activity;

  /// Runs an import atomically (Drift's `db.transaction`).
  final Future<ImportSummary> Function(Future<ImportSummary> Function() action) transaction;

  final ConnectionRepository connections;
  final GroupRepository groups;
  final SnippetRepository snippets;
  final PortForwardRepository forwards;
  final KnownHostRepository knownHosts;
  final CredentialRepository credentials;
  final SshKeyRepository keys;
  final TerminalProfileRepository terminalProfiles;
  final SecretStore secrets;

  static const plainFormat = 'handu-link-export';
  static const encryptedFormat = 'handu-link-encrypted';

  /// The formats that releases up to 0.3.1 wrote; their files still import.
  static const _plainFormats = {plainFormat, 'handu-connection-manager-export'};
  static const _encryptedFormats = {encryptedFormat, 'handu-connection-manager-encrypted'};

  Future<String> export(ExportOptions options) async {
    final hasPass = options.passphrase != null && options.passphrase!.isNotEmpty;
    if (options.includeSecrets && !hasPass) {
      throw AppException(
        FailureKind.validation,
        'Exports that include credentials must be encrypted with a passphrase.',
      );
    }
    final creds = await credentials.getAll();
    final keyList = await keys.getAll();
    final data = <String, Object?>{
      'connections': (await connections.getAll()).map((e) => e.toJson()).toList(),
      'groups': (await groups.getAll()).map((e) => e.toJson()).toList(),
      'snippets': (await snippets.getAll()).map((e) => e.toJson()).toList(),
      'forwards': (await forwards.getAll()).map((e) => e.toJson()).toList(),
      'knownHosts': (await knownHosts.getAll()).map((e) => e.toJson()).toList(),
      'terminalProfiles': (await terminalProfiles.getAll()).map((e) => e.toJson()).toList(),
      'endpoints': (await endpoints?.getAll() ?? const <Endpoint>[]).map((e) => e.toJson()).toList(),
      'sftpServers': (await sftpProfiles?.getAll() ?? const <SftpProfile>[]).map((e) => e.toJson()).toList(),
      'credentials': creds.map((e) => e.toJson()).toList(),
      'keys': keyList.map((e) => e.toJson()).toList(),
    };
    if (options.includeSecrets) {
      final secretMap = <String, Object?>{};
      for (final c in creds) {
        secretMap['credential:${c.id}'] = await secrets.read(c.secretRef);
      }
      for (final k in keyList) {
        secretMap['key:${k.id}'] = await secrets.read(k.privateKeyRef);
        if (k.passphraseRef != null) secretMap['keypass:${k.id}'] = await secrets.read(k.passphraseRef!);
      }
      data['secrets'] = secretMap;
    }
    final doc = {
      'format': plainFormat,
      'version': 1,
      'app': AppIdentity.name,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'includesSecrets': options.includeSecrets,
      'data': data,
    };
    final json = const JsonEncoder.withIndent('  ').convert(doc);
    _log.event('Export created', {'encrypted': hasPass, 'includesSecrets': options.includeSecrets});
    final out = hasPass ? await encrypt(json, options.passphrase!) : json;
    await activity?.record(
      ActivityCategory.configuration,
      'export',
      outcome: ActivityOutcome.success,
      summary:
          'Exported the configuration'
          '${options.includeSecrets ? ' with credentials' : ''}${hasPass ? ', encrypted' : ''}',
      details: {
        'connections': (data['connections']! as List).length,
        'encrypted': hasPass,
        'includesSecrets': options.includeSecrets,
      },
    );
    return out;
  }

  static bool isEncrypted(String content) {
    try {
      return _encryptedFormats.contains((jsonDecode(content) as Map<String, Object?>)['format']);
    } on Object {
      return false;
    }
  }

  // ---------------------------------------------------------------- crypto

  static Future<String> encrypt(String plaintext, String passphrase) => Isolate.run(() async {
    final rnd = Random.secure();
    final salt = List<int>.generate(16, (_) => rnd.nextInt(256));
    final key = await _deriveKey(passphrase, salt);
    final aes = AesGcm.with256bits();
    final nonce = aes.newNonce();
    final box = await aes.encrypt(utf8.encode(plaintext), secretKey: key, nonce: nonce);
    return const JsonEncoder.withIndent('  ').convert({
      'format': encryptedFormat,
      'version': 1,
      'kdf': {'name': 'argon2id', 'memoryKiB': 19456, 'iterations': 2, 'parallelism': 1, 'salt': base64.encode(salt)},
      'cipher': 'aes-256-gcm',
      'nonce': base64.encode(box.nonce),
      'ciphertext': base64.encode(box.cipherText),
      'mac': base64.encode(box.mac.bytes),
    });
  });

  static Future<String> decrypt(String envelope, String passphrase) async {
    final Map<String, Object?> doc;
    try {
      doc = jsonDecode(envelope) as Map<String, Object?>;
    } on Object {
      throw AppException(FailureKind.validation, 'The file is not a valid export.');
    }
    if (!_encryptedFormats.contains(doc['format'])) {
      throw AppException(FailureKind.validation, 'The file is not an encrypted export.');
    }
    final kdf = doc['kdf']! as Map<String, Object?>;
    if (kdf['name'] != 'argon2id' || doc['cipher'] != 'aes-256-gcm') {
      throw AppException(FailureKind.unsupported, 'Unsupported encryption parameters.');
    }
    return Isolate.run(() async {
      final key = await _deriveKey(
        passphrase,
        base64.decode(kdf['salt']! as String),
        memory: (kdf['memoryKiB'] as num).toInt(),
        iterations: (kdf['iterations'] as num).toInt(),
        parallelism: (kdf['parallelism'] as num).toInt(),
      );
      try {
        final clear = await AesGcm.with256bits().decrypt(
          SecretBox(
            base64.decode(doc['ciphertext']! as String),
            nonce: base64.decode(doc['nonce']! as String),
            mac: Mac(base64.decode(doc['mac']! as String)),
          ),
          secretKey: key,
        );
        return utf8.decode(clear);
      } on SecretBoxAuthenticationError {
        throw AppException(FailureKind.validation, 'Wrong passphrase, or the file has been modified.');
      }
    });
  }

  static Future<SecretKey> _deriveKey(
    String passphrase,
    List<int> salt, {
    int memory = 19456,
    int iterations = 2,
    int parallelism = 1,
  }) {
    if (memory > 1 << 20 || iterations > 64 || parallelism > 16) {
      throw AppException(FailureKind.unsupported, 'Encryption parameters are out of range.');
    }
    return Argon2id(
      memory: memory,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: 32,
    ).deriveKeyFromPassword(password: passphrase, nonce: salt);
  }

  // ---------------------------------------------------------------- import

  Future<ImportSummary> import(String content, {String? passphrase}) async {
    var text = content;
    if (isEncrypted(text)) {
      if (passphrase == null || passphrase.isEmpty) {
        throw AppException(FailureKind.validation, 'This export is encrypted; enter its passphrase.');
      }
      text = await decrypt(text, passphrase);
    }
    final Map<String, Object?> doc;
    try {
      doc = jsonDecode(text) as Map<String, Object?>;
    } on Object {
      throw AppException(FailureKind.validation, 'The file is not valid JSON.');
    }
    if (!_plainFormats.contains(doc['format'])) {
      throw AppException(FailureKind.validation, 'Not a ${AppIdentity.name} export.');
    }
    if ((doc['version'] as num?)?.toInt() != 1) {
      throw AppException(FailureKind.unsupported, 'Unsupported export version.');
    }
    final data = doc['data'];
    if (data is! Map<String, Object?>) {
      throw AppException(FailureKind.validation, 'The export is damaged: it contains no data.');
    }

    // All or nothing: a damaged entry must not leave half an import behind.
    // Secrets live outside the database, so overwritten values are put back.
    final replaced = <String, String?>{};
    Future<void> writeSecret(String ref, String value) async {
      if (!replaced.containsKey(ref)) replaced[ref] = await secrets.read(ref);
      await secrets.write(ref, value);
    }

    try {
      final summary = await transaction(() => _apply(data, writeSecret));
      await activity?.record(
        ActivityCategory.configuration,
        'import',
        outcome: summary.warnings.isEmpty ? ActivityOutcome.success : ActivityOutcome.info,
        summary: 'Imported $summary',
        details: {if (summary.warnings.isNotEmpty) 'warnings': summary.warnings.join(' ')},
      );
      return summary;
    } on Object catch (e) {
      for (final MapEntry(key: ref, value: previous) in replaced.entries) {
        previous == null ? await secrets.delete(ref) : await secrets.write(ref, previous);
      }
      await activity?.record(
        ActivityCategory.configuration,
        'import',
        outcome: ActivityOutcome.failure,
        summary: 'Import failed; nothing was imported',
        details: {'error': e is AppException ? e.message : 'The export is damaged or incompatible.'},
      );
      if (e is AppException) rethrow;
      throw AppException(
        FailureKind.validation,
        'The export is damaged or incompatible. Nothing was imported.',
        cause: e,
      );
    }
  }

  Future<ImportSummary> _apply(
    Map<String, Object?> data,
    Future<void> Function(String ref, String value) writeSecret,
  ) async {
    final secretMap = (data['secrets'] as Map<String, Object?>?) ?? const {};
    final summary = ImportSummary();
    List<Map<String, Object?>> list(String k) =>
        ((data[k] as List<Object?>?) ?? const []).whereType<Map<String, Object?>>().toList();

    // Groups: parents before children.
    final groupList = list('groups').map(ConnectionGroup.fromJson).toList();
    final tree = GroupTree(groupList);
    groupList.sort((a, b) => tree.depth(a.id).compareTo(tree.depth(b.id)));
    for (final g in groupList) {
      await groups.upsert(g);
      summary.groups++;
    }

    for (final p in list('terminalProfiles').map(TerminalProfile.fromJson)) {
      await terminalProfiles.upsert(p);
      summary.terminalProfiles++;
    }

    // Credentials and keys: only recreated when their secret is included,
    // otherwise connections referencing them would point at nothing.
    final importedCreds = <String>{};
    for (final c in list('credentials')) {
      final id = c['id']! as String;
      final secret = secretMap['credential:$id'] as String?;
      if (secret == null) continue;
      final ref = 'credential.$id.password';
      await writeSecret(ref, secret);
      final now = DateTime.now();
      await credentials.upsert(
        CredentialMetadata(
          id: id,
          label: (c['label'] as String?) ?? 'Imported credential',
          username: (c['username'] as String?) ?? '',
          secretRef: ref,
          createdAt: now,
          updatedAt: now,
        ),
      );
      importedCreds.add(id);
      summary.credentials++;
    }
    final importedKeys = <String>{};
    for (final k in list('keys')) {
      final id = k['id']! as String;
      final pem = secretMap['key:$id'] as String?;
      if (pem == null) continue;
      final privateRef = 'key.$id.private';
      await writeSecret(privateRef, pem);
      String? passRef;
      final pass = secretMap['keypass:$id'] as String?;
      if (pass != null) {
        passRef = 'key.$id.passphrase';
        await writeSecret(passRef, pass);
      }
      final now = DateTime.now();
      await keys.upsert(
        SshKeyMetadata(
          id: id,
          label: (k['label'] as String?) ?? 'Imported key',
          algorithm: k['algorithm']! as String,
          publicKey: k['publicKey']! as String,
          fingerprint: k['fingerprint']! as String,
          comment: (k['comment'] as String?) ?? '',
          encrypted: (k['encrypted'] as bool?) ?? false,
          privateKeyRef: privateRef,
          passphraseRef: passRef,
          source: SshKeySource.parse(k['source'] as String?),
          createdAt: now,
          updatedAt: now,
        ),
      );
      importedKeys.add(id);
      summary.keys++;
    }

    final existingCreds = (await credentials.getAll()).map((c) => c.id).toSet()..addAll(importedCreds);
    final existingKeys = (await keys.getAll()).map((k) => k.id).toSet()..addAll(importedKeys);
    final existingProfiles = (await terminalProfiles.getAll()).map((p) => p.id).toSet();
    final existingGroups = (await groups.getAll()).map((g) => g.id).toSet();

    final profiles = list('connections').map(ConnectionProfile.fromJson).toList();
    // First pass without jump hosts (they may reference later rows).
    for (final p in profiles) {
      var fixed = p.copyWith(jumpHostId: () => null);
      if (p.credentialId != null && !existingCreds.contains(p.credentialId)) {
        fixed = fixed.copyWith(credentialId: () => null);
        summary.warnings.add('"${p.name}": its saved password was not included; you will be asked for it.');
      }
      if (p.keyId != null && !existingKeys.contains(p.keyId)) {
        fixed = fixed.copyWith(keyId: () => null);
        summary.warnings.add('"${p.name}": its SSH key was not included; select a key before connecting.');
      }
      if (p.terminalProfileId != null && !existingProfiles.contains(p.terminalProfileId)) {
        fixed = fixed.copyWith(terminalProfileId: () => null);
      }
      if (p.groupId != null && !existingGroups.contains(p.groupId)) {
        fixed = fixed.copyWith(groupId: () => null);
      }
      // An import never loosens what the app may run on a server: a file
      // from before policies existed would otherwise reset them all.
      final local = (await connections.getById(p.id))?.executionPolicy;
      if (local != null && local.isStricterThan(fixed.executionPolicy)) {
        fixed = fixed.copyWith(executionPolicy: local);
        summary.warnings.add(
          '"${p.name}": kept "${local.label}" for commands from the app; the file allowed more. '
          'Change it in the connection if you meant to.',
        );
      }
      await connections.upsert(fixed);
      summary.connections++;
    }
    final ids = profiles.map((p) => p.id).toSet();
    for (final p in profiles.where((p) => p.jumpHostId != null)) {
      if (!ids.contains(p.jumpHostId) && await connections.getById(p.jumpHostId!) == null) continue;
      final current = await connections.getById(p.id);
      if (current != null) await connections.upsert(current.copyWith(jumpHostId: () => p.jumpHostId));
    }

    for (final f in list('forwards').map(PortForwardRule.fromJson)) {
      if (await connections.getById(f.connectionId) == null) continue;
      await forwards.upsert(f);
      summary.forwards++;
    }
    for (final s in list('snippets').map(CommandSnippet.fromJson)) {
      await snippets.upsert(s);
      summary.snippets++;
    }
    final hosts = list('knownHosts').map(KnownHost.fromJson).toList();
    await knownHosts.addAll(hosts);
    summary.knownHosts = hosts.length;

    final endpointRepository = endpoints;
    if (endpointRepository != null) {
      for (final e in list('endpoints').map(Endpoint.fromJson)) {
        if (e.descriptor?.store != ProtocolStore.endpoints) {
          summary.warnings.add('"${e.name}": ${e.protocol} endpoints are not supported by this version; skipped.');
          continue;
        }
        if (e.isHttp) {
          // The same rules as an address typed in the app: no secrets.
          try {
            HttpAddress.parse(e.uri.toString());
          } on Object catch (error) {
            final reason = error is AppException ? error.message : 'its address is not valid';
            summary.warnings.add('"${e.name}": skipped, $reason');
            continue;
          }
        }
        var fixed = e;
        if (e.credentialId != null && !existingCreds.contains(e.credentialId)) {
          fixed = fixed.copyWith(credentialId: () => null);
        }
        if (e.groupId != null && !existingGroups.contains(e.groupId)) fixed = fixed.copyWith(groupId: () => null);
        if (e.viaConnectionId != null && await connections.getById(e.viaConnectionId!) == null) {
          fixed = fixed.copyWith(viaConnectionId: () => null);
        }
        await endpointRepository.upsert(fixed);
        summary.endpoints++;
      }
    }
    final sftpRepository = sftpProfiles;
    if (sftpRepository != null) {
      for (final raw in list('sftpServers')) {
        final SftpProfile e;
        try {
          e = SftpProfile.fromJson(raw);
        } on Object {
          summary.warnings.add('An SFTP server in the file could not be read; skipped.');
          continue;
        }
        if (e.host.trim().isEmpty) {
          summary.warnings.add('"${e.name}": skipped, it has no host.');
          continue;
        }
        var fixed = e;
        if (e.credentialId != null && !existingCreds.contains(e.credentialId)) {
          fixed = fixed.copyWith(credentialId: () => null);
          summary.warnings.add('SFTP "${e.name}": its saved password was not included; you will be asked for it.');
        }
        if (e.keyId != null && !existingKeys.contains(e.keyId)) {
          fixed = fixed.copyWith(keyId: () => null);
          summary.warnings.add('SFTP "${e.name}": its SSH key was not included; select a key before connecting.');
        }
        if (e.groupId != null && !existingGroups.contains(e.groupId)) fixed = fixed.copyWith(groupId: () => null);
        if (e.jumpHostId != null && await connections.getById(e.jumpHostId!) == null) {
          fixed = fixed.copyWith(jumpHostId: () => null);
        }
        await sftpRepository.upsert(fixed);
        summary.sftpServers++;
      }
    }
    _log.event('Import completed', {'summary': summary.toString()});
    return summary;
  }
}

/// Uint8List helper kept here to avoid exporting crypto details elsewhere.
Uint8List randomBytes(int length) {
  final rnd = Random.secure();
  return Uint8List.fromList(List.generate(length, (_) => rnd.nextInt(256)));
}
