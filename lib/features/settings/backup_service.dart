import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../app/configuration/app_identity.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/platform_info.dart';
import '../../core/security/validators.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/interfaces/secret_store.dart';
import '../../domain/protocols/protocol.dart';
import '../../domain/services/connection_settings_resolver.dart';
import '../../domain/services/known_hosts.dart';
import '../../domain/services/ssh_certificate.dart';
import '../../domain/services/ssh_key_codec.dart';
import '../activity/activity_recorder.dart';
import '../credentials/credential_vault.dart';

final _log = Logger('backup');

class ExportOptions {
  const ExportOptions({this.includeSecrets = false, this.passphrase});

  /// Include passwords and private keys. Requires a [passphrase] of at least
  /// [BackupService.minSecretsPassphraseLength] characters.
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
  int proxies = 0;
  int groupSettings = 0;

  /// Records left as they were because one with the same id is saved here.
  int kept = 0;

  /// Records saved here that the file's replaced.
  int replaced = 0;
  final warnings = <String>[];

  /// Shown to the user after an import, so counts of one read in the singular.
  @override
  String toString() =>
      '${_count(connections, 'connection', 'connections')}, ${_count(groups, 'group', 'groups')}, '
      '${_count(credentials, 'credential', 'credentials')}, ${_count(keys, 'key', 'keys')}, '
      '${_count(snippets, 'snippet', 'snippets')}, ${_count(forwards, 'forward', 'forwards')}, '
      '${_count(knownHosts, 'known host', 'known hosts')}'
      '${endpoints > 0 ? ', ${_count(endpoints, 'endpoint', 'endpoints')}' : ''}'
      '${sftpServers > 0 ? ', ${_count(sftpServers, 'SFTP server', 'SFTP servers')}' : ''}'
      '${proxies > 0 ? ', ${_count(proxies, 'proxy', 'proxies')}' : ''}'
      '${groupSettings > 0 ? ', ${_count(groupSettings, 'group setting', 'group settings')}' : ''}';

  static String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
}

/// The kinds of record an export holds, apart from known hosts, in the order
/// they are shown.
enum ImportKind {
  connections('connections'),
  sftpServers('SFTP servers'),
  endpoints('endpoints'),
  proxies('proxies'),
  groups('groups'),
  snippets('snippets'),
  forwards('forwarding rules'),
  terminalProfiles('terminal profiles'),
  credentials('saved passwords'),
  keys('SSH keys');

  const ImportKind(this.label);
  final String label;
}

/// What an export file holds, read and checked before anything is written.
/// [BackupService.apply] writes it.
class ImportPreview {
  ImportPreview._(this._file, this.counts, this.existing, this.unsafeKnownHosts, this.startupCommands);

  final _ExportFile _file;

  /// How many records of each kind the file holds (passwords and keys only
  /// when the file includes them).
  final Map<ImportKind, int> counts;

  /// Of those, how many have the id of a record saved here.
  final Map<ImportKind, int> existing;

  /// Known hosts in the file.
  int get knownHosts => _file.knownHosts.length;

  /// Known hosts that would be skipped: patterns with wildcards, lists or
  /// negation.
  final int unsafeKnownHosts;

  /// Records in the file that have the id of a record saved here.
  int get existingTotal => existing.values.fold(0, (a, b) => a + b);

  bool get isEmpty => knownHosts == 0 && counts.values.every((n) => n == 0);

  /// Connections new here whose startup command would run as soon as a
  /// terminal to them opens, with the command as it would be saved. They are
  /// imported without it unless the user keeps them.
  final List<({String name, String command})> startupCommands;

  /// Endpoints in the file that trust one exact certificate. The trust comes
  /// in only with the host keys (`importKnownHosts`).
  int get pinnedCertificates => _file.endpoints.where((e) => e.http.pinnedCertificate != null).length;
}

typedef _FileCredential = ({String id, String label, String username, String secret});
typedef _FileKey = ({
  String id,
  String label,
  String? publicKey,
  String? fingerprint,
  SshKeySource source,
  String pem,
  String? passphrase,
  String? certificate,
  String? certificatePath,
});

/// An export file's records, parsed; parents come before their groups.
class _ExportFile {
  _ExportFile({
    required this.groups,
    required this.terminalProfiles,
    required this.credentials,
    required this.keys,
    required this.connections,
    required this.forwards,
    required this.snippets,
    required this.knownHosts,
    required this.endpoints,
    required this.sftpServers,
    required this.unreadableSftpServers,
    required this.proxies,
    required this.groupSettings,
    required this.envSecrets,
  });

  final List<ConnectionGroup> groups;
  final List<TerminalProfile> terminalProfiles;
  final List<_FileCredential> credentials;
  final List<_FileKey> keys;
  final List<ConnectionProfile> connections;
  final List<PortForwardRule> forwards;
  final List<CommandSnippet> snippets;
  final List<KnownHost> knownHosts;
  final List<Endpoint> endpoints;
  final List<SftpProfile> sftpServers;
  final int unreadableSftpServers;
  final List<NetworkProxy> proxies;
  final List<GroupDefaults> groupSettings;

  /// Secret environment values, by their credential-store name
  /// (`connection.<id>.env.<varId>`, `group.<id>.env.<varId>`).
  final Map<String, String> envSecrets;
}

