import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/data/secure/secure_secret_store.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/services/ssh_key_codec.dart';
import 'package:handu_link/features/settings/app_lock.dart';
import 'package:handu_link/features/settings/backup_service.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';

void main() {
  late TestEnv env;
  setUp(() => env = TestEnv());
  tearDown(() => env.dispose());

  final at = DateTime(2026, 1, 2);
  ConnectionProfile profile(
    String id, {
    String? group,
    String? jump,
    String proxyJump = '',
    String? cred,
    String? key,
    String? host,
  }) => ConnectionProfile(
    id: id,
    name: id,
    host: host ?? '$id.example',
    username: 'u',
    groupId: group,
    jumpHostId: jump,
    proxyJump: proxyJump,
    credentialId: cred,
    keyId: key,
    tags: const ['x', 'y'],
    createdAt: at,
    updatedAt: at,
  );

  /// Every text/blob value in every table, to prove secrets never land there.
  Future<String> dumpDatabase() async {
    final out = StringBuffer();
    final tables = await env.db.customSelect("SELECT name FROM sqlite_master WHERE type='table'").get();
    for (final t in tables) {
      final rows = await env.db
          .customSelect('SELECT * FROM "${t.read<String>('name')}"', variables: const <Variable<Object>>[])
          .get();
      for (final r in rows) {
        out.writeln(r.data.values.join('|'));
      }
    }
    return out.toString();
  }

  BackupService backup(TestEnv e) => BackupService(
    connections: e.connections,
    groups: e.groups,
    snippets: e.snippets,
    forwards: e.forwards,
    knownHosts: e.knownHosts,
    credentials: e.credentials,
    keys: e.keys,
    terminalProfiles: e.terminalProfiles,
    secrets: e.secrets,
    transaction: e.db.transaction,
    endpoints: e.endpoints,
    sftpProfiles: e.sftpProfiles,
  );

  Endpoint endpoint(String id, {String name = 'Grafana', String? group, String? pin, String protocol = 'https'}) =>
      Endpoint(
        id: id,
        name: name,
        protocol: protocol,
        host: 'grafana.lan',
        port: 3000,
        groupId: group,
        tags: const ['monitoring'],
        options: HttpEndpointOptions(path: '/api/health?verbose=1', pinnedCertificate: pin).toJson(),
        description: 'notes',
        createdAt: at,
        updatedAt: at,
      );

  test('endpoints: CRUD, options, ordering by name, last use', () async {
    await env.endpoints.upsert(endpoint('b', name: 'zabbix'));
    await env.endpoints.upsert(endpoint('a', pin: 'ab' * 32));
    var all = await env.endpoints.getAll();
    expect(all.map((e) => e.name), ['Grafana', 'zabbix']);
    final a = (await env.endpoints.getById('a'))!;
    expect(a.uri.toString(), 'https://grafana.lan:3000/api/health?verbose=1');
    expect(a.http.pinnedCertificate, 'ab' * 32);
    expect(a.tags, ['monitoring']);
    expect((a.description, a.lastUsedAt), ('notes', null));
    await env.endpoints.markUsed('a', at);
    expect((await env.endpoints.getById('a'))!.lastUsedAt, at);
    await env.endpoints.delete('b');
    all = await env.endpoints.getAll();
    expect(all.map((e) => e.id), ['a']);
    expect(await env.endpoints.getById('b'), isNull);
  });

  test('endpoints keep their row when the group goes, without the link', () async {
    await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'G'));
    await env.endpoints.upsert(endpoint('a', group: 'g'));
    await env.groups.delete('g');
    expect((await env.endpoints.getById('a'))!.groupId, isNull);
  });

  test('connections: CRUD, favourites, usage counters', () async {
    await env.connections.upsert(profile('a'));
    var p = (await env.connections.getById('a'))!;
    expect(p.tags, ['x', 'y']);
    await env.connections.upsert(p.copyWith(host: 'new.example'));
    await env.connections.setFavorite('a', true);
    await env.connections.recordConnected('a', at);
    p = (await env.connections.getById('a'))!;
    expect((p.host, p.favorite, p.connectCount, p.lastConnectedAt), ('new.example', true, 1, at));
    await env.connections.delete('a');
    expect(await env.connections.getAll(), isEmpty);
  });

  test('deleting a group moves its contents to the parent', () async {
    await env.groups.upsert(const ConnectionGroup(id: 'g1', name: 'one'));
    await env.groups.upsert(const ConnectionGroup(id: 'g2', name: 'two', parentId: 'g1'));
    await env.groups.upsert(const ConnectionGroup(id: 'g3', name: 'three', parentId: 'g2'));
    await env.connections.upsert(profile('a', group: 'g2'));
    await env.groups.delete('g2');
    expect((await env.connections.getById('a'))!.groupId, 'g1');
    expect((await env.groups.getAll()).firstWhere((g) => g.id == 'g3').parentId, 'g1');
  });

  test('deleting a connection removes its forwards and keeps history', () async {
    await env.connections.upsert(profile('a'));
    await env.forwards.upsert(
      PortForwardRule(id: 'f', connectionId: 'a', type: ForwardType.dynamic, bindPort: 1080, createdAt: at),
    );
    await env.history.add(
      SessionHistoryEntry(
        id: 'h',
        connectionId: 'a',
        host: 'a',
        port: 22,
        username: 'u',
        startedAt: at,
        outcome: SessionOutcome.connected,
      ),
    );
    await env.connections.delete('a');
    expect(await env.forwards.getAll(), isEmpty);
    final h = await env.history.watchRecent().first;
    expect(h.single.connectionId, isNull);
  });

  test('secrets live only in the credential store, never in SQLite', () async {
    final key = await SshKeyCodec.generate(KeyAlgorithmChoice.ed25519, passphrase: 'key-pass-123');
    final cred = await env.vault.savePassword(label: 'db', username: 'u', password: 'S3cret-Passw0rd');
    final meta = await env.vault.importKey(
      label: 'k',
      privatePem: key.privatePem,
      passphrase: 'key-pass-123',
      rememberPassphrase: true,
    );
    await env.connections.upsert(profile('a', cred: cred.id, key: meta.id));

    final dump = await dumpDatabase();
    expect(dump, contains(cred.secretRef));
    expect(dump, isNot(contains('S3cret-Passw0rd')));
    expect(dump, isNot(contains('key-pass-123')));
    expect(dump, isNot(contains('PRIVATE KEY')));
    for (final line in key.privatePem.split('\n').skip(1).where((l) => l.length > 20 && !l.startsWith('-'))) {
      expect(dump, isNot(contains(line)));
    }
    expect(await env.vault.readPassword(cred.id), 'S3cret-Passw0rd');

    await env.vault.deleteCredential(cred.id);
    await env.vault.deleteKey(meta.id);
    expect(env.secrets.debugValues, isEmpty, reason: 'deleting metadata deletes the secret');
    expect((await env.connections.getById('a'))!.credentialId, isNull);
  });

  test('passphrases not remembered stay in the session store only', () async {
    final key = await SshKeyCodec.generate(KeyAlgorithmChoice.ed25519, passphrase: 'pp');
    final meta = await env.vault.importKey(label: 'k', privatePem: key.privatePem);
    await env.vault.storePassphrase(meta, 'pp', persist: false);
    expect(env.secrets.debugValues.values, isNot(contains('pp')));
    expect(await env.vault.readSavedPassphrase(meta), 'pp');
  });

  group('jump hosts', () {
    Future<SshTarget> resolve(String id) async =>
        SshTargetResolver(env.connections).resolve((await env.connections.getById(id))!, const AppSettings());

    test('nested chain is ordered from the outside in', () async {
      await env.connections.upsert(profile('outer'));
      await env.connections.upsert(profile('inner', jump: 'outer'));
      await env.connections.upsert(profile('web', jump: 'inner'));
      expect((await resolve('web')).jumpChain.map((t) => t.label), ['outer', 'inner']);
    });

    test('ProxyJump through a saved host uses that host\'s own jump hosts', () async {
      await env.connections.upsert(profile('outer'));
      await env.connections.upsert(profile('inner', jump: 'outer'));
      await env.connections.upsert(profile('web', proxyJump: 'inner.example,me@extra:2200'));
      final chain = (await resolve('web')).jumpChain;
      expect(chain.map((t) => t.host), ['outer.example', 'inner.example', 'extra']);
      expect((chain.last.username, chain.last.port), ('me', 2200));
    });

    test('ProxyJump may name a saved connection, spaces and all, but not an invalid host', () async {
      await env.connections.upsert(profile('outer').copyWith(name: 'Office bastion'));
      await env.connections.upsert(profile('web', proxyJump: 'Office bastion'));
      expect((await resolve('web')).jumpChain.map((t) => t.host), ['outer.example']);
      await env.connections.upsert(profile('bad', proxyJump: '*,evil.example'));
      await expectLater(resolve('bad'), throwsA(isA<AppException>()));
    });

    test('loops are reported, not followed', () async {
      await env.connections.upsert(profile('a'));
      await env.connections.upsert(profile('b', jump: 'a'));
      await env.connections.upsert(profile('a', jump: 'b'));
      await expectLater(
        resolve('a'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('loops'))),
      );
    });
  });

  group('backup', () {
    Future<void> fill() async {
      await env.groups.upsert(const ConnectionGroup(id: 'g1', name: 'Parent'));
      await env.groups.upsert(const ConnectionGroup(id: 'g2', name: 'Child', parentId: 'g1'));
      final cred = await env.vault.savePassword(label: 'db', password: 'S3cret-Passw0rd');
      await env.connections.upsert(profile('bastion'));
      await env.connections.upsert(profile('web', group: 'g2', jump: 'bastion', cred: cred.id));
      await env.forwards.upsert(
        PortForwardRule(
          id: 'f',
          connectionId: 'web',
          type: ForwardType.local,
          bindPort: 81,
          targetHost: 't',
          targetPort: 80,
          createdAt: at,
        ),
      );
      await env.snippets.upsert(CommandSnippet(id: 's', name: 'n', command: 'uptime', createdAt: at, updatedAt: at));
      await env.knownHosts.add(
        KnownHost(id: 'k', hostPattern: 'web.example', keyType: 'ssh-ed25519', fingerprint: 'SHA256:A', createdAt: at),
      );
    }

    test('plain export contains no secrets and imports with a warning about them', () async {
      await fill();
      final text = await backup(env).export(const ExportOptions());
      expect(text, isNot(contains('S3cret-Passw0rd')));
      final other = TestEnv();
      addTearDown(other.dispose);
      final s = await backup(other).import(text, importKnownHosts: true);
      expect((s.connections, s.groups, s.forwards, s.snippets, s.knownHosts, s.credentials), (2, 2, 1, 1, 1, 0));
      expect(s.warnings.single, contains('password'));
      final web = (await other.connections.getById('web'))!;
      expect((web.jumpHostId, web.groupId, web.credentialId), ('bastion', 'g2', null));
    });

    test('endpoints and their trusted certificates are exported and imported', () async {
      await fill();
      await env.endpoints.upsert(endpoint('e1', group: 'g1', pin: 'cd' * 32));
      await env.endpoints.upsert(endpoint('e2', name: 'Telnet box', protocol: 'telnet-from-the-future'));
      // Written by hand: the app refuses such an address.
      await env.endpoints.upsert(
        endpoint('e3', name: 'Leaky').copyWith(options: const HttpEndpointOptions(path: '/?token=abc').toJson()),
      );
      final text = await backup(env).export(const ExportOptions());
      final other = TestEnv();
      addTearDown(other.dispose);
      // The certificate comes in only when the user trusts the file's host
      // keys and certificates.
      final s = await backup(other).import(text, importKnownHosts: true);
      expect(s.endpoints, 1);
      expect(s.toString(), endsWith(', 1 endpoints'));
      expect(s.warnings, contains(contains('"Telnet box": telnet-from-the-future endpoints are not supported')));
      final e1 = (await other.endpoints.getById('e1'))!;
      expect((e1.groupId, e1.http.pinnedCertificate, e1.uri.path), ('g1', 'cd' * 32, '/api/health'));
      expect(await other.endpoints.getById('e2'), isNull);
      expect(s.warnings, contains(contains('"Leaky": skipped, The address contains a "token" parameter')));
      expect(await other.endpoints.getById('e3'), isNull);
    });

    test('an export without endpoints imports as before', () async {
      await fill();
      final doc = jsonDecode(await backup(env).export(const ExportOptions())) as Map<String, Object?>;
      (doc['data']! as Map<String, Object?>).remove('endpoints');
      final other = TestEnv();
      addTearDown(other.dispose);
      final s = await backup(other).import(jsonEncode(doc));
      expect((s.connections, s.endpoints), (2, 0));
      expect(s.toString(), isNot(contains('endpoints')));
    });

    test('an import never loosens what the app may run on a server', () async {
      await fill();
      await env.connections.upsert(
        (await env.connections.getById('web'))!.copyWith(executionPolicy: ExecutionPolicy.off),
      );
      final doc = jsonDecode(await backup(env).export(const ExportOptions())) as Map<String, Object?>;
      final rows = (doc['data']! as Map<String, Object?>)['connections']! as List;
      final web = rows.cast<Map<String, Object?>>().singleWhere((r) => r['id'] == 'web');
      expect(web['executionPolicy'], 'off');

      // A file from before policies existed, imported where "web" is stricter.
      for (final r in rows.cast<Map<String, Object?>>()) {
        r.remove('executionPolicy');
      }
      final other = TestEnv();
      addTearDown(other.dispose);
      await other.connections.upsert(profile('web').copyWith(executionPolicy: ExecutionPolicy.readOnly));
      final s = await backup(other).import(jsonEncode(doc), replaceExisting: true);
      expect((await other.connections.getById('web'))!.executionPolicy, ExecutionPolicy.readOnly);
      expect((await other.connections.getById('bastion'))!.executionPolicy, ExecutionPolicy.approval);
      expect(s.warnings, contains(contains('"web": kept "Read-only" for commands from the app')));
      expect(s.warnings.where((w) => w.contains('commands from the app')), hasLength(1));

      // A stricter file is applied, and says nothing.
      web['executionPolicy'] = 'off';
      final again = await backup(other).import(jsonEncode(doc), replaceExisting: true);
      expect((await other.connections.getById('web'))!.executionPolicy, ExecutionPolicy.off);
      expect(again.warnings.where((w) => w.contains('commands from the app')), isEmpty);

      // A value this version does not know reads as the strictest.
      web['executionPolicy'] = 'from-the-future';
      await backup(other).import(jsonEncode(doc), replaceExisting: true);
      expect((await other.connections.getById('web'))!.executionPolicy, ExecutionPolicy.off);
    });

    test('secrets are refused without a passphrase', () async {
      await expectLater(backup(env).export(const ExportOptions(includeSecrets: true)), throwsA(isA<AppException>()));
    });

    test('encrypted export round-trips secrets; wrong passphrase and tampering fail', () async {
      await fill();
      final text = await backup(env).export(const ExportOptions(includeSecrets: true, passphrase: 'long passphrase'));
      expect(text, isNot(contains('S3cret-Passw0rd')));
      expect(text, isNot(contains('web.example')));
      final other = TestEnv();
      addTearDown(other.dispose);
      await expectLater(backup(other).import(text), throwsA(isA<AppException>()));
      await expectLater(backup(other).import(text, passphrase: 'wrong'), throwsA(isA<AppException>()));
      final tampered = jsonDecode(text) as Map<String, Object?>;
      final field = tampered.entries
          .where((e) => e.value is String)
          .reduce((a, b) => (a.value! as String).length > (b.value! as String).length ? a : b)
          .key;
      final v = tampered[field]! as String;
      tampered[field] = (v[10] == 'A' ? 'B' : 'A') + v.substring(1, 10) + (v[10] == 'A' ? 'B' : 'A') + v.substring(11);
      await expectLater(
        backup(other).import(jsonEncode(tampered), passphrase: 'long passphrase'),
        throwsA(isA<AppException>()),
      );
      expect(await other.connections.getAll(), isEmpty);

      await backup(other).import(text, passphrase: 'long passphrase');
      final web = (await other.connections.getById('web'))!;
      expect(await other.vault.readPassword(web.credentialId!), 'S3cret-Passw0rd');
    });

    test('a damaged export imports nothing at all', () async {
      await fill();
      final doc = jsonDecode(await backup(env).export(const ExportOptions())) as Map<String, Object?>;
      final data = doc['data']! as Map<String, Object?>;
      data['secrets'] = {'credential:${((data['credentials']! as List).first as Map)['id']}': 'leftover'};
      ((data['snippets']! as List).first as Map<String, Object?>).remove('id');
      final other = TestEnv();
      addTearDown(other.dispose);
      await expectLater(
        backup(other).import(jsonEncode(doc)),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('Nothing was imported'))),
      );
      expect(await other.connections.getAll(), isEmpty);
      expect(await other.groups.getAll(), isEmpty);
      expect(other.secrets.debugValues, isEmpty);
    });

    test('foreign files are rejected', () async {
      for (final bad in [
        'not json',
        '[]',
        '{}',
        '{"format":"handu-link-export","version":99,"data":{}}',
        '{"format":"handu-link-export","version":1}',
      ]) {
        await expectLater(backup(env).import(bad), throwsA(isA<AppException>()), reason: bad);
      }
    });
  });

  test('app lock stores a verifier, not the passphrase', () async {
    final store = MemorySecretStore();
    final lock = AppLockVault(store);
    await expectLater(lock.setPassphrase('abc'), throwsA(isA<AppException>()));
    await lock.setPassphrase('open sesame');
    expect(store.debugValues.values.join(), isNot(contains('sesame')));
    expect(await lock.verify('open sesame'), isTrue);
    expect(await lock.verify('open sesamf'), isFalse);
  });
}
