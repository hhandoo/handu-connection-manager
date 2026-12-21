import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:logging/logging.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/security/redaction.dart';
import '../../../domain/entities/app_settings.dart';
import '../../../domain/interfaces/repositories.dart';
import '../../../domain/interfaces/secret_store.dart';
import '../../credentials/credential_vault.dart';

final _log = Logger('command_history');

/// One remembered command, decrypted.
class HistoryEntry {
  const HistoryEntry({
    required this.command,
    required this.useCount,
    required this.firstUsedAt,
    required this.lastUsedAt,
  });

  final String command;
  final int useCount;
  final DateTime firstUsedAt;
  final DateTime lastUsedAt;
}

/// Decides which typed lines may be remembered at all. Pure.
abstract final class HistoryFilter {
  /// The longest command remembered, in UTF-8 bytes (as [CommandCapture]).
  static const maxBytes = 4096;

  /// Options and forms that put a secret on the command line, beyond what
  /// [redactKnown] catches.
  static final _extraSecrets = [
    // openssl -passin pass:xyz / -passout pass:xyz / -pass pass:xyz
    RegExp(r'''-pass(?:in|out)?\s+["']?(?:pass|env|file):''', caseSensitive: false),
    // curl -u user:password, --user user:password, --proxy-user u:p
    RegExp(r'''(?:^|\s)(?:-u|--user|--proxy-user|-U)\s*["']?[^\s:"']+:[^\s"']+'''),
    // htpasswd -b file user password, -bc
    RegExp(r'\bhtpasswd\b[^\n]*\s-[a-zA-Z]*b'),
    // chpasswd, passwd --stdin, and secrets piped into them
    RegExp(r'\bchpasswd\b|\bpasswd\b[^\n]*--stdin'),
    // HTTP headers that carry credentials (X-Auth-Token, X-API-Key, Private-Token)
    RegExp(r'''-H\s*["']?[A-Za-z-]*(?:auth|token|key|secret)[A-Za-z-]*\s*:''', caseSensitive: false),
    // NAME=value for variables whose name says secret (sudo-less forms that
    // the key=value rule misses, like DB_PASS=…)
    RegExp(r'\b[A-Za-z_]*(?:PASS|PASSWD|PWD|TOKEN|SECRET|APIKEY|API_KEY|PRIVATE_KEY)[A-Za-z0-9_]*=\S'),
    // docker / podman / helm / nerdctl / buildah / skopeo login -p pw, --password pw
    RegExp(
      r'\b(?:docker|podman|helm|nerdctl|buildah|skopeo|oras)\b[^\n]*\blogin\b[^\n]*\s(?:-p\s*\S|--password(?:=|\s+)\S)',
    ),
    // sudo -S reads the password from what is piped into it
    RegExp(r'\bsudo(?:\s+-[A-Za-z]+)*\s+-[A-Za-z]*S'),
    // SQL: CREATE / ALTER USER … IDENTIFIED BY 'pw', SET PASSWORD, PASSWORD 'pw'
    RegExp(r'''\bIDENTIFIED\s+(?:WITH\s+\S+\s+)?BY\b|\bSET\s+PASSWORD\b|\bPASSWORD\s+['"]''', caseSensitive: false),
    // redis-cli -a pw, --pass pw
    RegExp(r'\bredis-cli\b[^\n]*\s(?:-a\s*\S|--pass\s)'),
    // ldapsearch / ldapmodify / ldapadd … -w pw
    RegExp(r'\bldap[a-z]*\b[^\n]*\s-w\s*\S'),
    // mongo / mongosh / mongodump … -p pw, --password pw
    RegExp(r'\bmongo[a-z]*\b[^\n]*\s(?:-p\s*\S|--password(?:=|\s+)\S)'),
    // openssl enc … -k pw
    RegExp(r'\bopenssl\b[^\n]*\s-k\s+\S'),
    // smbclient / rpcclient -U user%password
    RegExp(r'''-U\s*["']?[^\s%"']+%\S'''),
    // net user name password (Windows)
    RegExp(r'\bnet\s+user\s+\S+\s+[^\s/]', caseSensitive: false),
    // vault login <token>
    RegExp(r'\bvault\s+login\s+[^\s-]'),
  ];