/// Portable export/import of the user's configuration.
///
/// Plain exports contain metadata only (connections reference credentials
/// by id). Secrets are only ever exported inside an encrypted envelope:
/// AES-256-GCM with a key derived by Argon2id (64 MiB, t=3, p=1, the second
/// profile RFC 9106 recommends) from a user passphrase, random 16-byte salt
/// and 12-byte nonce. Files from earlier versions (19 MiB, t=2) still open:
/// the parameters are read from the file.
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
    this.proxies,
    this.groupSettings,
    this.activity,
    this.appSettings,
  });

  /// The app's settings now: an inherited field that no group sets takes
  /// the app default, in the export as in the app. Without it (older
  /// callers) such a field keeps its stored value.
  final AppSettings Function()? appSettings;

  /// Saved proxies. Exports from before 0.4 have none.
  final NetworkProxyRepository? proxies;

  /// Group settings. Exports from before 0.4 have none.
  final GroupSettingsRepository? groupSettings;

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

  /// Connections as they are used: every inherited field holds the value
  /// its group gives it, so a build without group settings, or an import
  /// that does not bring the groups' settings along, keeps working values.
  /// The `inheritedFields` list stays, for imports that do.
  ///
  /// Environment variables stay as stored: a group's secret values belong to
  /// the group and are exported with it, not copied into each connection.
  static List<ConnectionProfile> _flattened(
    List<ConnectionProfile> stored,
    List<ConnectionGroup> groups,
    List<GroupDefaults> defaults,
    AppSettings? app,
  ) {
    if (defaults.isEmpty && app == null) return stored;
    const resolver = ConnectionSettingsResolver();
    final byId = {for (final g in groups) g.id: g};
    final settingsById = {for (final d in defaults) d.groupId: d};
    return [
      for (final c in stored)
        c.inheritedFields.isEmpty
            ? c
            : resolver
                  .resolve(c, groups: byId, defaults: settingsById, appDefaults: app)
                  .copyWith(envVars: c.envVars, inheritedFields: c.inheritedFields),
    ];
  }

  Future<String> export(ExportOptions options) async {
    final hasPass = options.passphrase != null && options.passphrase!.isNotEmpty;
    if (options.includeSecrets && !hasPass) {
      throw AppException(
        FailureKind.validation,
        'Exports that include credentials must be encrypted with a passphrase.',
      );
    }
    // Such a file holds every password and key, often with the passphrases of
    // the keys, and is meant to leave this computer: it must resist guessing.
    if (options.includeSecrets && options.passphrase!.length < minSecretsPassphraseLength) {
      throw AppException(
        FailureKind.validation,
        'Exports that include saved passwords and keys need a passphrase of at least '
        '$minSecretsPassphraseLength characters.',
      );
    }
    final creds = await credentials.getAll();
    final keyList = await keys.getAll();
    final settingsList = await groupSettings?.getAll() ?? const <GroupDefaults>[];
    final groupList = await groups.getAll();
    final connectionList = _flattened(await connections.getAll(), groupList, settingsList, appSettings?.call());
    final data = <String, Object?>{
      'connections': connectionList.map((e) => e.toJson()).toList(),
      'groups': groupList.map((e) => e.toJson()).toList(),
      'snippets': (await snippets.getAll()).map((e) => e.toJson()).toList(),
      'forwards': (await forwards.getAll()).map((e) => e.toJson()).toList(),
      'knownHosts': (await knownHosts.getAll()).map((e) => e.toJson()).toList(),
      'terminalProfiles': (await terminalProfiles.getAll()).map((e) => e.toJson()).toList(),
      'endpoints': (await endpoints?.getAll() ?? const <Endpoint>[]).map((e) => e.toJson()).toList(),
      'sftpServers': (await sftpProfiles?.getAll() ?? const <SftpProfile>[]).map((e) => e.toJson()).toList(),
      'networkProxies': (await proxies?.getAll() ?? const <NetworkProxy>[]).map((e) => e.toJson()).toList(),
      'groupSettings': settingsList.map((e) => e.toJson()).toList(),
      'credentials': creds.map((e) => e.toJson()).toList(),
      'keys': keyList.map((e) => e.toJson()).toList(),
    };
    if (options.includeSecrets) {
      final secretMap = <String, Object?>{};
      // Only each record's own secret, whatever name its row holds.
      for (final c in creds) {
        secretMap['credential:${c.id}'] = await secrets.read(CredentialVault.passwordRef(c.id));
      }
      for (final k in keyList) {
        secretMap['key:${k.id}'] = await secrets.read(CredentialVault.privateKeyRef(k.id));
        if (k.passphraseRef != null) {
          secretMap['keypass:${k.id}'] = await secrets.read(CredentialVault.passphraseRef(k.id));
        }
      }
      // Secret environment values, under the names they are stored by.
      Future<void> envSecrets(SecretScope scope, List<ConnectionEnvVar> vars) async {
        for (final v in vars) {
          if (!v.secret || !ConnectionEnvVar.isValidId(v.id)) continue;
          final ref = scope.envRef(v.id);
          final value = await secrets.read(ref);
          if (value != null) secretMap['env:$ref'] = value;
        }
      }

      for (final c in connectionList) {
        if (_usableId(c.id)) await envSecrets(SecretScope.connection(c.id), c.envVars);
      }
      for (final d in settingsList) {
        if (_usableId(d.groupId)) await envSecrets(SecretScope.group(d.groupId), d.envVars ?? const []);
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

  /// The shortest passphrase an export that includes secrets may have.
  static const minSecretsPassphraseLength = 12;

  /// The key derivation of new exports. Opening a file uses the parameters it
  /// names, so files made with earlier, lighter ones still open.
  static const kdfMemoryKiB = 65536;
  static const kdfIterations = 3;
  static const kdfParallelism = 1;

  static Future<String> encrypt(String plaintext, String passphrase) => Isolate.run(() async {
    final rnd = Random.secure();
    final salt = List<int>.generate(16, (_) => rnd.nextInt(256));
    final key = await _deriveKey(
      passphrase,
      salt,
      memory: kdfMemoryKiB,
      iterations: kdfIterations,
      parallelism: kdfParallelism,
    );
    final aes = AesGcm.with256bits();
    final nonce = aes.newNonce();
    final box = await aes.encrypt(utf8.encode(plaintext), secretKey: key, nonce: nonce);
    return const JsonEncoder.withIndent('  ').convert({
      'format': encryptedFormat,
      'version': 1,
      'kdf': {
        'name': 'argon2id',
        'memoryKiB': kdfMemoryKiB,
        'iterations': kdfIterations,
        'parallelism': kdfParallelism,
        'salt': base64.encode(salt),
      },
      'cipher': 'aes-256-gcm',
      'nonce': base64.encode(box.nonce),
      'ciphertext': base64.encode(box.cipherText),
      'mac': base64.encode(box.mac.bytes),
    });
  });

  /// Limits on the key derivation an encrypted file may ask for, so a file
  /// cannot make opening it take minutes or gigabytes. The app's own exports
  /// use [kdfMemoryKiB], [kdfIterations] and [kdfParallelism].
  static const maxKdfMemoryKiB = 256 * 1024;
  static const maxKdfIterations = 10;
  static const maxKdfParallelism = 4;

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
    final kdf = doc['kdf'];
    if (kdf is! Map<String, Object?> || kdf['name'] != 'argon2id' || doc['cipher'] != 'aes-256-gcm') {
      throw AppException(FailureKind.unsupported, 'Unsupported encryption parameters.');
    }
    final List<int> salt, nonce, cipherText, mac;
    final int memory, iterations, parallelism;
    try {
      salt = base64.decode(kdf['salt']! as String);
      memory = (kdf['memoryKiB']! as num).toInt();
      iterations = (kdf['iterations']! as num).toInt();
      parallelism = (kdf['parallelism']! as num).toInt();
      nonce = base64.decode(doc['nonce']! as String);
      cipherText = base64.decode(doc['ciphertext']! as String);
      mac = base64.decode(doc['mac']! as String);
    } on Object {
      throw AppException(FailureKind.validation, 'The encrypted export is damaged.');
    }
    if (salt.length != 16 || nonce.length != 12 || mac.length != 16) {
      throw AppException(FailureKind.validation, 'The encrypted export is damaged.');
    }
    if (parallelism < 1 ||
        parallelism > maxKdfParallelism ||
        iterations < 1 ||
        iterations > maxKdfIterations ||
        memory < 8 * parallelism ||
        memory > maxKdfMemoryKiB) {
      throw AppException(FailureKind.unsupported, 'Encryption parameters are out of range.');
    }
    return Isolate.run(() async {
      final key = await _deriveKey(passphrase, salt, memory: memory, iterations: iterations, parallelism: parallelism);
      try {
        final clear = await AesGcm.with256bits().decrypt(
          SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
          secretKey: key,
        );
        return utf8.decode(clear);
      } on SecretBoxAuthenticationError {
        throw AppException(FailureKind.validation, 'Wrong passphrase, or the file has been modified.');
      } on FormatException {
        throw AppException(FailureKind.validation, 'The encrypted export is damaged.');
      }
    });
  }

  static Future<SecretKey> _deriveKey(
    String passphrase,
    List<int> salt, {
    required int memory,
    required int iterations,
    required int parallelism,
  }) {
    return Argon2id(
      memory: memory,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: 32,
    ).deriveKeyFromPassword(password: passphrase, nonce: salt);
  }

  // ---------------------------------------------------------------- import

  /// Groups nested deeper than this, or more of them, make a file invalid.
  static const maxGroupDepth = 32;
  static const maxGroups = 10000;

  /// Reads and checks an export without writing anything, and says what
  /// importing it would add and replace. Throws [AppException] for a file
  /// that cannot be imported.
  Future<ImportPreview> preview(String content, {String? passphrase}) async {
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
    final version = doc['version'];
    if (version is! num || version.toInt() != 1) {
      throw AppException(FailureKind.unsupported, 'Unsupported export version.');
    }
    final data = doc['data'];
    if (data is! Map<String, Object?>) {
      throw AppException(FailureKind.validation, 'The export is damaged: it contains no data.');
    }
    try {
      final file = _read(data);
      Future<Set<String>> ids<T>(Future<List<T>>? all, String Function(T) id) async =>
          (all == null ? <T>[] : await all).map(id).toSet();
      final local = {
        ImportKind.connections: await ids(connections.getAll(), (ConnectionProfile e) => e.id),
        ImportKind.sftpServers: await ids(sftpProfiles?.getAll(), (SftpProfile e) => e.id),
        ImportKind.endpoints: await ids(endpoints?.getAll(), (Endpoint e) => e.id),
        ImportKind.proxies: await ids(proxies?.getAll(), (NetworkProxy e) => e.id),
        ImportKind.groups: await ids(groups.getAll(), (ConnectionGroup e) => e.id),
        ImportKind.snippets: await ids(snippets.getAll(), (CommandSnippet e) => e.id),
        ImportKind.forwards: await ids(forwards.getAll(), (PortForwardRule e) => e.id),
        ImportKind.terminalProfiles: await ids(terminalProfiles.getAll(), (TerminalProfile e) => e.id),
        ImportKind.credentials: await ids(credentials.getAll(), (CredentialMetadata e) => e.id),
        ImportKind.keys: await ids(keys.getAll(), (SshKeyMetadata e) => e.id),
      };
      final inFile = {
        ImportKind.connections: [for (final e in file.connections) e.id],
        ImportKind.sftpServers: [
          if (sftpProfiles != null)
            for (final e in file.sftpServers) e.id,
        ],
        ImportKind.endpoints: [
          if (endpoints != null)
            for (final e in file.endpoints) e.id,
        ],
        ImportKind.proxies: [
          if (proxies != null)
            for (final e in file.proxies) e.id,
        ],
        ImportKind.groups: [for (final e in file.groups) e.id],
        ImportKind.snippets: [for (final e in file.snippets) e.id],
        ImportKind.forwards: [for (final e in file.forwards) e.id],
        ImportKind.terminalProfiles: [for (final e in file.terminalProfiles) e.id],
        ImportKind.credentials: [for (final e in file.credentials) e.id],
        ImportKind.keys: [for (final e in file.keys) e.id],
      };
      return ImportPreview._(
        file,
        {for (final MapEntry(:key, :value) in inFile.entries) key: value.length},
        {for (final MapEntry(:key, :value) in inFile.entries) key: value.where(local[key]!.contains).length},
        file.knownHosts.where((h) => !isSingleHostPattern(h.hostPattern)).length,
        [
          for (final c in file.connections)
            if (!local[ImportKind.connections]!.contains(c.id) && startupCommandLine(c.startupCommand).isNotEmpty)
              (name: c.name, command: startupCommandLine(c.startupCommand)),
        ],
      );
    } on Object catch (e) {
      throw await _failed(e);
    }
  }

  /// Writes what [preview] read, all or nothing.
  ///
  /// A record whose id is already saved here is left as it is unless
  /// [replaceExisting]. Known hosts are added only with [importKnownHosts],
  /// each under a new id, and never change or revoke an entry saved here; the
  /// certificates endpoints trust come in only with them too. New connections
  /// get their startup command (see [ImportPreview.startupCommands]) only with
  /// [keepStartupCommands].
  Future<ImportSummary> apply(
    ImportPreview preview, {
    bool replaceExisting = false,
    bool importKnownHosts = false,
    bool keepStartupCommands = false,
  }) async {
    // All or nothing: a damaged entry must not leave half an import behind.
    // Secrets live outside the database, so overwritten values are put back.
    final stale = <String>{};
    final replaced = <String, String?>{};
    Future<void> writeSecret(String ref, String value) async {
      if (!replaced.containsKey(ref)) replaced[ref] = await secrets.read(ref);
      stale.remove(ref);
      await secrets.write(ref, value);
    }

    try {
      final summary = await transaction(
        () => _apply(
          preview._file,
          writeSecret,
          stale.add,
          replace: replaceExisting,
          withKnownHosts: importKnownHosts,
          withStartupCommands: keepStartupCommands,
        ),
      );
      // Secrets of overwritten records that nothing names any more go only
      // once the import has been saved, so a failed one loses nothing.
      for (final ref in stale) {
        try {
          await secrets.delete(ref);
        } on Object catch (e) {
          _log.warn('Could not delete a secret the import replaced', error: e is AppException ? e.message : e);
        }
      }
      await activity?.record(
        ActivityCategory.configuration,
        'import',
        outcome: summary.warnings.isEmpty ? ActivityOutcome.success : ActivityOutcome.info,
        summary: 'Imported $summary',
        details: {
          if (summary.kept > 0) 'kept': summary.kept,
          if (summary.replaced > 0) 'replaced': summary.replaced,
          if (summary.warnings.isNotEmpty) 'warnings': summary.warnings.join(' '),
        },
      );
      return summary;
    } on Object catch (e) {
      for (final MapEntry(key: ref, value: previous) in replaced.entries) {
        previous == null ? await secrets.delete(ref) : await secrets.write(ref, previous);
      }
      throw await _failed(e);
    }
  }

  /// Reads an export and imports it: [preview] and then [apply].
  Future<ImportSummary> import(
    String content, {
    String? passphrase,
    bool replaceExisting = false,
    bool importKnownHosts = false,
    bool keepStartupCommands = false,
  }) async => apply(
    await preview(content, passphrase: passphrase),
    replaceExisting: replaceExisting,
    importKnownHosts: importKnownHosts,
    keepStartupCommands: keepStartupCommands,
  );

  /// Records a failed import and returns the error to throw.
  Future<AppException> _failed(Object e) async {
    await activity?.record(
      ActivityCategory.configuration,
      'import',
      outcome: ActivityOutcome.failure,
      summary: 'Import failed; nothing was imported',
      details: {'error': e is AppException ? e.message : 'The export is damaged or incompatible.'},
    );
    if (e is AppException) return e;
    return AppException(
      FailureKind.validation,
      'The export is damaged or incompatible. Nothing was imported.',
      cause: e,
    );
  }

  /// Whether a known-hosts [pattern] names a single host: no wildcards,
  /// lists, negation, spaces or control characters. Hashed names qualify.
  static bool isSingleHostPattern(String pattern) => pattern.isNotEmpty && !_notSingleHost.hasMatch(pattern);
  static final _notSingleHost = RegExp(r'[*?!,\s\x00-\x1f\x7f]');

  /// C0 control characters other than tab and newline.
  static final _controlCharacters = RegExp(r'[\x00-\x08\x0b-\x1f]');

  /// A startup command from a file as one line, the way the editor saves it:
  /// it is typed into the shell, so a line break would run a second command
  /// and other control characters would act as keys.
  static String startupCommandLine(String command) =>
      command.replaceAll(RegExp(r'[\t\r\n]+'), ' ').replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '').trim();

  static _ExportFile _read(Map<String, Object?> data) {
    final secretMap = (data['secrets'] as Map<String, Object?>?) ?? const {};
    List<Map<String, Object?>> list(String k) =>
        ((data[k] as List<Object?>?) ?? const []).whereType<Map<String, Object?>>().toList();

    final groupList = list('groups').map(ConnectionGroup.fromJson).toList();
    if (groupList.length > maxGroups) {
      throw AppException(FailureKind.validation, 'The file has more than $maxGroups groups.');
    }
    final depths = _groupDepths(groupList);
    groupList.sort((a, b) => depths[a.id]!.compareTo(depths[b.id]!));

    // Credentials and keys only count when their secret is included,
    // otherwise connections referencing them would point at nothing.
    final creds = <_FileCredential>[];
    for (final c in list('credentials')) {
      final id = c['id']! as String;
      final secret = secretMap['credential:$id'] as String?;
      if (secret == null) continue;
      creds.add((
        id: id,
        label: (c['label'] as String?) ?? 'Imported credential',
        username: (c['username'] as String?) ?? '',
        secret: secret,
      ));
    }
    final keyList = <_FileKey>[];
    for (final k in list('keys')) {
      final id = k['id']! as String;
      final pem = secretMap['key:$id'] as String?;
      if (pem == null) continue;
      keyList.add((
        id: id,
        label: (k['label'] as String?) ?? 'Imported key',
        publicKey: k['publicKey'] as String?,
        fingerprint: k['fingerprint'] as String?,
        source: SshKeySource.parse(k['source'] as String?),
        pem: pem.trim(),
        passphrase: secretMap['keypass:$id'] as String?,
        certificate: k['certificate'] as String?,
        certificatePath: k['certificatePath'] as String?,
      ));
    }
    final proxyList = <NetworkProxy>[];
    for (final raw in list('networkProxies')) {
      if (raw['id'] is String) proxyList.add(NetworkProxy.fromJson(raw));
    }
    final settings = <GroupDefaults>[];
    for (final raw in list('groupSettings')) {
      if (raw['groupId'] is String) settings.add(GroupDefaults.fromJson(raw));
    }
    final envSecrets = <String, String>{
      for (final MapEntry(:key, :value) in secretMap.entries)
        if (key.startsWith('env:') && value is String && _envRef.hasMatch(key.substring(4))) key.substring(4): value,
    };
    final sftp = <SftpProfile>[];
    var unreadableSftp = 0;
    for (final raw in list('sftpServers')) {
      try {
        sftp.add(SftpProfile.fromJson(raw));
      } on Object {
        unreadableSftp++;
      }
    }
    return _ExportFile(
      groups: groupList,
      terminalProfiles: list('terminalProfiles').map(TerminalProfile.fromJson).toList(),
      credentials: creds,
      keys: keyList,
      connections: list('connections').map(ConnectionProfile.fromJson).toList(),
      forwards: list('forwards').map(PortForwardRule.fromJson).toList(),
      snippets: list('snippets').map(CommandSnippet.fromJson).toList(),
      knownHosts: list('knownHosts').map(KnownHost.fromJson).toList(),
      endpoints: list('endpoints').map(Endpoint.fromJson).toList(),
      sftpServers: sftp,
      unreadableSftpServers: unreadableSftp,
      proxies: proxyList,
      groupSettings: settings,
      envSecrets: envSecrets,
    );
  }

  /// The names secret environment values are stored by; nothing else in a
  /// file's secrets is ever written as one.
  static final _envRef = RegExp(r'^(connection|group)\.[A-Za-z0-9_-]{1,128}\.env\.[A-Za-z0-9_-]{1,64}$');

  /// Whether a record id can name secrets (see [SecretScope]).
  static bool _usableId(String id) => RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(id);

  /// Whether certificate paths are Windows paths. Tests set it.
  static bool? debugWindowsPaths;
  static bool get _windows => debugWindowsPaths ?? PlatformInfo.isWindows;

  /// The most characters an imported certificate line may have.
  static const maxCertificateLength = 16 * 1024;

  /// How deep each group sits (0 at the top), worked out once per group.
  /// A parent that is not in the file counts as the top.
  static Map<String, int> _groupDepths(List<ConnectionGroup> list) {
    final byId = {for (final g in list) g.id: g};
    final depths = <String, int>{};
    for (final g in list) {
      final chain = <String>[];
      var base = -1;
      String? current = g.id;
      while (current != null) {
        final known = depths[current];
        if (known != null) {
          base = known;
          break;
        }
        final group = byId[current];
        if (group == null) break;
        if (chain.contains(current) || chain.length >= maxGroupDepth) {
          throw AppException(
            FailureKind.validation,
            'The groups in this file loop or are nested more than $maxGroupDepth deep.',
          );
        }
        chain.add(current);
        current = group.parentId;
      }
      if (base + chain.length >= maxGroupDepth) {
        throw AppException(
          FailureKind.validation,
          'The groups in this file loop or are nested more than $maxGroupDepth deep.',
        );
      }
      for (final id in chain.reversed) {
        depths[id] = ++base;
      }
    }
    return depths;
  }

  Future<ImportSummary> _apply(
    _ExportFile file,
    Future<void> Function(String ref, String value) writeSecret,
    void Function(String ref) forgetSecret, {
    required bool replace,
    required bool withKnownHosts,
    required bool withStartupCommands,
  }) async {
    final summary = ImportSummary();

    /// Whether to leave a record alone because one with its id is saved here.
    bool keep(bool exists) {
      if (!exists) return false;
      if (replace) {
        summary.replaced++;
        return false;
      }
      summary.kept++;
      return true;
    }

    final localGroups = {for (final g in await groups.getAll()) g.id};
    final fileGroups = {for (final g in file.groups) g.id};
    final writtenGroups = <String>{};
    for (final g in file.groups) {
      if (keep(localGroups.contains(g.id))) continue;
      writtenGroups.add(g.id);
      final parent = g.parentId;
      final orphan = parent != null && !fileGroups.contains(parent) && !localGroups.contains(parent);
      await groups.upsert(orphan ? g.copyWith(parentId: () => null) : g);
      summary.groups++;
    }

    final localProfiles = {for (final p in await terminalProfiles.getAll()) p.id};
    for (final p in file.terminalProfiles) {
      if (keep(localProfiles.contains(p.id))) continue;
      await terminalProfiles.upsert(p);
      summary.terminalProfiles++;
    }

    // A saved password or key may be linked to a record from the file only
    // when the file itself holds that secret, so nobody can point a stored
    // secret at a server of their choosing. "Proven" ids are those.
    final provenCreds = <String>{};
    final localCreds = {for (final c in await credentials.getAll()) c.id: c};
    for (final c in file.credentials) {
      final ref = CredentialVault.passwordRef(c.id);
      final local = localCreds[c.id];
      if (keep(local != null)) {
        if (local!.secretRef == ref && await secrets.read(ref) == c.secret) provenCreds.add(c.id);
        continue;
      }
      await writeSecret(ref, c.secret);
      final now = DateTime.now();
      await credentials.upsert(
        CredentialMetadata(
          id: c.id,
          label: c.label,
          username: c.username,
          secretRef: ref,
          createdAt: local?.createdAt ?? now,
          updatedAt: now,
        ),
      );
      provenCreds.add(c.id);
      summary.credentials++;
    }

    final provenKeys = <String>{};
    final localKeys = {for (final k in await keys.getAll()) k.id: k};
    for (final k in file.keys) {
      final privateRef = CredentialVault.privateKeyRef(k.id);
      final local = localKeys[k.id];
      if (local != null && !replace) {
        if (local.privateKeyRef == privateRef && (await secrets.read(privateRef))?.trim() == k.pem) {
          provenKeys.add(k.id);
        }
        keep(true);
        continue;
      }
      // What the file says about the key is checked against the key itself.
      final PrivateKeyInfo info;
      try {
        info = SshKeyCodec.inspect(k.pem, passphrase: k.passphrase);
      } on Object {
        summary.warnings.add('"${k.label}": the key could not be read; skipped. Import it again from its file.');
        continue;
      }
      keep(local != null);
      if (k.fingerprint != info.fingerprint || !_samePublicKey(k.publicKey, info.publicKey)) {
        summary.warnings.add('"${k.label}": the file named another public key; the one from the key itself is used.');
      }
      await writeSecret(privateRef, k.pem);
      String? passRef;
      if (k.passphrase != null) {
        passRef = CredentialVault.passphraseRef(k.id);
        await writeSecret(passRef, k.passphrase!);
      }
      var certificate = k.certificate?.trim();
      if (certificate != null && (certificate.isEmpty || certificate.length > maxCertificateLength)) {
        if (certificate.isNotEmpty) summary.warnings.add('"${k.label}": its certificate is too long; not imported.');
        certificate = null;
      }
      // Only a user certificate for this very key is kept.
      if (certificate != null) {
        try {
          final cert = SshCertificate.parse(certificate);
          if (cert.kind != SshCertificateKind.user || cert.publicKeyFingerprint != info.fingerprint) {
            throw const FormatException('Not for this key.');
          }
        } on FormatException {
          summary.warnings.add('"${k.label}": its certificate is not a user certificate for this key; not imported.');
          certificate = null;
        }
      }
      // The file is read at every connection: only a full path to a file on
      // this computer is kept, never a network share.
      var certificatePath = k.certificatePath?.trim();
      if (certificatePath != null && certificatePath.isNotEmpty) {
        if (Validators.certificatePath(certificatePath, windows: _windows) != null) {
          summary.warnings.add(
            '"${k.label}": its certificate file path was not imported. Choose the certificate file again.',
          );
          certificatePath = null;
        }
      }
      final now = DateTime.now();
      await keys.upsert(
        SshKeyMetadata(
          id: k.id,
          label: k.label,
          algorithm: info.algorithm,
          publicKey: info.publicKey,
          fingerprint: info.fingerprint,
          comment: info.comment,
          encrypted: info.encrypted,
          privateKeyRef: privateRef,
          passphraseRef: passRef,
          source: k.source,
          createdAt: local?.createdAt ?? now,
          updatedAt: now,
          certificate: certificate,
          certificatePath: certificatePath == null || certificatePath.isEmpty ? null : certificatePath,
        ),
      );
      provenKeys.add(k.id);
      summary.keys++;
    }

    final allCreds = {...localCreds.keys, ...provenCreds};
    final allKeys = {...localKeys.keys, ...provenKeys};
    final fileCreds = {for (final c in file.credentials) c.id};
    final fileKeys = {for (final k in file.keys) k.id};
    final existingProfiles = (await terminalProfiles.getAll()).map((p) => p.id).toSet();
    final existingGroups = (await groups.getAll()).map((g) => g.id).toSet();

    /// Whether a record may stay linked to secret [id]: the file holds that
    /// secret, or the record saved here under the same id already used it
    /// for the same host, port and user.
    bool mayUse(String id, Set<String> proven, {required bool sameTarget, String? localLink}) =>
        proven.contains(id) || (sameTarget && localLink == id);

    String passwordWarning(String name, String id) => fileCreds.contains(id)
        ? '$name: you kept your own saved password, so it is not linked; you will be asked for it.'
        : '$name: its saved password was not included; you will be asked for it.';
    String keyWarning(String name, String id) => fileKeys.contains(id)
        ? '$name: you kept your own SSH key, so it is not linked; select a key before connecting.'
        : '$name: its SSH key was not included; select a key before connecting.';

    // Proxies: a saved password stays linked only as for a connection.
    final proxyRepository = proxies;
    final localProxies = {for (final x in await proxyRepository?.getAll() ?? const <NetworkProxy>[]) x.id: x};
    if (proxyRepository != null) {
      for (final x in file.proxies) {
        if (x.host.trim().isEmpty || x.name.trim().isEmpty) {
          summary.warnings.add('A proxy in the file has no name or host; skipped.');
          continue;
        }
        final local = localProxies[x.id];
        if (keep(local != null)) continue;
        final sameTarget =
            local != null && _sameTarget(local.host, local.port, local.username, x.host, x.port, x.username);
        var fixed = x;
        final cred = x.credentialId;
        if (cred != null &&
            !(allCreds.contains(cred) &&
                mayUse(cred, provenCreds, sameTarget: sameTarget, localLink: local?.credentialId))) {
          fixed = fixed.copyWith(credentialId: () => null);
          summary.warnings.add(passwordWarning('Proxy "${x.name}"', cred));
        }
        await proxyRepository.upsert(fixed);
        summary.proxies++;
      }
    }
    final allProxies = {for (final x in await proxyRepository?.getAll() ?? const <NetworkProxy>[]) x.id};

    /// The environment variables to save for a record from the file. Secret
    /// values come only from the file; one saved here stays linked only when
    /// [keepLocal] (the same server), otherwise the variable gets a new id so
    /// that it names no saved secret and is asked for again.
    Future<List<ConnectionEnvVar>> importEnv(
      SecretScope scope,
      List<ConnectionEnvVar> vars,
      String owner, {
      required List<ConnectionEnvVar> local,
      required bool keepLocal,
    }) async {
      final out = <ConnectionEnvVar>[];
      final names = <String>{};
      final localSecrets = {
        for (final v in local)
          if (v.secret) v.id,
      };
      for (final v in vars) {
        final problem = v.validate();
        if (problem != null || !names.add(v.name) || out.length >= ConnectionEnvVar.maxCount) {
          summary.warnings.add('$owner: skipped the environment variable ${problem ?? '"${v.name}"'}');
          continue;
        }
        if (!v.secret) {
          out.add(v);
          continue;
        }
        final ref = scope.envRef(v.id);
        final value = file.envSecrets[ref];
        if (value != null && value.isNotEmpty) {
          await writeSecret(ref, value);
          out.add(v.copyWith(value: ''));
        } else if (keepLocal && localSecrets.contains(v.id)) {
          out.add(v.copyWith(value: ''));
        } else {
          out.add(ConnectionEnvVar(id: _uuid.v4(), name: v.name, secret: true));
          summary.warnings.add('$owner: the value of ${v.name} was not included; enter it again.');
        }
      }
      // The record is overwritten: secrets of its variables that are gone
      // would otherwise stay in the store, named by nothing.
      final kept = {
        for (final v in out)
          if (v.secret) v.id,
      };
      for (final id in localSecrets) {
        if (!kept.contains(id) && ConnectionEnvVar.isValidId(id)) forgetSecret(scope.envRef(id));
      }
      return out;
    }

    // A record that names a proxy this import cannot provide is skipped, not
    // saved without it: it would then connect directly, which is what the
    // proxy is there to prevent. The same goes for group settings, and for
    // connections that would inherit their proxy from such a group.
    final proxyMissingGroups = {
      for (final d in file.groupSettings)
        if (d.proxyId != null && !allProxies.contains(d.proxyId) && writtenGroups.contains(d.groupId)) d.groupId,
    };
    final groupTree = GroupTree(await groups.getAll());
    String proxyMissing(String owner) =>
        '$owner: skipped, its proxy was not in the file. Import the proxy too, or add the record again by hand.';

    final localConnections = {for (final c in await connections.getAll()) c.id: c};
    final written = <String>{};
    // First pass without jump hosts (they may reference later rows).
    for (final p in file.connections) {
      final local = localConnections[p.id];
      final ownProxyMissing = p.proxyId != null && !allProxies.contains(p.proxyId);
      final inheritsMissingProxy =
          p.groupId != null &&
          p.inheritedFields.contains(InheritableField.proxy) &&
          groupTree.ancestors(p.groupId!).any((g) => proxyMissingGroups.contains(g.id));
      if ((ownProxyMissing || inheritsMissingProxy) && (local == null || replace)) {
        summary.warnings.add(proxyMissing('"${p.name}"'));
        continue;
      }
      if (keep(local != null)) continue;
      final sameTarget =
          local != null && _sameTarget(local.host, local.port, local.username, p.host, p.port, p.username);
      var fixed = p.copyWith(jumpHostId: () => null);
      final cred = p.credentialId;
      if (cred != null &&
          !(allCreds.contains(cred) &&
              mayUse(cred, provenCreds, sameTarget: sameTarget, localLink: local?.credentialId))) {
        fixed = fixed.copyWith(credentialId: () => null);
        summary.warnings.add(passwordWarning('"${p.name}"', cred));
      }
      final key = p.keyId;
      if (key != null &&
          !(allKeys.contains(key) && mayUse(key, provenKeys, sameTarget: sameTarget, localLink: local?.keyId))) {
        fixed = fixed.copyWith(keyId: () => null);
        summary.warnings.add(keyWarning('"${p.name}"', key));
      }
      if (p.terminalProfileId != null && !existingProfiles.contains(p.terminalProfileId)) {
        fixed = fixed.copyWith(terminalProfileId: () => null);
      }
      if (p.groupId != null && !existingGroups.contains(p.groupId)) {
        fixed = fixed.copyWith(groupId: () => null);
      }
      // An import never loosens what the app may run on a server: a file
      // from before policies existed would otherwise reset them all. For the
      // same reason it does not change the command a saved server runs when
      // a terminal opens.
      if (local != null && local.executionPolicy.isStricterThan(fixed.executionPolicy)) {
        fixed = fixed.copyWith(executionPolicy: local.executionPolicy);
        summary.warnings.add(
          '"${p.name}": kept "${local.executionPolicy.label}" for commands from the app; the file allowed more. '
          'Change it in the connection if you meant to.',
        );
      }
      if (local != null && p.startupCommand.trim().isNotEmpty && p.startupCommand != local.startupCommand) {
        fixed = fixed.copyWith(startupCommand: local.startupCommand);
        summary.warnings.add(
          '"${p.name}": kept your startup command; the file had another. Change it in the connection if you meant to.',
        );
      } else if (local == null && p.startupCommand.trim().isNotEmpty) {
        // It would run, unseen, the first time a terminal to it opens.
        final line = startupCommandLine(p.startupCommand);
        if (!withStartupCommands) {
          fixed = fixed.copyWith(startupCommand: '');
          summary.warnings.add(
            '"${p.name}": its startup command was not imported. Add it in the connection if you want it.',
          );
        } else {
          fixed = fixed.copyWith(startupCommand: line);
          if (line != p.startupCommand.trim()) {
            summary.warnings.add('"${p.name}": removed line breaks and control characters from its startup command.');
          }
        }
      }
      // An import never lets a server use the keys in your agent more than
      // the connection saved here already did.
      final forwarding = local?.agentForwarding ?? AgentForwarding.off;
      if (p.agentForwarding.allowsMoreThan(forwarding)) {
        fixed = fixed.copyWith(agentForwarding: forwarding);
        summary.warnings.add(
          '"${p.name}": agent forwarding stays "${forwarding.label}"; the file had "${p.agentForwarding.label}". '
          'Change it in the connection if you meant to.',
        );
      }
      if (_usableId(p.id)) {
        fixed = fixed.copyWith(
          envVars: await importEnv(
            SecretScope.connection(p.id),
            p.envVars,
            '"${p.name}"',
            local: local?.envVars ?? const [],
            keepLocal: sameTarget,
          ),
        );
      } else {
        fixed = fixed.copyWith(
          envVars: [
            for (final v in p.envVars)
              if (!v.secret) v,
          ],
        );
      }
      await connections.upsert(fixed);
      written.add(p.id);
      summary.connections++;
    }
    for (final p in file.connections.where((p) => p.jumpHostId != null && written.contains(p.id))) {
      if (!written.contains(p.jumpHostId) && !localConnections.containsKey(p.jumpHostId)) continue;
      final current = await connections.getById(p.id);
      if (current != null) await connections.upsert(current.copyWith(jumpHostId: () => p.jumpHostId));
    }

    final settingsWritten = await _importGroupSettings(
      file,
      summary,
      groupsWritten: writtenGroups,
      keep: keep,
      importEnv: importEnv,
      provenCreds: provenCreds,
      provenKeys: provenKeys,
      allProxies: allProxies,
      withStartupCommands: withStartupCommands,
      replace: replace,
    );

    // A connection from the file takes settings from its groups only when
    // every group above it that has settings got them from this file too, so
    // a file cannot make its servers use a password, key or secret saved
    // here. Otherwise it keeps the values it was exported with.
    final settingsHere = {for (final d in await groupSettings?.getAll() ?? const <GroupDefaults>[]) d.groupId};
    final tree = GroupTree(await groups.getAll());
    for (final p in file.connections.where((p) => p.inheritedFields.isNotEmpty && written.contains(p.id))) {
      final chain = p.groupId == null ? const <ConnectionGroup>[] : tree.ancestors(p.groupId!);
      final withSettings = chain.where((g) => settingsHere.contains(g.id)).toList();
      final inherits = withSettings.isNotEmpty && withSettings.every((g) => settingsWritten.contains(g.id));
      if (inherits) continue;
      final current = await connections.getById(p.id);
      if (current != null) await connections.upsert(current.copyWith(inheritedFields: const {}));
      summary.warnings.add(
        '"${p.name}": uses the values it was exported with, not its group\'s settings, which were not imported.',
      );
    }

    // Forwarding rules pass the editor's checks, listen on this machine only
    // and wait to be started by hand.
    final allForwards = await forwards.getAll();
    final localForwards = {for (final f in allForwards) f.id};
    var autoStartOff = 0;
    for (final f in file.forwards) {
      if (await connections.getById(f.connectionId) == null) continue;
      final exists = localForwards.contains(f.id);
      if (exists && !replace) {
        keep(true);
        continue;
      }
      var fixed = f.copyWith(autoStart: false);
      final exposed = !_isLoopback(f.bindHost);
      if (exposed) fixed = fixed.copyWith(bindHost: '127.0.0.1');
      final problems = fixed.validate();
      if (problems.isNotEmpty) {
        summary.warnings.add('"${f.displayName}": skipped. ${problems.join(' ')}');
        continue;
      }
      final clash = allForwards.where(
        (r) =>
            r.id != fixed.id &&
            r.type != ForwardType.remote &&
            fixed.type != ForwardType.remote &&
            r.bindPort == fixed.bindPort &&
            r.bindHost == fixed.bindHost,
      );
      if (clash.isNotEmpty) {
        summary.warnings.add(
          '"${f.displayName}": skipped, "${clash.first.displayName}" already uses ${fixed.bindHost}:${fixed.bindPort}.',
        );
        continue;
      }
      keep(exists);
      await forwards.upsert(fixed);
      allForwards
        ..removeWhere((r) => r.id == fixed.id)
        ..add(fixed);
      if (exposed) summary.warnings.add('"${f.displayName}": listens on 127.0.0.1, not ${f.bindHost}.');
      if (f.autoStart) autoStartOff++;
      summary.forwards++;
    }
    if (autoStartOff > 0) {
      summary.warnings.add(
        '$autoStartOff forwarding ${autoStartOff == 1 ? 'rule no longer starts' : 'rules no longer start'} '
        'automatically. Turn it on again in the rule if you want it.',
      );
    }

    final localSnippets = {for (final s in await snippets.getAll()) s.id};
    var cleaned = 0;
    for (final s in file.snippets) {
      if (keep(localSnippets.contains(s.id))) continue;
      final command = s.command.replaceAll(_controlCharacters, '');
      if (command != s.command) cleaned++;
      await snippets.upsert(s.copyWith(command: command));
      summary.snippets++;
    }
    if (cleaned > 0) {
      summary.warnings.add('Removed control characters from $cleaned ${cleaned == 1 ? 'snippet' : 'snippets'}.');
    }

    if (withKnownHosts) await _importKnownHosts(file.knownHosts, summary);

    final endpointRepository = endpoints;
    if (endpointRepository != null) {
      final localEndpoints = {for (final e in await endpointRepository.getAll()) e.id: e};
      for (final e in file.endpoints) {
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
        final local = localEndpoints[e.id];
        if (keep(local != null)) continue;
        final sameTarget =
            local != null && _sameTarget(local.host, local.port, local.username, e.host, e.port, e.username);
        var fixed = e;
        // A pinned certificate is accepted even where the system would refuse
        // it, so like a host key it needs the user's trust in the file, unless
        // the same pin is saved here for the same server.
        final pin = e.http.pinnedCertificate;
        final pinnedHere =
            local != null &&
            local.protocol == e.protocol &&
            local.effectivePort == e.effectivePort &&
            sameTarget &&
            local.http.pinnedCertificate == pin;
        if (pin != null && !withKnownHosts && !pinnedHere) {
          fixed = fixed.copyWith(options: {...e.options}..remove('pinnedCertificate'));
          summary.warnings.add(
            '"${e.name}": the certificate the file trusts was not imported. Check the endpoint to trust it again.',
          );
        }
        final cred = e.credentialId;
        if (cred != null &&
            !(allCreds.contains(cred) &&
                mayUse(cred, provenCreds, sameTarget: sameTarget, localLink: local?.credentialId))) {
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
      for (var i = 0; i < file.unreadableSftpServers; i++) {
        summary.warnings.add('An SFTP server in the file could not be read; skipped.');
      }
      final localSftp = {for (final e in await sftpRepository.getAll()) e.id: e};
      for (final e in file.sftpServers) {
        if (e.host.trim().isEmpty) {
          summary.warnings.add('"${e.name}": skipped, it has no host.');
          continue;
        }
        final local = localSftp[e.id];
        if (e.proxyId != null && !allProxies.contains(e.proxyId) && (local == null || replace)) {
          summary.warnings.add(proxyMissing('SFTP "${e.name}"'));
          continue;
        }
        if (keep(local != null)) continue;
        final sameTarget =
            local != null && _sameTarget(local.host, local.port, local.username, e.host, e.port, e.username);
        var fixed = e;
        final cred = e.credentialId;
        if (cred != null &&
            !(allCreds.contains(cred) &&
                mayUse(cred, provenCreds, sameTarget: sameTarget, localLink: local?.credentialId))) {
          fixed = fixed.copyWith(credentialId: () => null);
          summary.warnings.add(passwordWarning('SFTP "${e.name}"', cred));
        }
        final key = e.keyId;
        if (key != null &&
            !(allKeys.contains(key) && mayUse(key, provenKeys, sameTarget: sameTarget, localLink: local?.keyId))) {
          fixed = fixed.copyWith(keyId: () => null);
          summary.warnings.add(keyWarning('SFTP "${e.name}"', key));
        }
        if (e.groupId != null && !existingGroups.contains(e.groupId)) fixed = fixed.copyWith(groupId: () => null);
        if (e.jumpHostId != null && await connections.getById(e.jumpHostId!) == null) {
          fixed = fixed.copyWith(jumpHostId: () => null);
        }
        // Overwriting local files without asking is the user's own choice,
        // not one a file makes for them.
        if (e.conflictPolicy == TransferConflictPolicy.overwrite &&
            local?.conflictPolicy != TransferConflictPolicy.overwrite) {
          final policy = local?.conflictPolicy ?? TransferConflictPolicy.ask;
          fixed = fixed.copyWith(conflictPolicy: policy);
          summary.warnings.add(
            'SFTP "${e.name}": uses "${policy.label}" for files that already exist; '
            'the file had it overwrite them without asking.',
          );
        }
        await sftpRepository.upsert(fixed);
        summary.sftpServers++;
      }
    }
    _log.event('Import completed', {'summary': summary.toString(), 'kept': summary.kept, 'replaced': summary.replaced});
    return summary;
  }

  /// Imports the settings of the groups this import wrote (a group kept as
  /// it was keeps its settings too), under the same rules as connections:
  /// secrets only when the file holds them, never more agent forwarding or a
  /// looser policy than saved here, startup commands only with consent.
  /// Returns the ids of the groups whose settings were written.
  Future<Set<String>> _importGroupSettings(
    _ExportFile file,
    ImportSummary summary, {
    required Set<String> groupsWritten,
    required bool Function(bool exists) keep,
    required Future<List<ConnectionEnvVar>> Function(
      SecretScope scope,
      List<ConnectionEnvVar> vars,
      String owner, {
      required List<ConnectionEnvVar> local,
      required bool keepLocal,
    })
    importEnv,
    required Set<String> provenCreds,
    required Set<String> provenKeys,
    required Set<String> allProxies,
    required bool withStartupCommands,
    required bool replace,
  }) async {
    final repository = groupSettings;
    final written = <String>{};
    if (repository == null) return written;
    final groupNames = {for (final g in await groups.getAll()) g.id: g.name};
    final local = {for (final d in await repository.getAll()) d.groupId: d};
    final profiles = (await terminalProfiles.getAll()).map((p) => p.id).toSet();
    for (final d in file.groupSettings) {
      final name = groupNames[d.groupId];
      if (name == null || !groupsWritten.contains(d.groupId) || !_usableId(d.groupId)) continue;
      final mine = local[d.groupId];
      final owner = 'Group "$name"';
      // Saved without its proxy, the group's servers would connect directly.
      if (d.proxyId != null && !allProxies.contains(d.proxyId) && (mine == null || replace)) {
        summary.warnings.add(
          '$owner: its settings were skipped, its proxy was not in the file. Set them again in the group.',
        );
        continue;
      }
      if (keep(mine != null)) continue;
      var fixed = d;
      // A group's password or key goes to every server that inherits it, so
      // only one the file itself holds, or the one already set here, is kept.
      final cred = d.credentialId;
      if (cred != null && !provenCreds.contains(cred) && mine?.credentialId != cred) {
        fixed = fixed.copyWith(credentialId: () => null);
        summary.warnings.add('$owner: its saved password was not included; set one in the group.');
      }
      final key = d.keyId;
      if (key != null && !provenKeys.contains(key) && mine?.keyId != key) {
        fixed = fixed.copyWith(keyId: () => null);
        summary.warnings.add('$owner: its SSH key was not included; select one in the group.');
      }
      if (d.terminalProfileId != null && !profiles.contains(d.terminalProfileId)) {
        fixed = fixed.copyWith(terminalProfileId: () => null);
      }
      if (d.jumpHostId != null && await connections.getById(d.jumpHostId!) == null) {
        fixed = fixed.copyWith(jumpHostId: () => null);
      }
      final forwarding = mine?.agentForwarding ?? AgentForwarding.off;
      if (d.agentForwarding != null && d.agentForwarding!.allowsMoreThan(forwarding)) {
        fixed = fixed.copyWith(agentForwarding: () => mine?.agentForwarding);
        summary.warnings.add(
          '$owner: agent forwarding stays "${forwarding.label}"; the file had "${d.agentForwarding!.label}".',
        );
      }
      final policy = mine?.executionPolicy;
      if (policy != null && policy.isStricterThan(d.executionPolicy ?? ExecutionPolicy.standard)) {
        fixed = fixed.copyWith(executionPolicy: () => policy);
        summary.warnings.add('$owner: kept "${policy.label}" for commands from the app; the file allowed more.');
      }
      final command = d.startupCommand ?? '';
      if (command.trim().isNotEmpty && command != mine?.startupCommand) {
        if (mine != null) {
          fixed = fixed.copyWith(startupCommand: () => mine.startupCommand);
          summary.warnings.add('$owner: kept your startup command; the file had another.');
        } else if (!withStartupCommands) {
          fixed = fixed.copyWith(startupCommand: () => null);
          summary.warnings.add('$owner: its startup command was not imported. Add it in the group if you want it.');
        } else {
          fixed = fixed.copyWith(startupCommand: () => startupCommandLine(command));
        }
      }
      if (d.envVars case final vars?) {
        final imported = await importEnv(
          SecretScope.group(d.groupId),
          vars,
          owner,
          local: mine?.envVars ?? const [],
          keepLocal: false,
        );
        fixed = fixed.copyWith(envVars: () => imported);
      }
      // Settings left with nothing set are not kept (save removes them).
      await repository.save(fixed);
      if (fixed.isEmpty) continue;
      written.add(d.groupId);
      summary.groupSettings++;
    }
    return written;
  }

  /// Adds known hosts from a file under new ids. Patterns that could match
  /// more than one host are refused, and nothing saved here is changed: an
  /// entry that would revoke a key you trust, trust a key you revoked, or sit
  /// beside a different key of the same type for the same host is skipped.
  Future<void> _importKnownHosts(List<KnownHost> fromFile, ImportSummary summary) async {
    final local = await knownHosts.getAll();
    final added = <KnownHost>[];
    var unsafe = 0;
    var conflicting = 0;
    for (final h in fromFile) {
      if (!isSingleHostPattern(h.hostPattern)) {
        unsafe++;
        continue;
      }
      final sameHost = _entriesFor(local, h.hostPattern);
      bool same(KnownHost e) => e.keyType == h.keyType && e.fingerprint == h.fingerprint && e.revoked == h.revoked;
      if (sameHost.any(same) || added.any((e) => e.hostPattern == h.hostPattern && same(e))) continue;
      final clash = h.revoked
          ? local.any((e) => !e.revoked && e.fingerprint == h.fingerprint)
          : local.any((e) => e.revoked && e.fingerprint == h.fingerprint) ||
                sameHost.any((e) => !e.revoked && e.keyType == h.keyType);
      if (clash) {
        conflicting++;
        continue;
      }
      added.add(
        KnownHost(
          id: _uuid.v4(),
          hostPattern: h.hostPattern,
          keyType: h.keyType,
          fingerprint: h.fingerprint,
          publicKeyBase64: h.publicKeyBase64,
          comment: h.comment,
          source: h.source,
          revoked: h.revoked,
          createdAt: h.createdAt,
        ),
      );
    }
    await knownHosts.addAll(added);
    summary.knownHosts = added.length;
    if (unsafe > 0) {
      summary.warnings.add('Skipped $unsafe known ${unsafe == 1 ? 'host' : 'hosts'} with wildcards, lists or "!".');
    }
    if (conflicting > 0) {
      summary.warnings.add(
        'Skipped $conflicting known ${conflicting == 1 ? 'host' : 'hosts'} that differ from keys you already have.',
      );
    }
  }

  /// Entries saved here that apply to the host a single-host [pattern] names.
  static List<KnownHost> _entriesFor(List<KnownHost> local, String pattern) {
    if (pattern.startsWith('|')) return local.where((e) => e.hostPattern == pattern).toList();
    final bracketed = RegExp(r'^\[([^\]]+)\]:(\d{1,5})$').firstMatch(pattern);
    final host = bracketed?.group(1) ?? pattern;
    final port = bracketed == null ? 22 : int.parse(bracketed.group(2)!);
    return local
        .where(
          (e) =>
              e.hostPattern.toLowerCase() == pattern.toLowerCase() ||
              KnownHostsMatcher.matches(e.hostPattern, host, port),
        )
        .toList();
  }

  static bool _sameTarget(String hostA, int? portA, String userA, String hostB, int? portB, String userB) =>
      hostA.trim().toLowerCase() == hostB.trim().toLowerCase() && portA == portB && userA == userB;

  /// Whether two OpenSSH public key lines hold the same key, whatever their
  /// comments.
  static bool _samePublicKey(String? a, String b) {
    if (a == null) return false;
    List<String> parts(String line) => line.trim().split(RegExp(r'\s+')).take(2).toList();
    final x = parts(a);
    final y = parts(b);
    return x.length == 2 && y.length == 2 && x[0] == y[0] && x[1] == y[1];
  }

  static bool _isLoopback(String host) {
    final h = host.trim().toLowerCase();
    if (h == 'localhost') return true;
    final bare = h.startsWith('[') && h.endsWith(']') ? h.substring(1, h.length - 1) : h;
    return InternetAddress.tryParse(bare)?.isLoopback ?? false;
  }

  static const _uuid = Uuid();
}

/// Uint8List helper kept here to avoid exporting crypto details elsewhere.
Uint8List randomBytes(int length) {
  final rnd = Random.secure();
  return Uint8List.fromList(List.generate(length, (_) => rnd.nextInt(256)));
}
