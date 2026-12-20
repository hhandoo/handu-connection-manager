import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../../app/configuration/app_identity.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';

final _log = Logger('secrets.file');

/// Windows only: protects the one file in which flutter_secure_storage keeps
/// every saved password, key and the app lock's verifier.
///
/// The plugin encrypts the whole set with DPAPI into that file, rewrites it in
/// place on every change, guards it only within its own process, and deletes
/// it when it cannot decrypt or parse it. A crash during a write, or a second
/// copy of the app writing at the same moment, could therefore lose every
/// secret. Around each use of the store this guard:
///
/// * takes an exclusive lock on a file next to it, so copies of the app take
///   turns instead of overwriting each other's changes;
/// * refuses to go on when the file is there but cannot be opened, which the
///   plugin would read as "no secrets" and then overwrite;
/// * keeps a copy of the file as it was after the last change that worked,
///   and puts it back when the file is missing, trying once more when the
///   plugin has just deleted a file it could not read. The copy is the same
///   DPAPI-encrypted bytes, so nothing is stored less safely.
///
/// The file's name, place and format stay the plugin's, so existing installs
/// keep their secrets.
class SecretFileGuard {
  SecretFileGuard(this._folder, {this.lockWait = const Duration(seconds: 15)});

  /// The folder the plugin keeps its file in.
  final Future<Directory> Function() _folder;

  /// How long to wait for another copy of the app to finish with the store.
  final Duration lockWait;

  static const fileName = 'flutter_secure_storage.dat';
  static const backupName = '$fileName.bak';
  static const lockName = 'flutter_secure_storage.lock';

  /// Lock errors that mean another process holds the lock: ERROR_LOCK_VIOLATION
  /// on Windows; EAGAIN or EACCES elsewhere (EAGAIN is 11 on Linux, 35 on macOS).
  static Set<int> get _heldElsewhere => Platform.isWindows ? const {33} : const {11, 13, 35};

  Future<void> _turn = Future.value();

  /// Runs [body], which uses the store, with the file protected. [changes]
  /// tells whether it may write the file, so the copy is brought up to date.
  Future<T> run<T>(Future<T> Function() body, {bool changes = false}) {
    final result = _turn.then((_) => _guarded(body, changes));
    _turn = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<T> _guarded<T>(Future<T> Function() body, bool changes) async {
    final dir = await _folder();
    final file = File(p.join(dir.path, fileName));
    final backup = File(p.join(dir.path, backupName));
    final lock = await _lock(dir);
    try {
      await _restore(file, backup);
      if (file.existsSync()) {
        await (await file.open()).close();
        // An install from before this guard has a file but no copy yet: take
        // one before the plugin gets a chance to delete the file.
        if (!backup.existsSync()) await _backUp(file, backup);
      }
      T result;
      try {
        result = await body();
      } on Object {
        // The plugin has deleted a file it could not read: put the last good
        // copy back, so the secrets are there once the cause is gone.
        if (!await _restore(file, backup)) rethrow;
        // A write cut short (a crash, a power cut) leaves a broken file and a
        // good copy: with the copy back in place, one more try works.
        try {
          result = await body();
        } on Object {
          await _restore(file, backup);
          rethrow;
        }
      }
      if (changes) await _backUp(file, backup);
      return result;
    } finally {
      await _unlock(lock);
    }
  }

  Future<RandomAccessFile?> _lock(Directory dir) async {
    final RandomAccessFile handle;
    try {
      await dir.create(recursive: true);
      handle = await File(p.join(dir.path, lockName)).open(mode: FileMode.append);
    } on FileSystemException catch (e) {
      _log.warn('Could not open the credential store lock; going on without it', error: e);
      return null;
    }
    final deadline = DateTime.now().add(lockWait);
    while (true) {
      try {
        await handle.lock(FileLock.exclusive);
        return handle;
      } on FileSystemException catch (e) {
        if (!_heldElsewhere.contains(e.osError?.errorCode)) {
          // Locks may not work on this file system at all; that must not
          // make the store unusable.
          _log.warn('Could not lock the credential store; going on without it', error: e);
          await handle.close();
          return null;
        }
        if (DateTime.now().isAfter(deadline)) {
          await handle.close();
          throw AppException(
            FailureKind.secureStorageUnavailable,
            'The credential store is busy.',
            hint: 'Another copy of ${AppIdentity.name} is using it. Close the other window and try again.',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  }

  static Future<void> _unlock(RandomAccessFile? handle) async {
    if (handle == null) return;
    try {
      await handle.unlock();
    } on FileSystemException {
      // Closing releases it as well.
    }
    await handle.close();
  }

  /// Writes [bytes] to [target] without ever leaving a half-written file in
  /// its place: a full copy next to it first, then a rename over it.
  static Future<void> _replace(File target, List<int> bytes) async {
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
  }

  /// Whether the copy was put back.
  static Future<bool> _restore(File file, File backup) async {
    try {
      if (file.existsSync() || !backup.existsSync()) return false;
      await _replace(file, await backup.readAsBytes());
      _log.warn('Put back the last good copy of the credential store file');
      return true;
    } on FileSystemException catch (e) {
      _log.warn('Could not put back the copy of the credential store file', error: e);
      return false;
    }
  }

  static Future<void> _backUp(File file, File backup) async {
    try {
      if (!file.existsSync()) return;
      await _replace(backup, await file.readAsBytes());
    } on FileSystemException catch (e) {
      // The change itself worked; the previous copy stays.
      _log.warn('Could not update the copy of the credential store file', error: e);
    }
  }
}
