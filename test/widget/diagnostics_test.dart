import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/app/providers.dart';
import 'package:handu_link/app/startup_failure.dart';
import 'package:handu_link/core/logging/app_logger.dart';
import 'package:handu_link/core/logging/log_file.dart';
import 'package:handu_link/core/security/private_files.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/saving_file_picker.dart';
import '../support/test_env.dart';

void main() {
  setUpAll(() async {
    await loadAppFonts();
    AppLogging.init();
  });

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  late Directory tmp;
  late LogFile file;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('diagnostics_test');
    file = LogFile(Directory(p.join(tmp.path, LogFile.folderName)));
    // A record from an earlier session, as that session would have left it.
    await file.directory.create(recursive: true);
    final earlier = LogEntry(
      time: AppLogging.sessionStart.subtract(const Duration(days: 1)),
      level: Level.SEVERE,
      logger: 'ssh',
      message: 'Lost the connection to web-1',
      error: 'password=hunter2',
    );
    await File(file.path).writeAsString('${jsonEncode(earlier.toJson())}\nnot a record\n');
  });

  tearDown(() async {
    await AppLogging.detachFile();
    await tmp.delete(recursive: true);
  });

  /// The page reads the file for real; let that IO finish between frames.
  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  Future<AppSettings> stored(WidgetTester tester, TestEnv env) async {
    final raw = await tester.runAsync(() => env.settings.read(settingsKey));
    return AppSettings.fromJson(jsonDecode(raw!) as Map<String, Object?>);
  }

  Future<TestEnv> open(WidgetTester tester, {AppSettings settings = const AppSettings(), Size? size}) async {
    if (settings.keepLogFile) await tester.runAsync(() => AppLogging.attachFile(file));
    final env = await pumpApp(
      tester,
      location: '/settings?section=diagnostics',
      settings: settings,
      size: size ?? const Size(1360, 1400),
      overrides: [logFileProvider.overrideWithValue(file)],
    );
    await pumpUntil(tester, find.textContaining(' in 1 file'));
    return env;
  }

  testApp('a saved report is readable by this user only', (tester) async {
    final picker = SavingFilePicker.install(tester);
    final env = await open(tester);
    await tester.tap(find.text('Save report…'));
    for (var i = 0; i < 100 && picker.saved.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(picker.saved.single, endsWith('handu-link-diagnostics.txt'));
    if (PrivateFiles.applies) expect(await picker.modeOfSaved(tester), 0x180);
    await finish(tester, env);
  });

  testApp('shows the log file and what earlier sessions left in it', (tester) async {
    final env = await open(tester);
    expect(find.text('Keep a log file'), findsOneWidget);
    expect(find.text(file.path), findsOneWidget);
    expect(find.textContaining(' in 1 file'), findsOneWidget);
    expect(find.text('Earlier sessions'), findsOneWidget);
    final earlier = find.textContaining('Lost the connection to web-1');
    expect(earlier, findsOneWidget);
    final shown = tester.widget<Text>(earlier).data!;
    expect(shown, isNot(contains('hunter2')), reason: 'read back and redacted again');
    expect(find.text('1 damaged line was left out.'), findsOneWidget);
    expectNoOverflow(tester);
    await finish(tester, env);
  });

  testApp('the report has earlier sessions and this one, and is only copied when asked', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final env = await open(tester);
    Logger('test').warn('Something happened now');
    expect(copied, isNull);

    await tester.tap(find.text('Copy report'));
    for (var i = 0; i < 100 && copied == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(copied, isNotNull);
    final report = copied!;
    expect(report, contains('Log file: on, ${file.path}'));
    final earlierAt = report.indexOf('--- earlier sessions');
    final sessionAt = report.indexOf('--- this session');
    expect(earlierAt, greaterThan(0));
    expect(sessionAt, greaterThan(earlierAt));
    expect(report.indexOf('Lost the connection to web-1'), allOf(greaterThan(earlierAt), lessThan(sessionAt)));
    expect(report.indexOf('Something happened now'), greaterThan(sessionAt));
    expect(report, contains('(1 damaged lines left out)'));
    expect(report, isNot(contains('hunter2')));
    await settle(tester);
    await finish(tester, env);
  });

  testApp('turning the log file off and on is remembered and takes effect', (tester) async {
    final env = await open(tester);
    expect(AppLogging.file, same(file));
    final toggle = find.descendant(
      of: find.widgetWithText(SettingRow, 'Keep a log file'),
      matching: find.byType(Switch),
    );

    await tester.tap(toggle);
    await pumpUntil(tester, find.byWidgetPredicate((w) => w is Switch && !w.value));
    for (var i = 0; i < 20 && AppLogging.file != null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(AppLogging.file, isNull);
    expect((await stored(tester, env)).keepLogFile, isFalse);

    await tester.tap(toggle);
    await pumpUntil(tester, find.byWidgetPredicate((w) => w is Switch && w.value));
    expect(AppLogging.file, same(file));
    expect((await stored(tester, env)).keepLogFile, isTrue);
    await finish(tester, env);
  });

  testApp('the log files are deleted only after confirming', (tester) async {
    final env = await open(tester, settings: const AppSettings(keepLogFile: false));
    expect(AppLogging.file, isNull);

    await tester.tap(find.text('Delete…'));
    await settle(tester);
    expect(find.text('Delete the log files?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(await tester.runAsync(() => File(file.path).exists()), isTrue);

    await tester.tap(find.text('Delete…'));
    await settle(tester);
    await tester.tap(find.widgetWithText(DestructiveButton, 'Delete'));
    await pumpUntil(tester, find.text('No log files.'));
    expect(find.text('No log files.'), findsOneWidget);
    expect(await tester.runAsync(() => File(file.path).exists()), isFalse);
    expect(find.text('The log file is off, so nothing is kept between sessions.'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('a log file that stopped working says so', (tester) async {
    // A file where the folder should be.
    await tester.runAsync(() async {
      await file.directory.delete(recursive: true);
      await File(file.directory.path).writeAsString('in the way');
    });
    await tester.runAsync(() => AppLogging.attachFile(file));
    final env = await pumpApp(
      tester,
      location: '/settings?section=diagnostics',
      size: const Size(1360, 1400),
      overrides: [logFileProvider.overrideWithValue(file)],
    );
    await pumpUntil(tester, find.text('No log files.'));
    expect(find.text('The log file stopped working.'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('the startup failure screen points to the log file', (tester) async {
    await tester.pumpWidget(StartupFailureApp(error: StateError('database is locked'), logPath: file.path));
    await tester.pump();
    expect(find.text('database is locked'), findsOneWidget);
    expect(find.text(file.path), findsOneWidget);
    await tester.pumpWidget(StartupFailureApp(error: StateError('database is locked')));
    await tester.pump();
    expect(find.textContaining('log file'), findsNothing, reason: 'no file, no pointer');
  });

  testApp('fits a narrow window', (tester) async {
    final env = await open(tester, size: const Size(760, 1400));
    expectNoOverflow(tester);
    await finish(tester, env);
  });
}
