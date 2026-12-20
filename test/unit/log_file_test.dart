import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/logging/app_logger.dart';
import 'package:handu_link/core/logging/log_file.dart';
import 'package:handu_link/core/security/redaction.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

LogEntry entry(int n, {Level level = Level.INFO, DateTime? time, String? stack}) => LogEntry(
  time: time ?? DateTime(2026, 12, 1, 10).add(Duration(seconds: n)),
  level: level,
  logger: 'test',
  message: 'record $n',
  stack: stack,
);

void main() {
  late Directory tmp;
  late Directory logs;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('logfile_test');
    logs = Directory(p.join(tmp.path, LogFile.folderName));
  });
  // Every LogFile a test makes is closed before its folder is deleted:
  // Windows does not delete a folder holding an open file.
  final made = <LogFile>[];
  LogFile track(LogFile f) {
    made.add(f);
    return f;
  }

  tearDown(() async {
    await AppLogging.detachFile();
    for (final f in made) {
      await f.close();
    }
    made.clear();
    await tmp.delete(recursive: true);
  });

  Future<List<String>> names() async => [
    if (await logs.exists())
      for (final f in await logs.list().toList()) p.basename(f.path),
  ]..sort();

  group('LogFile', () {
    test('writes one JSON record per line and reads them back in order', () async {
      final file = track(LogFile(logs));
      await file.open();
      final when = DateTime.utc(2026, 12, 1, 9, 30, 15);
      file
        ..write(entry(1, time: when))
        ..write(
          LogEntry(
            time: when,
            level: Level.SEVERE,
            logger: 'ssh',
            message: 'failed',
            error: 'boom',
            stack: '#0 main\n#1 run',
            context: const {'host': 'web-1', 'port': 22, 'retry': false},
          ),
        );
      await file.flush();

      final lines = await File(file.path).readAsLines();
      expect(lines, hasLength(2));
      expect(jsonDecode(lines.first), {
        'time': '2026-12-01T09:30:15.000Z',
        'level': 'INFO',
        'logger': 'test',
        'message': 'record 1',
      });

      final tail = await file.readTail();
      expect(tail.unreadable, 0);
      expect(tail.truncated, isFalse);
      expect(tail.entries.map((e) => e.message), ['record 1', 'failed']);
      final failure = tail.entries.last;
      expect(failure.time, when.toLocal());
      expect(failure.level, Level.SEVERE);
      expect(failure.logger, 'ssh');
      expect(failure.error, 'boom');
      expect(failure.stack, '#0 main\n#1 run');
      expect(failure.context, {'host': 'web-1', 'port': 22, 'retry': false});
      expect(failure.toText(), endsWith('error=boom\n    #0 main\n    #1 run'));
    });

    test('records below its level stay out of the file', () async {
      final file = track(LogFile(logs));
      await file.open();
      file
        ..write(entry(1, level: Level.FINE))
        ..write(entry(2, level: Level.WARNING));
      final tail = await file.readTail();
      expect(tail.entries.map((e) => e.message), ['record 2']);
    });

    test('rotates so that at most keptFiles files of about maxFileBytes exist', () async {
      final file = track(LogFile(logs, maxFileBytes: 1024, keptFiles: 3));
      await file.open();
      for (var n = 0; n < 200; n++) {
        file.write(entry(n));
      }
      await file.flush();

      expect(await names(), [LogFile.fileName, '${LogFile.fileName}.1', '${LogFile.fileName}.2']);
      for (final f in await file.existingFiles()) {
        expect(await f.length(), lessThanOrEqualTo(1024));
      }
      expect(await file.totalBytes(), lessThanOrEqualTo(3 * 1024));

      final messages = (await file.readTail()).entries.map((e) => e.message).toList();
      expect(messages.last, 'record 199', reason: 'the newest record is kept');
      expect(messages, isNot(contains('record 0')), reason: 'the oldest records are dropped');
      final numbers = [for (final m in messages) int.parse(m.split(' ').last)];
      expect(numbers, [for (var n = numbers.first; n < 200; n++) n], reason: 'nothing in between is lost');
    });

    test('the folder and every file it starts are private to the user', () async {
      int mode(String path) => FileStat.statSync(path).mode & 0x1ff;
      final file = track(LogFile(logs, maxFileBytes: 1024, keptFiles: 2));
      await file.open();
      for (var n = 0; n < 40; n++) {
        file.write(entry(n));
      }
      await file.flush();
      expect(mode(logs.path), 0x1c0, reason: '0700');
      expect(await names(), [LogFile.fileName, '${LogFile.fileName}.1']);
      for (final f in await file.existingFiles()) {
        expect(mode(f.path), 0x180, reason: '0600: ${f.path}');
      }
    }, skip: Platform.isLinux || Platform.isMacOS ? false : 'Only Linux and macOS change permissions');

    test('with one kept file, rotating starts the file again', () async {
      final file = track(LogFile(logs, maxFileBytes: 1024, keptFiles: 1));
      await file.open();
      for (var n = 0; n < 50; n++) {
        file.write(entry(n));
      }
      await file.flush();
      expect(await names(), [LogFile.fileName]);
      expect(await File(file.path).length(), lessThanOrEqualTo(1024));
      expect((await file.readTail()).entries.last.message, 'record 49');
    });

    test('reads only the newest part of large files, dropping the cut line', () async {
      final file = track(LogFile(logs, maxFileBytes: 1024, keptFiles: 3));
      await file.open();
      for (var n = 0; n < 60; n++) {
        file.write(entry(n));
      }
      final tail = await file.readTail(maxBytes: 300);
      expect(tail.truncated, isTrue);
      expect(tail.unreadable, 0, reason: 'a line cut by the budget is not damage');
      expect(tail.entries, isNotEmpty);
      expect(tail.entries.last.message, 'record 59');
      expect(tail.entries.length, lessThan(5));
    });

    test('damaged lines are counted and skipped', () async {
      await logs.create(recursive: true);
      final good = jsonEncode(entry(1).toJson());
      await File(p.join(logs.path, LogFile.fileName)).writeAsString(
        [
          good,
          'not json at all',
          '{"time":"2026-12-01T10:00:00Z","level":"LOUD","logger":"x","message":"y"}',
          '[1, 2]',
          '',
          '{"time":"2026-12-01T10:00:00Z","level":"INFO","logger":"x","message":"cut off by a cra',
        ].join('\n'),
      );
      final tail = await track(LogFile(logs)).readTail();
      expect(tail.entries.map((e) => e.message), ['record 1']);
      expect(tail.unreadable, 4);
    });

    test('reading when there is no log yet gives nothing', () async {
      final file = track(LogFile(logs));
      final tail = await file.readTail();
      expect(tail.entries, isEmpty);
      expect(await file.existingFiles(), isEmpty);
      expect(await file.totalBytes(), 0);
    });

    test('deleting removes every log file, keeps other files and goes on writing', () async {
      final file = track(LogFile(logs, maxFileBytes: 1024));
      await file.open();
      for (var n = 0; n < 40; n++) {
        file.write(entry(n));
      }
      await file.flush();
      // Left behind by a version that kept more files, and someone else's.
      await File(p.join(logs.path, '${LogFile.fileName}.7')).writeAsString('old');
      await File(p.join(logs.path, 'notes.txt')).writeAsString('mine');

      await file.deleteFiles();
      expect(await names(), [LogFile.fileName, 'notes.txt'], reason: 'a new, empty file was started');
      expect(await File(file.path).length(), 0);

      file.write(entry(100));
      final tail = await file.readTail();
      expect(tail.entries.map((e) => e.message), ['record 100']);
    });

    test('closing writes what was queued, then stops', () async {
      final file = track(LogFile(logs));
      await file.open();
      file.write(entry(1));
      final closing = file.close();
      file.write(entry(2));
      await closing;
      expect(file.isActive, isFalse);
      expect((await file.readTail()).entries.map((e) => e.message), ['record 1']);
    });

    test('a folder that cannot be made stops the file without throwing', () async {
      // A file where the folder should be.
      await File(logs.path).writeAsString('in the way');
      final problems = <String>[];
      final file = track(LogFile(logs))..onFailure = problems.add;
      await file.open();
      expect(file.isActive, isFalse);
      expect(file.failure, isNotNull);
      expect(problems, [file.failure]);

      file.write(entry(1));
      await file.flush();
      expect(problems, hasLength(1), reason: 'writing after a failure is a no-op, not a new failure');

      // Once the way is clear, opening again works.
      await File(logs.path).delete();
      await file.open();
      expect(file.failure, isNull);
      file.write(entry(2));
      expect((await file.readTail()).entries.map((e) => e.message), ['record 2']);
    });

    test('only its own file names count as log files', () {
      expect(LogFile.isLogFileName(LogFile.fileName), isTrue);
      expect(LogFile.isLogFileName('${LogFile.fileName}.12'), isTrue);
      expect(LogFile.isLogFileName('${LogFile.fileName}.bak'), isFalse);
      expect(LogFile.isLogFileName('x${LogFile.fileName}'), isFalse);
    });
  });

  group('AppLogging with a log file', () {
    setUp(() {
      AppLogging.init();
      AppLogging.clear();
    });

    test('startup records go first, then new ones, each once', () async {
      final log = Logger('t');
      log.event('before the data folder was known');
      final file = track(LogFile(logs));
      await AppLogging.attachFile(file, includeEarlier: true);
      log.event('after');
      // Attaching again changes nothing.
      await AppLogging.attachFile(file, includeEarlier: true);
      log.event('later');
      await file.flush();
      expect((await file.readTail()).entries.map((e) => e.message), [
        'before the data folder was known',
        'after',
        'later',
      ]);
    });

    test('turned off, nothing is written; turned on again, only new records', () async {
      final log = Logger('t');
      final file = track(LogFile(logs));
      await AppLogging.useFile(file, enabled: true);
      log.event('one');
      await AppLogging.useFile(file, enabled: false);
      expect(AppLogging.file, isNull);
      log.event('two');
      await AppLogging.useFile(file, enabled: true);
      log.event('three');
      await file.flush();
      expect((await file.readTail()).entries.map((e) => e.message), ['one', 'three']);
      await AppLogging.useFile(null, enabled: true);
      expect(AppLogging.file, isNull, reason: 'without a file there is nothing to attach');
    });

    test('secrets never reach the file', () async {
      final file = track(LogFile(logs));
      await AppLogging.attachFile(file);
      Logger('t')
        ..event('login password=hunter2', {'token': 'hunter2', 'note': 'sftp://me:hunter2@host/'})
        ..failure(
          'key rejected',
          error: '-----BEGIN OPENSSH PRIVATE KEY-----\nhunter2\n-----END OPENSSH PRIVATE KEY-----',
          stackTrace: StackTrace.fromString('#0 connect (passphrase=hunter2)\n#1 main'),
        );
      await file.flush();
      final raw = await File(file.path).readAsString();
      expect(raw, isNot(contains('hunter2')));
      expect(raw, contains(redactedMarker));
      expect(raw, contains('#1 main'));
    });

    test('long messages and stack traces are cut, saying so', () async {
      final file = track(LogFile(logs));
      await AppLogging.attachFile(file);
      final frames = [for (var i = 0; i < 100; i++) '#$i frame$i'].join('\n');
      Logger('t').failure('x' * 20000, error: 'e', stackTrace: StackTrace.fromString(frames));
      await file.flush();
      final e = (await file.readTail()).entries.single;
      expect(e.message.length, lessThan(AppLogging.maxTextLength + 40));
      expect(e.message, endsWith('… (12000 more characters)'));
      final stack = e.stack!.split('\n');
      expect(stack, hasLength(AppLogging.maxStackLines + 1));
      expect(stack.last, '… 60 more frames');
    });

    test('a huge record costs little and is still cut, saying so', () async {
      final file = track(LogFile(logs));
      await AppLogging.attachFile(file);
      final watch = Stopwatch()..start();
      Logger('t')
        ..warn('hex ${'0123456789abcdef' * 20000}')
        ..warn('-----BEGIN RSA PRIVATE KEY-----\n${'A' * 100000}');
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      await file.flush();
      final entries = (await file.readTail()).entries;
      expect(entries[0].message, endsWith('more characters)'));
      expect(entries[0].message.length, lessThan(AppLogging.maxTextLength + 40));
      expect(entries[1].message, startsWith('$redactedMarker(private key)'));
      expect(entries[1].message, endsWith('more characters)'), reason: 'the part past the redacted head is noted');
      expect(entries[1].message, isNot(contains('AAAA')));
    });

    test('when the file fails, a warning is kept in memory', () async {
      await File(logs.path).writeAsString('in the way');
      final file = track(LogFile(logs));
      await AppLogging.attachFile(file);
      expect(file.isActive, isFalse);
      final warning = AppLogging.entries.singleWhere((e) => e.message == 'The log file stopped');
      expect(warning.level, Level.WARNING);
      expect(warning.context['path'], file.path);
    });
  });
}
