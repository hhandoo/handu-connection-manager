import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/features/updates/update_providers.dart';

import 'package:handu_connection_manager/features/updates/update_service.dart';

import 'fake_releases.dart';

import 'package:handu_connection_manager/app/app.dart';
import 'package:handu_connection_manager/app/providers.dart';
import 'package:handu_connection_manager/app/router.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/jobs/run_command_job.dart';
import 'package:handu_connection_manager/features/ssh/ui/dialog_ssh_interaction.dart';
import 'package:handu_connection_manager/features/terminal/workspace_controller.dart';

import 'test_env.dart';

final at = DateTime(2026, 1, 2);

/// One of everything, and enough connections to scroll.
Future<void> seed(TestEnv env) async {
  await env.groups.upsert(const ConnectionGroup(id: 'g', name: 'Production'));
  final cred = await env.vault.savePassword(label: 'Deploy password', username: 'deploy', password: 'S3cret-Passw0rd');
  await env.vault.savePassword(
    label: 'A very long password name that must not push its row off the screen',
    username: 'a-very-long-user-name.with-a-domain@corp.example.com',
    password: 'S3cret-Passw0rd',
  );
  await env.keys.upsert(
    SshKeyMetadata(
      id: 'key',
      label: 'A very long key name that must not push its row off the screen',
      algorithm: 'ecdsa-sha2-nistp256',
      publicKey: 'ecdsa-sha2-nistp256 AAAA',
      fingerprint: 'SHA256:ohD8VZEXGWo6Ez8GSEJQ9WpafgLFsOfLOtGGQCQo6Og',
      encrypted: true,
      privateKeyRef: 'key-ref',
      createdAt: at,
      updatedAt: at,
    ),
  );
  for (var i = 0; i < 30; i++) {
    await env.connections.upsert(
      ConnectionProfile(
        id: 'c$i',
        name: i == 0
            ? 'A very long connection name that must be ellipsised instead of overflowing its row'
            : 'server-$i',
        host: 'host-$i.example.com',
        username: 'deploy',
        groupId: i.isEven ? 'g' : null,
        credentialId: cred.id,
        tags: i == 1
            ? const ['a-long-tag-name-that-comes-first', 'another-long-tag-name', 'long-tag-name-number-three']
            : const ['web', 'eu', 'long-tag-name-number-three'],
        favorite: i < 3,
        environment: EnvironmentTag.values[i % EnvironmentTag.values.length],
        createdAt: at,
        updatedAt: at,
        lastConnectedAt: at,
      ),
    );
  }
  await env.history.add(
    SessionHistoryEntry(
      id: 'h',
      connectionId: 'c1',
      host: 'host-1',
      port: 22,
      username: 'u',
      startedAt: at,
      outcome: SessionOutcome.failed,
      errorMessage: 'Timed out',
    ),
  );
  await env.forwards.upsert(
    PortForwardRule(
      id: 'f',
      connectionId: 'c1',
      type: ForwardType.local,
      bindPort: 8080,
      targetHost: 'db.internal',
      targetPort: 5432,
      createdAt: at,
    ),
  );
  await env.snippets.upsert(
    CommandSnippet(
      id: 's',
      name: 'Disk usage',
      command: 'df -h {{path:/}}',
      folder: 'Ops',
      createdAt: at,
      updatedAt: at,
    ),
  );
  await env.snippets.upsert(
    CommandSnippet(
      id: 's2',
      name: 'A very long snippet name that must not push its row off the screen',
      command: 'rm -rf {{folder}} {{other}}',
      folder: 'Ops',
      tags: const ['a-long-tag-name-that-comes-first', 'another-long-tag-name', 'long-tag-name-number-three'],
      createdAt: at,
      updatedAt: at,
    ),
  );
  await env.knownHosts.add(
    KnownHost(
      id: 'k2',
      hostPattern: 'a-very-long-host-name.with.many.parts.internal.example.com',
      keyType: 'ecdsa-sha2-nistp256',
      fingerprint: 'SHA256:ohD8VZEXGWo6Ez8GSEJQ9WpafgLFsOfLOtGGQCQo6Og',
      source: KnownHostSource.imported,
      revoked: true,
      createdAt: at,
    ),
  );
  await env.knownHosts.add(
    KnownHost(
      id: 'k',
      hostPattern: 'host-1.example.com',
      keyType: 'ssh-ed25519',
      fingerprint: 'SHA256:AAAA',
      createdAt: at,
    ),
  );
  await seedJobsAndActivity(env);
  await seedEndpoints(env);
}

/// An HTTPS endpoint with a trusted certificate and long text, and a plain
/// HTTP one.
Future<void> seedEndpoints(TestEnv env) async {
  await env.endpoints.upsert(
    Endpoint(
      id: 'ep-long',
      name: 'A very long endpoint name for the monitoring dashboard of the production cluster',
      protocol: 'https',
      host: 'a-very-long-host-name.with.many.parts.internal.example.com',
      port: 8443,
      options: HttpEndpointOptions(
        path: '/a/very/long/path/to/the/health/endpoint/that/goes/on?and=on',
        pinnedCertificate: 'ab' * 32,
      ).toJson(),
      description: 'Notes about this endpoint that are long enough to wrap over more than one line on a phone. ' * 3,
      createdAt: at,
      updatedAt: at,
    ),
  );
  await env.endpoints.upsert(
    Endpoint(
      id: 'ep-router',
      name: 'Router',
      protocol: 'http',
      host: '192.168.1.1',
      options: const HttpEndpointOptions().toJson(),
      createdAt: at,
      updatedAt: at,
    ),
  );
}

