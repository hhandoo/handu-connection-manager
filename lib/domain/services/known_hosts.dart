import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;
import 'package:uuid/uuid.dart';

import '../entities/known_host.dart';
import 'ssh_key_codec.dart';

/// Result of comparing a presented host key with the trust store.
enum HostKeyStatus {
  /// A trusted entry matches host, key type and fingerprint.
  trusted,

  /// No entry for this host at all.
  unknown,

  /// The host is known, but not with this key type (e.g. server now offers
  /// Ed25519 where we only stored RSA). The client asks for the known types
  /// first, so a server that has them does not get here: a man-in-the-middle
  /// with a fresh key of another type does. Warned about like [changed].
  newKeyType,

  /// The host is known with this key type and a DIFFERENT fingerprint.
  /// Possible man-in-the-middle attack or a reinstalled server.
  changed,

  /// The presented key is explicitly revoked (`@revoked`).
  revoked,
}

class HostKeyCheck {
  const HostKeyCheck(this.status, {this.matching = const [], this.conflicting = const []});
  final HostKeyStatus status;

  /// Entries that match the host (any key type).
  final List<KnownHost> matching;

  /// For [HostKeyStatus.changed]: the previously trusted entries.
  final List<KnownHost> conflicting;
}

/// Host-pattern matching and known_hosts parsing following OpenSSH's
/// sshd(8) "SSH_KNOWN_HOSTS FILE FORMAT".
class KnownHostsMatcher {
  const KnownHostsMatcher._();

  /// The name OpenSSH uses for a host: `host` on port 22, `[host]:port`
  /// otherwise. Hosts are compared case-insensitively.
  static String canonicalName(String host, int port) {
    final h = host.toLowerCase();
    return port == 22 ? h : '[$h]:$port';
  }

  /// Whether [host] can be stored as a known_hosts host field that matches
  /// only itself: no pattern characters (`* ? ! ,`), no brackets that would
  /// fake a port, no hashed-entry prefix, no whitespace or control
  /// characters.
  static bool isLiteralHost(String host) => host.isNotEmpty && !RegExp(r'[*?!,\[\]|#\s\x00-\x1F\x7F]').hasMatch(host);

  /// Whether a [pattern] that matches the host [name] (in [canonicalName]
  /// form) stands for that host alone: the plain name, or a hashed entry,
  /// which always holds a single name. A list or a wildcard covers others.
  static bool isExactPattern(String pattern, String name) =>
      pattern.startsWith('|1|') || pattern.trim().toLowerCase() == name;

  /// True if [pattern] (one known_hosts host field) matches the host.
  static bool matches(String pattern, String host, int port) {
    final name = canonicalName(host, port);
    if (pattern.startsWith('|1|')) return _matchHashed(pattern, name);
    var positive = false;
    for (final raw in pattern.split(',')) {
      final p = raw.trim().toLowerCase();
      if (p.isEmpty) continue;
      final negated = p.startsWith('!');
      final body = negated ? p.substring(1) : p;
      if (_glob(body, name)) {
        if (negated) return false;
        positive = true;
      }
    }
    return positive;
  }

  static bool _glob(String pattern, String text) {
    if (!pattern.contains('*') && !pattern.contains('?')) return pattern == text;
    final re = StringBuffer('^');
    for (final ch in pattern.split('')) {
      re.write(switch (ch) {
        '*' => '.*',
        '?' => '.',
        _ => RegExp.escape(ch),
      });
    }
    re.write(r'$');
    return RegExp(re.toString()).hasMatch(text);
  }

  /// Hashed entry: `|1|base64(salt)|base64(HMAC-SHA1(salt, name))`.
  static bool _matchHashed(String pattern, String name) {
    final parts = pattern.split('|');
    if (parts.length != 4) return false;
    try {
      final salt = base64.decode(parts[2]);
      final expected = base64.decode(parts[3]);
      final hmac = pc.HMac(pc.SHA1Digest(), 64)..init(pc.KeyParameter(Uint8List.fromList(salt)));
      final actual = hmac.process(Uint8List.fromList(utf8.encode(name)));
      if (actual.length != expected.length) return false;
      var diff = 0;
      for (var i = 0; i < actual.length; i++) {
        diff |= actual[i] ^ expected[i];
      }
      return diff == 0;
    } on FormatException {
      return false;
    }
  }