  /// Whether [command] looks like it carries a password, token or key.
  static bool looksSecret(String command) {
    if (redactKnown(command, const []) != command) return true;
    return _extraSecrets.any((re) => re.hasMatch(command));
  }

  /// Whether [command] matches the user's ignore [pattern]: `*` matches any
  /// run of characters and `?` one character, over the whole line. A
  /// pattern without wildcards also matches commands that start with it as
  /// a word (`mysql` ignores `mysql -u root`).
  static bool matches(String pattern, String command) {
    final p = pattern.trim();
    if (p.isEmpty) return false;
    final hasWildcard = p.contains('*') || p.contains('?');
    if (!hasWildcard) {
      return command == p || command.startsWith('$p ') || command.startsWith('$p\t');
    }
    final re = StringBuffer('^');
    for (final ch in p.split('')) {
      re.write(switch (ch) {
        '*' => '.*',
        '?' => '.',
        _ => RegExp.escape(ch),
      });
    }
    re.write(r'$');
    return RegExp(re.toString(), dotAll: true).hasMatch(command);
  }

  /// Why [command] must not be remembered, or null when it may be.
  static String? skipReason(String command, List<String> ignorePatterns) {
    if (command.trim().isEmpty) return 'empty';
    if (command.startsWith(' ') || command.startsWith('\t')) return 'starts with a space';
    if (command.contains('\n') || command.contains('\r')) return 'more than one line';
    if (utf8.encode(command).length > maxBytes) return 'too long';
    if (RegExp(r'[\x00-\x08\x0b-\x1f\x7f]').hasMatch(command)) return 'control characters';
    if (looksSecret(command)) return 'looks like it holds a secret';
    for (final p in ignorePatterns) {
      if (matches(p, command)) return 'matches an ignore pattern';
    }
    return null;
  }
}

/// The keys derived from the history key in the credential store.
class _HistoryKeys {
  _HistoryKeys(this.encryption, this.digest);
  final SecretKey encryption;
  final SecretKey digest;
}

/// Typed command history, encrypted at rest, per saved SSH connection.
///
/// * The master key is 32 random bytes kept in the OS credential store under
///   [CredentialVault.commandHistoryKeyRef]; it is never written to the
///   database, a log or a backup. Two subkeys come from it through HKDF:
///   one for AES-256-GCM, one for HMAC-SHA-256.
/// * Each command is sealed with AES-256-GCM and a random nonce, with the
///   connection id as associated data: a row moved to another server does
///   not decrypt.
/// * Repeats are found by a keyed HMAC digest of (connection id, command),
///   so the database holds no plain hash that could be looked up.
/// * Nothing is recorded or read while the app is locked, and the decrypted
///   copies kept for autocomplete ([forget]) are dropped when it locks.
/// * [clearAll] deletes the rows and the key, so any copy of the rows left
///   elsewhere (free pages, an old disk image) can no longer be decrypted.
///   [clearConnection] deletes that server's rows only: the key is shared.
class CommandHistoryRepository {
  CommandHistoryRepository({
    required this.store,
    required this.secrets,
    required this.settings,
    required this.isLocked,
    DateTime Function()? clock,
    Random? random,
  }) : _clock = clock ?? DateTime.now,
       _random = random ?? Random.secure();

  final CommandHistoryStore store;
  final SecretStore secrets;
  final AppSettings Function() settings;
  final bool Function() isLocked;
  final DateTime Function() _clock;
  final Random _random;

  static const _keyLength = 32;
  static const _nonceLength = 12;
  static const _macLength = 16;
  static final _salt = utf8.encode('handuLINK command history v1');
  static final _aes = AesGcm.with256bits();
  static final _hmac = Hmac.sha256();

  Future<_HistoryKeys?>? _keys;

  /// Decrypted commands per server, for autocomplete. Wiped by [forget].
  final _cache = <String, List<HistoryEntry>>{};

  /// One write at a time, so a clear cannot interleave with a record.
  Future<void> _queue = Future.value();

  final _changes = StreamController<String?>.broadcast();

  /// The connection id whose history changed, or null for all.
  Stream<String?> get changes => _changes.stream;