/// Finished, failed and waiting jobs with logs, and activity events with
/// long text.
Future<void> seedJobsAndActivity(TestEnv env) async {
  JobRecord job(String id, JobState state, String title, {String? error}) => JobRecord(
    id: id,
    kind: RunCommandJob.id,
    title: title,
    state: state,
    executionMode: JobExecutionMode.sshSession,
    connectionId: 'c1',
    params: RunCommandJob.params(command: 'df -h /srv/a/very/long/path/that/goes/on/and/on/for/a/while/longer'),
    attempts: state == JobState.queued ? 0 : 1,
    errorMessage: error,
    result: state == JobState.completed ? const {'exitCode': 0, 'durationMs': 1234} : null,
    createdAt: at,
    updatedAt: at,
    startedAt: state == JobState.queued ? null : at,
    finishedAt: state.isFinished ? at.add(const Duration(seconds: 2)) : null,
  );
  await env.jobs.upsert(job('job-done', JobState.completed, 'Disk usage on server-1'));
  await env.jobs.upsert(
    job(
      'job-failed',
      JobState.failed,
      'A very long job title that must not push the state of the job off the screen of a phone',
      error: 'The command exited with status 1. df: /srv/a/very/long/path: No such file or directory',
    ),
  );
  await env.jobs.upsert(job('job-waiting', JobState.queued, 'Rotate logs on server-1'));
  await env.jobs.appendLogs('job-done', [
    (level: JobLogLevel.info, message: r'$ df -h /', at: at),
    (level: JobLogLevel.output, message: 'Filesystem      Size  Used Avail Use% Mounted on', at: at),
    (level: JobLogLevel.output, message: '/dev/sda1        40G   12G   26G  32% /', at: at),
    (level: JobLogLevel.warning, message: 'a-very-long-warning-line-without-any-spaces-' * 6, at: at),
    (level: JobLogLevel.info, message: 'Completed.', at: at),
  ]);
  // Recent, so the Activity page's default range shows them.
  final now = DateTime.now();
  for (final (i, outcome) in ActivityOutcome.values.indexed) {
    await env.activity.add(
      ActivityEvent(
        at: now.subtract(Duration(minutes: i)),
        category: ActivityCategory.values[i],
        action: 'connect_failed',
        outcome: outcome,
        summary:
            'Could not connect to A very long connection name that must be ellipsised instead of overflowing its '
            'row: the connection timed out after 10 seconds while waiting for the server to answer',
        connectionId: 'c$i',
        target: 'a-very-long-user-name.with-a-domain@a-very-long-host-name.with.many.parts.internal.example.com',
        details: const {'kind': 'timeout'},
        duration: const Duration(seconds: 10),
        jobId: i == 0 ? 'job-failed' : null,
      ),
    );
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<TestEnv> pumpApp(
  WidgetTester tester, {
  bool data = false,
  Size size = const Size(1360, 860),
  double pixelRatio = 1,
  String location = '/dashboard',
  AppSettings settings = const AppSettings(),
  Future<void> Function(TestEnv env)? before,
  List<Override> overrides = const [],
  ReleaseSource releases = const NoReleases(),
}) async {
  tester.view.physicalSize = size * pixelRatio;
  tester.view.devicePixelRatio = pixelRatio;
  addTearDown(tester.view.reset);
  // Windows and macOS measure the same text slightly wider than Linux. A small
  // margin finds rows that only just fit on any of them.
  tester.platformDispatcher.textScaleFactorTestValue = 1.05;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final env = TestEnv();
  await tester.runAsync(() async {
    if (data) await seed(env);
    await before?.call(env);
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(env.db),
        secretStoreProvider.overrideWithValue(env.secrets),
        initialSettingsProvider.overrideWithValue(settings),
        sshInteractionProvider.overrideWithValue(DialogSshInteraction(rootNavigatorKey)),
        startupInfoProvider.overrideWithValue(const StartupInfo(databasePath: '/tmp/x.sqlite', version: '1.0.0')),
        // Tests never reach GitHub.
        releaseSourceProvider.overrideWithValue(releases),
        ...overrides,
      ],
      child: HanduConnectionManagerApp(initialLocation: location),
    ),
  );
  await settle(tester);
  return env;
}

Future<void> finish(WidgetTester tester, TestEnv env) async {
  await tester.pumpWidget(const SizedBox.shrink());
  // Outlasts the longest toast (an error stays for 7 seconds).
  await tester.pump(const Duration(seconds: 8));
  await tester.runAsync(env.dispose);
}

/// Fails when a row or column is wider or taller than its space.
///
/// shadcn_flutter replaces Flutter's Row and Column with its own, which draw
/// outside their bounds without reporting an error.
void expectNoOverflow(WidgetTester tester, {String? reason}) {
  final problems = <String>{};
  void visit(RenderObject node) {
    if (node is RenderOffstage && node.offstage) return;
    if (node is RenderBox && node.hasSize && node.runtimeType.toString().contains('Flex')) {
      node.visitChildren((child) {
        if (child is! RenderBox || !child.hasSize) return;
        final offset = (child.parentData! as BoxParentData).offset;
        final dx = offset.dx + child.size.width - node.size.width;
        final dy = offset.dy + child.size.height - node.size.height;
        if (dx > 0.5 || dy > 0.5 || offset.dx < -0.5 || offset.dy < -0.5) {
          problems.add(
            '${dx.toStringAsFixed(1)} px right, ${dy.toStringAsFixed(1)} px down, starts at '
            '(${offset.dx.toStringAsFixed(1)}, ${offset.dy.toStringAsFixed(1)}): '
            '${node.debugCreator.toString().split(' ← ').take(6).join(' ← ')}',
          );
        }
      });
    }
    node.visitChildren(visit);
  }

  visit(tester.binding.rootElement!.renderObject!);
  expect(problems, isEmpty, reason: reason);
}