  /// Maps a host-key *algorithm* name (as negotiated, e.g. `rsa-sha2-512`)
  /// to the key *type* stored in known_hosts (`ssh-rsa`).
  static String normalizeKeyType(String algorithm) => switch (algorithm) {
    'rsa-sha2-256' || 'rsa-sha2-512' => 'ssh-rsa',
    'rsa-sha2-256-cert-v01@openssh.com' || 'rsa-sha2-512-cert-v01@openssh.com' => 'ssh-rsa-cert-v01@openssh.com',
    _ => algorithm,
  };

  /// Key types (as stored, see [normalizeKeyType]) of the active entries
  /// that match the host. The client asks the server for these first.
  static Set<String> trustedKeyTypes(List<KnownHost> store, String host, int port) => {
    for (final e in store)
      if (!e.revoked && matches(e.hostPattern, host, port)) e.keyType,
  };

  /// Classifies a presented key. Comparison is by key type + SHA256
  /// fingerprint, which is what dartssh2 reports during the handshake.
  static HostKeyCheck check(List<KnownHost> store, String host, int port, String algorithm, String fingerprint) {
    final keyType = normalizeKeyType(algorithm);
    final matching = store.where((e) => matches(e.hostPattern, host, port)).toList();
    final revoked = store.where((e) => e.revoked && e.fingerprint == fingerprint).toList();
    if (revoked.isNotEmpty) return HostKeyCheck(HostKeyStatus.revoked, matching: matching, conflicting: revoked);
    final active = matching.where((e) => !e.revoked).toList();
    if (active.isEmpty) return HostKeyCheck(HostKeyStatus.unknown, matching: matching);
    final sameType = active.where((e) => e.keyType == keyType).toList();
    if (sameType.any((e) => e.fingerprint == fingerprint)) {
      return HostKeyCheck(
        HostKeyStatus.trusted,
        matching: sameType.where((e) => e.fingerprint == fingerprint).toList(),
      );
    }
    if (sameType.isNotEmpty) return HostKeyCheck(HostKeyStatus.changed, matching: active, conflicting: sameType);
    return HostKeyCheck(HostKeyStatus.newKeyType, matching: active);
  }
}

class KnownHostsImportResult {
  KnownHostsImportResult(this.entries, this.skipped);
  final List<KnownHost> entries;

  /// Human-readable reasons for lines that were not imported.
  final List<String> skipped;
}

/// Parses an OpenSSH known_hosts file.
class KnownHostsParser {
  const KnownHostsParser._();

  static KnownHostsImportResult parse(String content, {DateTime? now}) {
    final entries = <KnownHost>[];
    final skipped = <String>[];
    final at = now ?? DateTime.now();
    const uuid = Uuid();
    final lines = const LineSplitter().convert(content);
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final fields = line.split(RegExp(r'\s+'));
      var index = 0;
      var revoked = false;
      if (fields[0].startsWith('@')) {
        final marker = fields[0];
        if (marker == '@revoked') {
          revoked = true;
        } else {
          skipped.add('Line ${i + 1}: $marker entries are not supported (certificate authorities).');
          continue;
        }
        index = 1;
      }
      if (fields.length < index + 3) {
        skipped.add('Line ${i + 1}: malformed entry.');
        continue;
      }
      final hosts = fields[index];
      final type = fields[index + 1];
      final keyB64 = fields[index + 2];
      final comment = fields.length > index + 3 ? fields.sublist(index + 3).join(' ') : '';
      Uint8List blob;
      try {
        blob = base64.decode(keyB64);
      } on FormatException {
        skipped.add('Line ${i + 1}: key is not valid base64.');
        continue;
      }
      if (RegExp(r'^\d+$').hasMatch(type)) {
        skipped.add('Line ${i + 1}: SSH protocol 1 keys are not supported.');
        continue;
      }
      entries.add(
        KnownHost(
          id: uuid.v4(),
          hostPattern: hosts,
          keyType: type,
          fingerprint: SshKeyCodec.fingerprintOfBlob(blob),
          publicKeyBase64: keyB64,
          comment: comment,
          source: KnownHostSource.imported,
          revoked: revoked,
          createdAt: at,
        ),
      );
    }
    return KnownHostsImportResult(entries, skipped);
  }
}
