import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/data/secure/secret_file_guard.dart';
import 'package:handu_link/data/secure/secure_secret_store.dart';
import 'package:handu_link/domain/interfaces/secret_store.dart';
import 'package:path/path.dart' as p;

/// Fails as flutter_secure_storage_windows does when it cannot decrypt its
/// file: with a plain Dart exception, not a PlatformException.
class _UndecryptableStorage extends Fake implements FlutterSecureStorage {
  Never _fail() => throw const FormatException('Unexpected character', '{"secret": "hunter2"');

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _fail();

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _fail();

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _fail();
}

/// Keeps values in a map, as the plugin does in the OS store.
class _MapStorage extends Fake implements FlutterSecureStorage {
  final values = <String, String>{};

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => Map.of(values);

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key] = value!;

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values.remove(key);
}

void main() {
  group('SecureSecretStore', () {
    test('deletes by prefix within the app\'s own names only', () async {
      final storage = _MapStorage();
      final store = SecureSecretStore(storage: storage);
      await store.write('connection.a.env.1', 'x');
      await store.write('connection.a.env.2', 'y');
      await store.write('connection.ab.env.1', 'other connection');
      await store.write('app.lock.verifier', 'lock');
      storage.values['another.app.connection.a.env.1'] = 'not ours';

      expect(await store.deleteByPrefix('connection.a.'), 2);
      expect(storage.values.keys, hasLength(3));
      expect(await store.read('connection.ab.env.1'), 'other connection');
      expect(await store.read('app.lock.verifier'), 'lock');
      expect(storage.values['another.app.connection.a.env.1'], 'not ours');
    });

    test('deleting by prefix fails as the store does when it cannot be read', () async {
      final store = SecureSecretStore(storage: _UndecryptableStorage());
      await expectLater(
        store.deleteByPrefix('connection.a.'),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.secureStorageUnavailable)),
      );
      await expectLater(
        const UnavailableSecretStore('none').deleteByPrefix('connection.a.'),
        throwsA(isA<AppException>()),
      );
    });

    final unavailable = isA<AppException>().having((e) => e.kind, 'kind', FailureKind.secureStorageUnavailable);

    test('an error that is not a PlatformException is reported as an unavailable store', () async {
      final store = SecureSecretStore(storage: _UndecryptableStorage());
      await expectLater(store.read('a'), throwsA(unavailable));
      await expectLater(store.write('a', 'b'), throwsA(unavailable));
      await expectLater(store.delete('a'), throwsA(unavailable));
      expect((await store.probe()).state, SecretStoreState.unavailable);
    });

    test('the decrypted text in such an error never reaches the message', () async {
      final store = SecureSecretStore(storage: _UndecryptableStorage());
      await expectLater(
        store.read('a'),
        throwsA(
          isA<AppException>().having((e) => '${e.message} ${e.hint} ${e.cause}', 'text', isNot(contains('hunter2'))),
        ),
      );
    });
  });

  group('SecretFileGuard', () {
    late Directory dir;
    late SecretFileGuard guard;
    late File file;
    late File backup;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('handu-secrets-');
      guard = SecretFileGuard(() async => dir, lockWait: const Duration(seconds: 5));
      file = File(p.join(dir.path, 'flutter_secure_storage.dat'));
      backup = File(p.join(dir.path, 'flutter_secure_storage.dat.bak'));
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('keeps the file under the name earlier releases used', () {
      expect(SecretFileGuard.fileName, 'flutter_secure_storage.dat');
    });

    test('keeps a copy of the file as it was after each change', () async {
      await guard.run(() async => file.writeAsStringSync('v1'), changes: true);
      expect(backup.readAsStringSync(), 'v1');
      // A secret deleted later must not come back from the copy.
      await guard.run(() async => file.writeAsStringSync('v2'), changes: true);
      expect(backup.readAsStringSync(), 'v2');
      // Reading changes nothing, so the copy is left alone.
      await guard.run(() async => file.writeAsStringSync('not a change'));
      expect(backup.readAsStringSync(), 'v2');
    });

    test('puts the copy back when the store deletes a file it could not read', () async {
      await guard.run(() async => file.writeAsStringSync('good'), changes: true);
      // What the Windows plugin does with a file it cannot decrypt.
      Future<void> undecryptable() async {
        file.deleteSync();
        throw const FormatException('Failure on CryptUnprotectData()');
      }

      await expectLater(guard.run(undecryptable), throwsA(isA<FormatException>()));
      expect(file.readAsStringSync(), 'good');
      await expectLater(guard.run(undecryptable, changes: true), throwsA(isA<FormatException>()));
      expect(file.readAsStringSync(), 'good');
      expect(backup.readAsStringSync(), 'good');
    });

    test('a file broken by a write cut short is replaced by the copy, and the change then goes through', () async {
      await guard.run(() async => file.writeAsStringSync('good'), changes: true);
      file.writeAsStringSync('half-writ'); // the app stopped during a save
      var calls = 0;
      // What the Windows plugin does: delete a file it cannot read, else write.
      final result = await guard.run(() async {
        calls++;
        if (file.readAsStringSync() != 'good') {
          file.deleteSync();
          throw const FormatException('Failure on CryptUnprotectData()');
        }
        file.writeAsStringSync('good+new');
        return 'saved';
      }, changes: true);
      expect(result, 'saved');
      expect(calls, 2);
      expect(file.readAsStringSync(), 'good+new');
      expect(backup.readAsStringSync(), 'good+new');
    });

    test('a file from before the copy existed is copied before the store first uses it', () async {
      file.writeAsStringSync('secrets of an earlier release');
      await expectLater(
        guard.run(() async {
          file.deleteSync();
          throw const FormatException('Failure on CryptUnprotectData()');
        }),
        throwsA(isA<FormatException>()),
      );
      expect(file.readAsStringSync(), 'secrets of an earlier release');
    });

    test('puts the copy back before the store is used when the file is missing', () async {
      backup.writeAsStringSync('good');
      final seen = await guard.run(() async => file.readAsStringSync());
      expect(seen, 'good');
    });

    test('without a file or a copy, the store starts empty as before', () async {
      final existed = await guard.run(() async => file.existsSync());
      expect(existed, isFalse);
      await guard.run(() async => file.writeAsStringSync('first'), changes: true);
      expect(backup.readAsStringSync(), 'first');
    });

    test('never lets the store run when its file is there but cannot be opened', () async {
      // The plugin reads such a file as "no secrets", and its next write
      // would then keep only the new one. A socket stands in for a file that
      // another program holds open: it exists, but opening it fails.
      final socket = await ServerSocket.bind(InternetAddress(file.path, type: InternetAddressType.unix), 0);
      addTearDown(socket.close);
      var ran = false;
      await expectLater(guard.run(() async => ran = true, changes: true), throwsA(isA<FileSystemException>()));
      expect(ran, isFalse);
    }, skip: Platform.isWindows ? 'Unix sockets' : null);

    test('one change at a time within the app', () async {
      final order = <String>[];
      final first = Completer<void>();
      final a = guard.run(() async {
        order.add('a starts');
        await first.future;
        order.add('a ends');
      }, changes: true);
      final b = guard.run(() async => order.add('b'), changes: true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      first.complete();
      await Future.wait([a, b]);
      expect(order, ['a starts', 'a ends', 'b']);
    });

    test('a failed change does not stop the next one', () async {
      await expectLater(guard.run(() async => throw StateError('x'), changes: true), throwsStateError);
      expect(await guard.run(() async => 'next'), 'next');
    });

    /// Another copy of the app, holding the store's lock until told to let go.
    /// A separate process, because a process never conflicts with its own
    /// locks on Linux and macOS.
    Future<Process> anotherCopy() async {
      final sdk = p.join(Platform.environment['FLUTTER_ROOT']!, 'bin', 'cache', 'dart-sdk', 'bin');
      final script = File(p.join(dir.path, 'hold_lock.dart'))
        ..writeAsStringSync('''
import 'dart:io';
Future<void> main(List<String> args) async {
  final file = await File(args.first).open(mode: FileMode.append);
  await file.lock(FileLock.blockingExclusive);
  stdout.writeln('locked');
  await stdin.first;
  await file.unlock();
  await file.close();
}
''');
      final other = await Process.start(p.join(sdk, Platform.isWindows ? 'dart.exe' : 'dart'), [
        script.path,
        p.join(dir.path, SecretFileGuard.lockName),
      ]);
      addTearDown(other.kill);
      await other.stdout
          .transform(const SystemEncoding().decoder)
          .firstWhere((l) => l.contains('locked'))
          .timeout(const Duration(seconds: 30));
      return other;
    }

    Future<void> letGo(Process other) async {
      other.stdin.writeln('done');
      await other.exitCode;
    }

    final noSdk = Platform.environment['FLUTTER_ROOT'] == null ? 'Needs the Dart SDK of FLUTTER_ROOT' : null;

    test('another copy of the app waits for its turn', () async {
      final other = await anotherCopy();
      var ran = false;
      final mine = guard.run(() async => ran = true, changes: true);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(ran, isFalse, reason: 'the other copy holds the lock');
      await letGo(other);
      await mine.timeout(const Duration(seconds: 10));
      expect(ran, isTrue);
    }, skip: noSdk);

    test('gives up with a clear error when another copy keeps the store busy', () async {
      final other = await anotherCopy();
      final impatient = SecretFileGuard(() async => dir, lockWait: const Duration(milliseconds: 300));
      await expectLater(
        impatient.run(() async {}),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.secureStorageUnavailable)),
      );
      await letGo(other);
    }, skip: noSdk);
  });
}
