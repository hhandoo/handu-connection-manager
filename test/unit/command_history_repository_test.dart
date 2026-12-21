import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/data/database/app_database.dart';
import 'package:handu_link/data/repositories/drift_repositories.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/terminal/history/command_history_repository.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';

void main() {
  final at = DateTime(2026, 3, 1, 12);

  late TestEnv env;
  late AppSettings settings;
  late bool locked;
  late DateTime now;
  late CommandHistoryRepository repo;

  ConnectionProfile profile(String id) =>
      ConnectionProfile(id: id, name: id, host: '$id.lan', username: 'u', createdAt: at, updatedAt: at);

  CommandHistoryRepository make(TestEnv e) => CommandHistoryRepository(
    store: e.commandHistory,
    secrets: e.secrets,
    settings: () => settings,
    isLocked: () => locked,
    clock: () => now,
  );

  setUp(() async {
    env = TestEnv();
    settings = const AppSettings(commandHistoryEnabled: true, commandHistoryServers: ['web', 'db']);
    locked = false;
    now = at;
    await env.connections.upsert(profile('web'));
    await env.connections.upsert(profile('db'));
    repo = make(env);
  });

  tearDown(() async {
    await repo.dispose();
    await env.dispose();
  });

  group('recording', () {
    test('round trip: records and reads back, most recent first', () async {
      expect(await repo.record('web', 'ls -la'), isTrue);
      now = at.add(const Duration(minutes: 1));
      expect(await repo.record('web', 'uptime'), isTrue);
      final list = await repo.load('web');
      expect(list.map((e) => e.command), ['uptime', 'ls -la']);
      expect(await repo.load('db'), isEmpty);
    });

    test('records nothing while history is off, or off for the server, or for quick connect', () async {
      settings = const AppSettings(commandHistoryServers: ['web']);
      expect(await repo.record('web', 'ls'), isFalse);
      settings = const AppSettings(commandHistoryEnabled: true, commandHistoryServers: ['db']);
      expect(await repo.record('web', 'ls'), isFalse);
      expect(repo.isRecording(null), isFalse);
      expect(await env.commandHistory.count(), 0);
      // No key is made until something is recorded.
      expect(await env.secrets.read(CredentialVault.commandHistoryKeyRef), isNull);
    });

    test('a repeat counts one more use instead of a second row', () async {
      await repo.record('web', 'git status');
      now = at.add(const Duration(hours: 1));
      await repo.record('web', 'git status');
      expect(await env.commandHistory.count(connectionId: 'web'), 1);
      final e = (await repo.load('web')).single;
      expect(e.useCount, 2);
      expect(e.lastUsedAt, now);
      expect(e.firstUsedAt, at);
    });

    test('the same command on two servers is two rows with different digests', () async {
      await repo.record('web', 'uptime');
      await repo.record('db', 'uptime');
      final web = (await env.commandHistory.recent('web')).single;
      final db = (await env.commandHistory.recent('db')).single;
      expect(web.digest, isNot(db.digest));
    });

    test('the digest is keyed: it is not a plain hash of the command', () async {
      await repo.record('web', 'uptime');
      final row = (await env.commandHistory.recent('web')).single;
      // 32-byte HMAC, hex.
      expect(row.digest, matches(RegExp(r'^[0-9a-f]{64}$')));
      // Another key gives another digest for the same command.
      final other = TestEnv();
      addTearDown(other.dispose);
      await other.connections.upsert(profile('web'));
      final repo2 = make(other);
      addTearDown(repo2.dispose);
      await repo2.record('web', 'uptime');
      expect((await other.commandHistory.recent('web')).single.digest, isNot(row.digest));
    });

    test('skips leading-space lines, secrets, ignore patterns, long and multi-line commands', () async {
      settings = const AppSettings(
        commandHistoryEnabled: true,
        commandHistoryServers: ['web'],
        commandHistoryIgnorePatterns: ['mysql', 'kubectl * secret*', 'vault?read*'],
      );
      for (final c in [
        ' ls',
        'mysql -u root',
        'kubectl get secret db -o yaml',
        'vault read x',
        'export DB_PASSWORD=hunter2',
        'curl -u admin:hunter2 https://x',
        'curl -H "Authorization: Bearer abc.def.ghi" https://x',
        'openssl pkcs12 -passin pass:hunter2',
        'echo ghp_abcdefghijklmnopqrstuvwxyz0123',
        'a\nb',
        'x' * 5000,
      ]) {
        expect(await repo.record('web', c), isFalse, reason: c);
      }
      expect(await env.commandHistory.count(), 0);
      expect(await repo.record('web', 'mysqldump --help'), isTrue, reason: 'only the word "mysql" is ignored');
    });

    test('refuses to record or load while the app is locked', () async {
      await repo.record('web', 'ls');
      locked = true;
      expect(await repo.record('web', 'pwd'), isFalse);
      await expectLater(
        repo.load('web'),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notAllowed)),
      );
      expect(await repo.suggestionsFor('web'), isEmpty);
      locked = false;
      expect((await repo.load('web')).map((e) => e.command), ['ls']);
    });

    test('forget drops what was decrypted; the next load decrypts again', () async {
      await repo.record('web', 'ls');
      final first = await repo.load('web');
      expect(identical(first, await repo.load('web')), isTrue, reason: 'cached');
      repo.forget();
      expect(identical(first, await repo.load('web')), isFalse);
    });
  });

  group('encryption', () {
    test('a row moved to another server does not decrypt (connection id is the AAD)', () async {
      await repo.record('web', 'cat /etc/hosts');
      final row = (await env.commandHistory.recent('web')).single;
      await env.commandHistory.record('db', row.digest, row.sealed, at);
      expect(await repo.load('db'), isEmpty);
      expect((await repo.load('web')).single.command, 'cat /etc/hosts');
    });

    test('rows sealed with another key are skipped', () async {
      await repo.record('web', 'one');
      await env.secrets.write(CredentialVault.commandHistoryKeyRef, base64.encode(List.filled(32, 7)));
      repo.forget();
      expect(await repo.load('web'), isEmpty);
    });

    test('no plaintext and no key in the SQLite file', () async {
      final dir = await Directory.systemTemp.createTemp('handu-history-');
      addTearDown(() => dir.delete(recursive: true));
      final path = p.join(dir.path, 'app.db');
      final fileEnv = TestEnv(db: AppDatabase(NativeDatabase(File(path))));
      final fileRepo = make(fileEnv);
      await fileEnv.connections.upsert(profile('web'));
      const marker = 'echo distinctive-marker-0451';
      expect(await fileRepo.record('web', marker), isTrue);
      await fileRepo.dispose();
      await fileEnv.dispose();
      final key = (await fileEnv.secrets.read(CredentialVault.commandHistoryKeyRef))!;
      final bytes = <int>[];
      for (final f in dir.listSync().whereType<File>()) {
        bytes.addAll(f.readAsBytesSync());
      }
      final text = latin1.decode(bytes);
      expect(text.contains('distinctive-marker-0451'), isFalse);
      expect(text.contains(key), isFalse);
      expect(_containsBytes(bytes, base64.decode(key)), isFalse);
    });
  });

  group('retention and clearing', () {
    test('keeps the newest N per server', () async {
      settings = const AppSettings(
        commandHistoryEnabled: true,
        commandHistoryServers: ['web'],
        commandHistoryMaxPerServer: 100,
      );
      for (var i = 0; i < 105; i++) {
        now = at.add(Duration(seconds: i));
        await repo.record('web', 'echo $i');
      }
      final list = await repo.load('web');
      expect(list, hasLength(100));
      expect(list.first.command, 'echo 104');
      expect(list.last.command, 'echo 5');
    });

    test('deletes commands older than the age limit, at record time and with prune', () async {
      settings = const AppSettings(
        commandHistoryEnabled: true,
        commandHistoryServers: ['web', 'db'],
        commandHistoryMaxDays: 30,
      );
      await repo.record('web', 'old');
      await repo.record('db', 'old too');
      now = at.add(const Duration(days: 31));
      await repo.record('web', 'new');
      expect((await repo.load('web')).map((e) => e.command), ['new']);
      expect(await repo.load('db'), isEmpty);
      now = at.add(const Duration(days: 62));
      expect(await repo.prune(connectionIds: ['web']), 1);
      expect(await env.commandHistory.count(), 0);
    });

    test('clearing one server keeps the others and the key', () async {
      await repo.record('web', 'a');
      await repo.record('db', 'b');
      expect(await repo.clearConnection('web'), 1);
      expect(await repo.load('web'), isEmpty);
      expect((await repo.load('db')).single.command, 'b');
      expect(await env.secrets.read(CredentialVault.commandHistoryKeyRef), isNotNull);
    });

    test('clear all deletes every row and the key; a new key is made on the next record', () async {
      await repo.record('web', 'a');
      final key = await env.secrets.read(CredentialVault.commandHistoryKeyRef);
      final row = (await env.commandHistory.recent('web')).single;
      expect(await repo.clearAll(), 1);
      expect(await env.commandHistory.count(), 0);
      expect(await env.secrets.read(CredentialVault.commandHistoryKeyRef), isNull);
      // A copy of the old row is unreadable now.
      await env.commandHistory.record('web', row.digest, row.sealed, at);
      expect(await repo.load('web'), isEmpty);
      await repo.record('web', 'b');
      expect(await env.secrets.read(CredentialVault.commandHistoryKeyRef), isNot(key));
      expect((await repo.load('web')).map((e) => e.command), ['b']);
    });

    test('deleting a connection deletes its history', () async {
      await repo.record('web', 'a');
      await env.connections.delete('web');
      expect(await env.commandHistory.count(), 0);
    });

    test('deletes overwrite the rows in the database file (secure_delete)', () async {
      final dir = await Directory.systemTemp.createTemp('handu-history-');
      addTearDown(() => dir.delete(recursive: true));
      final path = p.join(dir.path, 'app.db');
      final db = AppDatabase(NativeDatabase(File(path)));
      final store = DriftCommandHistoryStore(db);
      await DriftConnectionRepository(db).upsert(profile('web'));
      // A recognisable sealed blob.
      final blob = utf8.encode('SEALED-BLOB-MARKER-' * 20);
      await store.record('web', 'd', blob, at);
      expect(await store.deleteForConnection('web'), 1);
      final secure = await db.customSelect('PRAGMA secure_delete').getSingle();
      expect(secure.data.values.first, 0, reason: 'restored after the delete');
      await db.close();
      final bytes = <int>[];
      for (final f in dir.listSync().whereType<File>()) {
        bytes.addAll(f.readAsBytesSync());
      }
      expect(latin1.decode(bytes).contains('SEALED-BLOB-MARKER'), isFalse);
    });

    test('a database backup holds no command history', () async {
      await repo.record('web', 'a');
      final dir = await Directory.systemTemp.createTemp('handu-history-');
      addTearDown(() => dir.delete(recursive: true));
      final backup = p.join(dir.path, 'backup.db');
      await env.db.backupTo(backup);
      final copy = AppDatabase(NativeDatabase(File(backup)));
      addTearDown(copy.close);
      expect(await DriftCommandHistoryStore(copy).count(), 0);
      expect((await DriftConnectionRepository(copy).getById('web'))?.name, 'web');
    });
  });

  group('filter', () {
    test('common command-line password forms are skipped', () {
      for (final c in [
        'docker login -u me -p hunter2',
        'podman login --password hunter2 quay.io',
        'echo hunter2 | sudo -S ls',
        'sudo -kS apt update',
        "CREATE USER u IDENTIFIED BY 'hunter2';",
        "ALTER USER root IDENTIFIED BY 'hunter2';",
        'redis-cli -a hunter2',
        'ldapsearch -x -D cn=admin -w hunter2',
        'mongo -u admin -p hunter2',
        'mongosh --password hunter2',
        'openssl enc -aes-256-cbc -k hunter2 -in a',
        'smbclient //h/s -U user%hunter2',
        'net user bob hunter2',
        'vault login s.abcdefghijklmnop',
        'mysql -phunter2',
        'sshpass -p hunter2 ssh host',
      ]) {
        expect(HistoryFilter.skipReason(c, const []), 'looks like it holds a secret', reason: c);
      }
    });

    test('ordinary commands are kept', () {
      for (final c in [
        'mkdir -p /tmp/a',
        'ssh -p 2222 host',
        'docker ps -a',
        'docker login registry.example.com',
        'sudo apt update',
        'sudo -i',
        'redis-cli ping',
        'net user',
        'vault login -method=oidc',
        'openssl x509 -in cert.pem -noout -text',
        'git log -p',
        'ls -la',
      ]) {
        expect(HistoryFilter.skipReason(c, const []), isNull, reason: c);
      }
    });

    test('patterns', () {
      expect(HistoryFilter.matches('ls', 'ls'), isTrue);
      expect(HistoryFilter.matches('ls', 'ls -la'), isTrue);
      expect(HistoryFilter.matches('ls', 'lsblk'), isFalse);
      expect(HistoryFilter.matches('*secret*', 'cat my-secret.txt'), isTrue);
      expect(HistoryFilter.matches('a?c', 'abc'), isTrue);
      expect(HistoryFilter.matches('a.c', 'abc'), isFalse, reason: 'not a regular expression');
      expect(HistoryFilter.matches('  ', 'x'), isFalse);
    });
  });
}

bool _containsBytes(List<int> hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}
