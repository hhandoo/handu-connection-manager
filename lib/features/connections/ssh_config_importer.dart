import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/platform/platform_info.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/services/ssh_config_parser.dart';
import '../../domain/services/ssh_key_codec.dart';
import '../credentials/credential_vault.dart';

/// Real filesystem access for the parser (globbing supports `*` and `?` in
/// the final path segment, which covers `Include config.d/*`).
class IoSshConfigFileSystem implements SshConfigFileSystem {
  const IoSshConfigFileSystem();

  /// Reads at most [SshConfigParser.maxFileBytes], so an `Include` of a
  /// huge file or of a device such as /dev/zero cannot exhaust memory.
  @override
  String? read(String path) {
    try {
      final f = File(path);
      if (!f.existsSync()) return null;
      final file = f.openSync();
      try {
        final bytes = BytesBuilder(copy: false);
        while (bytes.length <= SshConfigParser.maxFileBytes) {
          final chunk = file.readSync(SshConfigParser.maxFileBytes + 1 - bytes.length);
          if (chunk.isEmpty) break;
          bytes.add(chunk);
        }
        if (bytes.length > SshConfigParser.maxFileBytes) throw const SshConfigFileTooLarge();
        return utf8.decode(bytes.takeBytes());
      } finally {
        file.closeSync();
      }
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  List<String> glob(String pattern) {
    final dir = p.dirname(pattern);
    final name = p.basename(pattern);
    if (!name.contains('*') && !name.contains('?')) {
      return File(pattern).existsSync() ? [pattern] : const [];
    }
    final re = RegExp('^${RegExp.escape(name).replaceAll(r'\*', '.*').replaceAll(r'\?', '.')}\$');
    final d = Directory(dir);
    if (!d.existsSync()) return const [];
    return d
        .listSync(followLinks: true)
        .whereType<File>()
        .where((f) => re.hasMatch(p.basename(f.path)))
        .map((f) => f.path)
        .toList();
  }
}

/// One host as it will be imported, with everything the preview shows.
class ImportCandidate {
  ImportCandidate(this.host, {required this.selected, this.duplicateOf});
  final SshConfigHost host;
  bool selected;

  /// Name of an existing profile with the same host/user/port.
  final String? duplicateOf;
}

class SshConfigImportResult {
  int created = 0;
  int keysImported = 0;
  int forwardsCreated = 0;
  final warnings = <String>[];
}

/// Maps parsed ssh_config hosts to connection profiles, SSH keys and
/// forwarding rules.
class SshConfigImporter {
  SshConfigImporter({required this.connections, required this.forwards, required this.vault, required this.keys});

  final ConnectionRepository connections;
  final PortForwardRepository forwards;
  final CredentialVault vault;
  final SshKeyRepository keys;
  static const _uuid = Uuid();

  SshConfigParseResult parseFile(String path) => SshConfigParser(
    fs: const IoSshConfigFileSystem(),
    homeDirectory: PlatformInfo.homeDirectory,
    localUser: PlatformInfo.localUserName,
  ).parseFile(path);

  Future<List<ImportCandidate>> candidates(SshConfigParseResult result) async {
    final existing = await connections.getAll();
    return result.hosts.map((h) {
      final dup = existing.where(
        (c) =>
            c.host.toLowerCase() == h.effectiveHost.toLowerCase() &&
            c.port == (h.port ?? 22) &&
            (h.user == null || c.username == h.user),
      );
      return ImportCandidate(h, selected: dup.isEmpty, duplicateOf: dup.firstOrNull?.name);
    }).toList();
  }

  Future<SshConfigImportResult> import(
    List<ImportCandidate> candidates, {
    required AppSettings settings,
    bool importIdentityFiles = true,
    String? groupId,
  }) async {
    final result = SshConfigImportResult();
    final knownKeys = {for (final k in await keys.getAll()) k.fingerprint: k.id};
    final created = <String, String>{}; // alias -> profile id
    final now = DateTime.now();
    final selected = candidates.where((c) => c.selected).toList();

    for (final c in selected) {
      final h = c.host;
      String? keyId;
      if (importIdentityFiles) {
        for (final file in h.identityFiles) {
          if (SshConfigParser.isNetworkPath(file)) {
            result.warnings.add('${h.alias}: identity file $file is on a network share and was not read.');
            continue;
          }
          final f = File(file);
          if (!f.existsSync()) {
            result.warnings.add('${h.alias}: identity file $file not found.');
            continue;
          }
          try {
            final pem = await f.readAsString();
            // A key saved before is linked by its fingerprint: labels are not
            // unique, and linking by one could pick another key.
            final saved = knownKeys[_fingerprint(pem)];
            if (saved != null) {
              keyId = saved;
              break;
            }
            final meta = await vault.importKey(label: p.basename(file), privatePem: pem);
            knownKeys[meta.fingerprint] = meta.id;
            keyId = meta.id;
            result.keysImported++;
            break;
          } on AppException catch (e) {
            result.warnings.add('${h.alias}: could not import $file — ${e.message}');
          }
        }
      }
      final keepAlive = h.serverAliveInterval ?? settings.keepAliveSeconds;
      var user = h.user ?? (settings.defaultUsername.isEmpty ? PlatformInfo.localUserName : settings.defaultUsername);
      if (user.isEmpty) {
        user = 'root';
        result.warnings.add(
          '${h.alias}: the file has no user name, so root is used. Edit the connection to change it.',
        );
      }
      final id = _uuid.v4();
      created[h.alias] = id;
      await connections.upsert(
        ConnectionProfile(
          id: id,
          name: h.alias,
          host: h.effectiveHost,
          port: h.port ?? 22,
          username: user,
          groupId: groupId,
          authMethod: keyId != null
              ? AuthMethod.publicKey
              : (PlatformInfo.hasSshAgent ? AuthMethod.agent : AuthMethod.password),
          keyId: keyId,
          connectTimeoutSeconds: h.connectTimeout ?? settings.connectTimeoutSeconds,
          keepAliveSeconds: keepAlive,
          compression: h.compression ?? false,
          proxyJump: h.proxyJump ?? '',
          description: h.warnings.isEmpty ? 'Imported from ssh_config' : 'Imported from ssh_config (with warnings)',
          metadata: {
            if (h.serverAliveCountMax != null) 'ServerAliveCountMax': '${h.serverAliveCountMax}',
            if (h.preferredAuthentications != null) 'PreferredAuthentications': h.preferredAuthentications!,
          },
          createdAt: now,
          updatedAt: now,
        ),
      );
      result.created++;
      for (final w in h.warnings) {
        result.warnings.add('${h.alias}: $w');
      }
      for (final fwd in h.forwards) {
        await forwards.upsert(
          PortForwardRule(
            id: _uuid.v4(),
            connectionId: id,
            type: switch (fwd.kind) {
              'R' => ForwardType.remote,
              'D' => ForwardType.dynamic,
              _ => ForwardType.local,
            },
            bindHost: fwd.bindHost,
            bindPort: fwd.bindPort,
            targetHost: fwd.targetHost,
            targetPort: fwd.targetPort,
            createdAt: now,
          ),
        );
        result.forwardsCreated++;
      }
    }

    // Link ProxyJump to the imported profile when it names a single alias.
    for (final c in selected) {
      final jump = c.host.proxyJump;
      if (jump == null || jump.contains(',')) continue;
      final hops = JumpHop.parseList(jump);
      if (hops.length != 1) continue;
      final targetId = created[hops.first.host];
      final id = created[c.host.alias];
      if (targetId == null || id == null || targetId == id) continue;
      final profile = await connections.getById(id);
      if (profile != null) await connections.upsert(profile.copyWith(jumpHostId: () => targetId, proxyJump: ''));
    }
    return result;
  }

  /// Null when the key cannot be read without its passphrase (an encrypted
  /// PEM key): importing it then fails with its own message.
  static String? _fingerprint(String pem) {
    try {
      return SshKeyCodec.inspect(pem).fingerprint;
    } on Object {
      return null;
    }
  }
}
