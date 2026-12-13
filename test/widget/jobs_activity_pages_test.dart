import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/jobs/job_engine.dart';
import 'package:handu_connection_manager/features/jobs/job_providers.dart';
import 'package:handu_connection_manager/features/jobs/run_command_job.dart';
import 'package:handu_connection_manager/features/remote/command_runner.dart';
import 'package:handu_connection_manager/shared/dialogs/app_dialogs.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/test_env.dart';

/// Stands in for [RunCommandJob]: records what it was asked to run.
class _FakeCommandJob implements JobHandler {
  final runs = <JobRecord>[];

  @override
  String get kind => RunCommandJob.id;

  @override
  Future<Map<String, Object?>?> run(JobContext context) async {
    runs.add(context.job);
    context.output(['ran ${context.job.params['command']}']);
    return {'exitCode': 0};
  }
}

/// Runs until it is cancelled, like a long command.
class _BlockingJob implements JobHandler {
  bool started = false;

  @override
  String get kind => RunCommandJob.id;

  @override
  Future<Map<String, Object?>?> run(JobContext context) async {
    started = true;
    await context.cancel.whenCancelled;
    throw AppException(FailureKind.cancelled, 'stopped');
  }
}

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  void go(String path) => rootNavigatorKey.currentContext!.go(path);

  testApp('a job shows its details and log; a waiting job is cancelled and removed by the user', (tester) async {
    final env = await pumpApp(tester, data: true, location: '/jobs?id=job-done');
    expect(find.text('Disk usage on server-1'), findsWidgets);
    expect(find.textContaining('Filesystem'), findsOneWidget);
    expect(find.text('exitCode'), findsOneWidget);
    expect(find.text('Run again'), findsNothing, reason: 'a completed job is not offered again');
    expectNoOverflow(tester);

    go('/jobs?id=job-waiting');
    await settle(tester);
    expect(find.text('This job was waiting when the app closed.'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('waiting for you'), findsWidgets);
    final waiting = await tester.runAsync(() => env.jobs.get('job-waiting'));
    expect(waiting!.state, JobState.queued, reason: 'nothing starts on a server at start-up');

    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect((await tester.runAsync(() => env.jobs.get('job-waiting')))!.state, JobState.cancelled);
    expect(find.text('Run again'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await settle(tester);
    expect(find.text('Remove this job?'), findsOneWidget);
    await tester.tap(find.text('Remove').last);
    await settle(tester);
    expect(await tester.runAsync(() => env.jobs.get('job-waiting')), isNull);
    expect(find.text('Rotate logs on server-1'), findsNothing);
    await finish(tester, env);
  });

  testApp('a failed command job can be run again', (tester) async {
    final handler = _FakeCommandJob();
    final env = await pumpApp(
      tester,
      data: true,
      location: '/jobs?id=job-failed',
      overrides: [
        jobEngineProvider.overrideWith((ref) {
          final engine = JobEngine(repository: ref.watch(jobRepositoryProvider), handlers: [handler]);
          ref.onDispose(engine.dispose);
          return engine;
        }),
      ],
    );
    expect(find.textContaining('No such file or directory'), findsWidgets);
    await tester.tap(find.text('Run again'));
    await settle(tester);
    // A normal command needs no confirmation.
    expect(handler.runs, hasLength(1));
    expect(handler.runs.single.params['command'], startsWith('df -h'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    expect((await tester.runAsync(() => env.jobs.get('job-failed')))!.state, JobState.completed);
    await finish(tester, env);
  });

  testApp('activity is searched, filtered and opens the job it belongs to', (tester) async {
    final env = await pumpApp(tester, data: true, location: '/activity');
    final rows = find.textContaining('Could not connect to');
    expect(rows, findsNWidgets(ActivityOutcome.values.length));
    expectNoOverflow(tester);

    await tester.enterText(find.byType(TextField).first, 'no event says this');
    await settle(tester);
    expect(rows, findsNothing);
    expect(find.text('Nothing matches'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '');
    await settle(tester);
    expect(rows, findsNWidgets(ActivityOutcome.values.length));

    await tester.tap(rows.first);
    await settle(tester);
    expect(find.text('Open job'), findsOneWidget);
    await tester.tap(find.text('Open job'));
    await settle(tester);
    expect(GoRouter.of(rootNavigatorKey.currentContext!).state.uri.toString(), '/jobs?id=job-failed');
    expect(find.textContaining('No such file or directory'), findsWidgets);

    // Turning recording off says so on the page.
    go('/activity');
    await settle(tester);
    final container = ProviderScope.containerOf(rootNavigatorKey.currentContext!);
    await container.read(settingsProvider.notifier).update((s) => s.copyWith(recordActivity: false));
    await settle(tester);
    expect(find.textContaining('Recording is turned off'), findsOneWidget);
    await finish(tester, env);
  });

  testApp('a snippet runs in the background only on the server the user picks', (tester) async {
    final handler = _FakeCommandJob();
    final env = await pumpApp(
      tester,
      data: true,
      location: '/snippets',
      overrides: [
        jobEngineProvider.overrideWith((ref) {
          final engine = JobEngine(repository: ref.watch(jobRepositoryProvider), handlers: [handler]);
          ref.onDispose(engine.dispose);
          return engine;
        }),
      ],
    );
    final runInBackground = find.bySemanticsLabel('Run in the background on a server…');
    expect(runInBackground, findsNWidgets(2));
    // The second card, "Disk usage": df -h {{path:/}}
    await tester.tap(runInBackground.last);
    await settle(tester);
    expect(find.text('Fill in the placeholders'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await settle(tester);

    expect(find.text('Run in the background'), findsOneWidget);
    expectNoOverflow(tester);
    // The dialog's button; the snippet cards behind it have their own.
    final run = find.widgetWithText(PrimaryButton, 'Run').last;
    expect(tester.widget<PrimaryButton>(run).onPressed, isNull, reason: 'no server is chosen for the user');

    await tester.tap(find.text('Choose a server…'));
    await settle(tester);
    await tester.tap(find.text('server-1 (deploy@host-1.example.com)').last);
    await settle(tester);
    await tester.tap(find.text('Run as root with sudo'));
    await settle(tester);
    await tester.tap(run);
    await settle(tester);

    expect(handler.runs, hasLength(1));
    final job = handler.runs.single;
    expect(job.connectionId, 'c1');
    expect(job.executionMode, JobExecutionMode.sshSession);
    expect(job.params['command'], 'df -h /');
    expect(job.params['elevation'], Elevation.sudo.name);
    expect(job.params['timeoutSeconds'], 600);
    final snippets = await tester.runAsync(env.snippets.getAll);
    expect(snippets!.firstWhere((x) => x.id == 's').useCount, 1);
    await finish(tester, env);
  });

  testApp('a destructive snippet asks before it runs in the background', (tester) async {
    final handler = _FakeCommandJob();
    final env = await pumpApp(
      tester,
      data: true,
      location: '/snippets',
      overrides: [
        jobEngineProvider.overrideWith((ref) {
          final engine = JobEngine(repository: ref.watch(jobRepositoryProvider), handlers: [handler]);
          ref.onDispose(engine.dispose);
          return engine;
        }),
      ],
    );
    // The first card: rm -rf {{folder}} {{other}}
    await tester.tap(find.bySemanticsLabel('Run in the background on a server…').first);
    await settle(tester);
    await tester.enterText(
      find.descendant(of: find.byType(AppDialog), matching: find.byType(TextField)).first,
      '/tmp/x',
    );
    await tester.tap(find.text('Continue'));
    await settle(tester);
    await tester.tap(find.text('Choose a server…'));
    await settle(tester);
    await tester.tap(find.textContaining('A very long connection name').last);
    await settle(tester);
    // The server asks before changes (the standard policy), so the dialog says
    // what the command can do and the button approves it.
    expect(find.textContaining(RegExp('^Destructive: ')), findsOneWidget);
    expect(find.textContaining('asks before commands that may change the system'), findsOneWidget);
    expect(find.widgetWithText(PrimaryButton, 'Run'), findsNWidgets(2), reason: 'only the snippet cards say "Run"');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Approve and run'));
    await settle(tester);

    // A destructive command is confirmed once more, with the server named.
    expect(find.text('Run a potentially destructive command?'), findsOneWidget);
    expect(find.textContaining('Server: A very long connection name'), findsOneWidget);
    expect(find.textContaining('rm -rf /tmp/x'), findsWidgets);
    await tester.tap(find.text('Cancel').last);
    await settle(tester);
    expect(handler.runs, isEmpty, reason: 'declining runs nothing');
    expect(await tester.runAsync(() => env.jobs.watchRecent().first), hasLength(3), reason: 'no job was stored');
    await finish(tester, env);
  });

  group('commands from the app', () {
    Future<TestEnv> pumpWith(
      WidgetTester tester,
      JobHandler handler, {
      required String location,
      Future<void> Function(TestEnv env)? before,
    }) => pumpApp(
      tester,
      data: true,
      location: location,
      before: before,
      overrides: [
        jobEngineProvider.overrideWith((ref) {
          final engine = JobEngine(repository: ref.watch(jobRepositoryProvider), handlers: [handler]);
          ref.onDispose(engine.dispose);
          return engine;
        }),
      ],
    );

    Future<void> setPolicy(TestEnv env, String id, ExecutionPolicy policy) async {
      final p = (await env.connections.getById(id))!;
      await env.connections.upsert(p.copyWith(executionPolicy: policy));
    }

    /// Opens the background run of the first card (rm -rf {{folder}} {{other}})
    /// and picks the server whose label contains [server].
    Future<void> runRmOn(WidgetTester tester, String server) async {
      await tester.tap(find.bySemanticsLabel('Run in the background on a server…').first);
      await settle(tester);
      await tester.enterText(
        find.descendant(of: find.byType(AppDialog), matching: find.byType(TextField)).first,
        '/tmp/x',
      );
      await tester.tap(find.text('Continue'));
      await settle(tester);
      // What the command can do is shown before any server is chosen.
      expect(find.textContaining(RegExp('^Destructive: ')), findsOneWidget);
      await tester.tap(find.text('Choose a server…'));
      await settle(tester);
      await tester.tap(find.textContaining(server).last);
      await settle(tester);
    }

    testApp('a server that allows only read-only commands refuses a destructive one', (tester) async {
      final handler = _FakeCommandJob();
      final env = await pumpWith(
        tester,
        handler,
        location: '/snippets',
        before: (env) => setPolicy(env, 'c0', ExecutionPolicy.readOnly),
      );
      await runRmOn(tester, 'A very long connection name');
      expect(find.textContaining('· read-only'), findsWidgets, reason: 'the server list shows the policy');
      expect(find.text('Not allowed on this server.'), findsOneWidget);
      expect(find.textContaining('allows only read-only commands from the app'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Approve and run'), findsNothing, reason: 'approval cannot help');
      final run = find.widgetWithText(PrimaryButton, 'Run').last;
      expect(tester.widget<PrimaryButton>(run).onPressed, isNull);
      expectNoOverflow(tester);

      await tester.tap(find.text('Cancel').last);
      await settle(tester);
      expect(handler.runs, isEmpty);
      expect(await tester.runAsync(() => env.jobs.watchRecent().first), hasLength(3), reason: 'no job was stored');
      await finish(tester, env);
    });

    testApp('an approved command is started with that approval', (tester) async {
      final handler = _FakeCommandJob();
      final env = await pumpWith(tester, handler, location: '/snippets');
      await runRmOn(tester, 'A very long connection name');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Approve and run'));
      await settle(tester);
      await tester.tap(find.widgetWithText(DestructiveButton, 'Run'));
      await settle(tester);

      expect(handler.runs, hasLength(1));
      final job = handler.runs.single;
      expect((job.connectionId, job.params['command'], job.params['approved']), ('c0', 'rm -rf /tmp/x ', true));
      await finish(tester, env);
    });

    testApp('a read-only command runs without approval', (tester) async {
      final handler = _FakeCommandJob();
      final env = await pumpWith(
        tester,
        handler,
        location: '/snippets',
        before: (env) => setPolicy(env, 'c1', ExecutionPolicy.readOnly),
      );
      // The second card, "Disk usage": df -h {{path:/}}
      await tester.tap(find.bySemanticsLabel('Run in the background on a server…').last);
      await settle(tester);
      await tester.tap(find.text('Continue'));
      await settle(tester);
      await tester.tap(find.text('Choose a server…'));
      await settle(tester);
      await tester.tap(find.textContaining('server-1 (deploy@host-1.example.com)').last);
      await settle(tester);
      expect(find.textContaining(RegExp('^Read-only')), findsOneWidget);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Run').last);
      await settle(tester);

      expect(handler.runs, hasLength(1));
      expect(handler.runs.single.params.containsKey('approved'), isFalse);
      await finish(tester, env);
    });

    testApp('"Run again" asks the policy afresh: a server now off runs nothing', (tester) async {
      final handler = _FakeCommandJob();
      final env = await pumpWith(
        tester,
        handler,
        location: '/jobs?id=job-failed',
        before: (env) => setPolicy(env, 'c1', ExecutionPolicy.off),
      );
      await tester.tap(find.text('Run again'));
      await settle(tester);
      expect(find.textContaining('Commands from the app are off for server-1'), findsOneWidget);
      expect(handler.runs, isEmpty);
      expect((await tester.runAsync(() => env.jobs.get('job-failed')))!.state, JobState.failed);
      await finish(tester, env);
    });

    testApp('"Run again" of a command that changes the system asks for this run', (tester) async {
      final handler = _FakeCommandJob();
      final at = DateTime(2026, 1, 2);
      final env = await pumpWith(
        tester,
        handler,
        location: '/jobs?id=job-restart',
        before: (env) => env.jobs.upsert(
          JobRecord(
            id: 'job-restart',
            kind: RunCommandJob.id,
            title: 'Restart nginx on server-1',
            state: JobState.failed,
            executionMode: JobExecutionMode.sshSession,
            connectionId: 'c1',
            // Approved when it first ran: that approval is not carried over.
            params: RunCommandJob.params(command: 'systemctl restart nginx', approved: true),
            attempts: 1,
            errorMessage: 'The command exited with status 1.',
            createdAt: at,
            updatedAt: at,
            startedAt: at,
            finishedAt: at,
          ),
        ),
      );
      await tester.tap(find.text('Run again'));
      await settle(tester);
      expect(find.text('Run this command again?'), findsOneWidget);
      expect(find.textContaining('server-1 asks before commands that may change the system.'), findsOneWidget);
      expect(find.textContaining('Changes the system'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await settle(tester);
      expect(handler.runs, isEmpty, reason: 'declining runs nothing');

      await tester.tap(find.text('Run again'));
      await settle(tester);
      await tester.tap(find.text('Approve and run'));
      await settle(tester);
      expect(handler.runs, hasLength(1));
      expect(handler.runs.single.params['approved'], isTrue);
      await finish(tester, env);
    });
  });

  testApp('closing the app stops running jobs and records them as interrupted', (tester) async {
    final handler = _BlockingJob();
    final env = await pumpApp(
      tester,
      data: true,
      overrides: [
        jobEngineProvider.overrideWith((ref) {
          final engine = JobEngine(repository: ref.watch(jobRepositoryProvider), handlers: [handler]);
          ref.onDispose(engine.dispose);
          return engine;
        }),
      ],
    );
    final engine = ProviderScope.containerOf(rootNavigatorKey.currentContext!).read(jobEngineProvider);
    String? id;
    unawaited(
      engine
          .submit(kind: RunCommandJob.id, title: 'Long command', mode: JobExecutionMode.sshSession, connectionId: 'c1')
          .then((v) => id = v),
    );
    await settle(tester);
    expect(handler.started, isTrue);

    AppExitResponse? response;
    unawaited(tester.binding.handleRequestAppExit().then((r) => response = r));
    for (var i = 0; i < 50 && response == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(response, AppExitResponse.exit, reason: 'closing is never refused');
    final job = await tester.runAsync(() => env.jobs.get(id!));
    expect(job!.state, JobState.interrupted);
    await finish(tester, env);
  });
}