  Future<T> _serial<T>(Future<T> Function() task) {
    final result = _queue.then((_) => task());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Whether a command typed now on [connectionId] would be remembered.
  /// Quick-connect sessions (no saved connection) never are.
  bool isRecording(String? connectionId) {
    if (connectionId == null || isLocked()) return false;
    final s = settings();
    return s.commandHistoryEnabled && s.commandHistoryServers.contains(connectionId);
  }

  // ------------------------------------------------------------------ keys

  Future<_HistoryKeys?> _loadKeys({required bool create}) {
    final pending = _keys;
    if (pending != null) {
      return pending.then((k) => k ?? (create ? _resetAndLoad(create: true) : null));
    }
    return _resetAndLoad(create: create);
  }

  Future<_HistoryKeys?> _resetAndLoad({required bool create}) {
    final future = _readKeys(create: create);
    _keys = future;
    // A failure is not cached: the keyring may come back.
    future
        .then(
          (k) {
            if (k == null && identical(_keys, future)) _keys = null;
          },
          onError: (_) {
            if (identical(_keys, future)) _keys = null;
          },
        )
        .ignore();
    return future;
  }

  Future<_HistoryKeys?> _readKeys({required bool create}) async {
    final stored = await secrets.read(CredentialVault.commandHistoryKeyRef);
    Uint8List? master;
    if (stored != null) {
      try {
        final bytes = base64.decode(stored);
        if (bytes.length == _keyLength) master = bytes;
      } on FormatException {
        // Treated as missing below.
      }
      if (master == null) _log.warn('The command history key is damaged');
    }
    if (master == null) {
      if (!create) return null;
      // Rows sealed with a lost or damaged key can never be read: drop them.
      await store.deleteAll();
      master = Uint8List.fromList(List.generate(_keyLength, (_) => _random.nextInt(256)));
      await secrets.write(CredentialVault.commandHistoryKeyRef, base64.encode(master));
      _log.event('Command history key created');
    }
    final hkdf = Hkdf(hmac: _hmac, outputLength: _keyLength);
    final root = SecretKey(master);
    final enc = await hkdf.deriveKey(secretKey: root, nonce: _salt, info: utf8.encode('encryption'));
    final mac = await hkdf.deriveKey(secretKey: root, nonce: _salt, info: utf8.encode('digest'));
    return _HistoryKeys(enc, mac);
  }

  // ---------------------------------------------------------------- crypto

  /// The keyed digest that identifies [command] on [connectionId].
  Future<String> _digest(_HistoryKeys keys, String connectionId, String command) async {
    final mac = await _hmac.calculateMac([
      ...utf8.encode(connectionId),
      0,
      ...utf8.encode(command),
    ], secretKey: keys.digest);
    return mac.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<Uint8List> _seal(_HistoryKeys keys, String connectionId, String command) async {
    final nonce = List<int>.generate(_nonceLength, (_) => _random.nextInt(256));
    final box = await _aes.encrypt(
      utf8.encode(command),
      secretKey: keys.encryption,
      nonce: nonce,
      aad: utf8.encode(connectionId),
    );
    return Uint8List.fromList([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  /// The command in [sealed], or null when it does not decrypt (another
  /// key, another server, damaged).
  static Future<String?> _open(_HistoryKeys keys, String connectionId, List<int> sealed) async {
    if (sealed.length < _nonceLength + _macLength) return null;
    try {
      final clear = await _aes.decrypt(
        SecretBox(
          sealed.sublist(_nonceLength, sealed.length - _macLength),
          nonce: sealed.sublist(0, _nonceLength),
          mac: Mac(sealed.sublist(sealed.length - _macLength)),
        ),
        secretKey: keys.encryption,
        aad: utf8.encode(connectionId),
      );
      return utf8.decode(clear);
    } on SecretBoxAuthenticationError {
      return null;
    } on FormatException {
      return null;
    }
  }

  // ------------------------------------------------------------------- API

  /// Remembers [command] typed on the saved connection [connectionId], if
  /// history is on for it and the command passes [HistoryFilter]. Returns
  /// whether it was stored. Never throws: history must not break a
  /// terminal; a problem is logged (without the command).
  Future<bool> record(String connectionId, String command) async {
    if (!isRecording(connectionId)) return false;
    final s = settings();
    if (HistoryFilter.skipReason(command, s.commandHistoryIgnorePatterns) != null) return false;
    try {
      return await _serial(() async {
        // Checked again: the app may have locked, or history been turned off,
        // while waiting.
        if (!isRecording(connectionId)) return false;
        final keys = await _loadKeys(create: true);
        if (keys == null) return false;
        final now = _clock();
        await store.record(
          connectionId,
          await _digest(keys, connectionId, command),
          await _seal(keys, connectionId, command),
          now,
        );
        await _prune(settings(), connectionIds: [connectionId], now: now);
        _cache.remove(connectionId);
        _changes.add(connectionId);
        return true;
      });
    } on Object catch (e) {
      _log.warn('Could not remember a command', error: e is AppException ? e.kind.name : e.runtimeType.toString());
      return false;
    }
  }

  /// The commands remembered on [connectionId], most recently used first.
  /// Throws [FailureKind.notAllowed] while the app is locked. Empty when
  /// there is no key (nothing was ever recorded, or all was cleared).
  Future<List<HistoryEntry>> load(String connectionId) async {
    if (isLocked()) throw AppException(FailureKind.notAllowed, 'Unlock the app to see command history.');
    final cached = _cache[connectionId];
    if (cached != null) return cached;
    final keys = await _loadKeys(create: false);
    if (keys == null) return const [];
    final rows = await store.recent(connectionId, limit: AppSettings.commandHistoryMaxPerServerLimit);
    final out = <HistoryEntry>[];
    for (final r in rows) {
      final command = await _open(keys, connectionId, r.sealed);
      if (command == null) continue;
      out.add(
        HistoryEntry(command: command, useCount: r.useCount, firstUsedAt: r.firstUsedAt, lastUsedAt: r.lastUsedAt),
      );
    }
    // Locked while decrypting: keep nothing.
    if (isLocked()) throw AppException(FailureKind.notAllowed, 'Unlock the app to see command history.');
    final list = List<HistoryEntry>.unmodifiable(out);
    _cache[connectionId] = list;
    return list;
  }

  /// History for autocomplete: [load], or nothing when history is off for
  /// [connectionId] or the app is locked.
  Future<List<HistoryEntry>> suggestionsFor(String? connectionId) async {
    if (connectionId == null || isLocked()) return const [];
    final s = settings();
    if (!s.commandHistoryEnabled || !s.commandHistoryServers.contains(connectionId)) return const [];
    try {
      return await load(connectionId);
    } on Object catch (e) {
      _log.warn('Could not read command history', error: e is AppException ? e.kind.name : e.runtimeType.toString());
      return const [];
    }
  }

  Future<int> count({String? connectionId}) => store.count(connectionId: connectionId);

  /// How many commands each connection holds, for connections with any.
  Future<Map<String, int>> countsByConnection() => store.countsByConnection();

  /// Deletes the history of one server. The key stays (other servers use
  /// it), so this deletes rows only.
  Future<int> clearConnection(String connectionId) => _serial(() async {
    _cache.remove(connectionId);
    final n = await store.deleteForConnection(connectionId);
    _changes.add(connectionId);
    _log.event('Command history cleared for one server', {'rows': n});
    return n;
  });

  /// Deletes every remembered command and the key.
  Future<int> clearAll() => _serial(() async {
    _cache.clear();
    _keys = null;
    final n = await store.deleteAll();
    await secrets.delete(CredentialVault.commandHistoryKeyRef);
    _changes.add(null);
    _log.event('All command history cleared', {'rows': n});
    return n;
  });

  /// Applies the retention settings: commands older than the age limit go,
  /// and each of [connectionIds] keeps its newest allowed number.
  Future<int> prune({Iterable<String> connectionIds = const []}) =>
      _serial(() => _prune(settings(), connectionIds: connectionIds, now: _clock()));

  Future<int> _prune(AppSettings s, {required Iterable<String> connectionIds, required DateTime now}) async {
    var n = await store.deleteBefore(now.subtract(Duration(days: s.commandHistoryMaxDays)));
    for (final id in connectionIds) {
      n += await store.trimTo(id, s.commandHistoryMaxPerServer);
    }
    if (n > 0) {
      _cache.clear();
      _changes.add(null);
    }
    return n;
  }

  /// Drops every decrypted command and the derived keys from memory. Called
  /// when the app locks.
  void forget() {
    _cache.clear();
    _keys = null;
  }

  Future<void> dispose() async {
    forget();
    await _changes.close();
  }
}
