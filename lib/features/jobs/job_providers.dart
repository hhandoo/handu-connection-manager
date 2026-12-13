import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import '../../app/providers.dart';
import '../../core/logging/app_logger.dart';
import '../../domain/entities/job.dart';
import '../remote/remote_providers.dart';
import 'job_engine.dart';
import 'run_command_job.dart';

final _log = Logger('jobs');

/// The background job engine. Created by the app shell at start-up, which
/// marks jobs left running by an earlier session as interrupted.
final jobEngineProvider = Provider<JobEngine>((ref) {
  final engine = JobEngine(
    repository: ref.watch(jobRepositoryProvider),
    activity: ref.watch(activityRecorderProvider),
    handlers: [
      RunCommandJob(connections: ref.watch(connectionRepositoryProvider), access: ref.watch(remoteAccessProvider)),
    ],
  );
  engine.recover().catchError((Object e) {
    _log.warn('Could not check for interrupted jobs', error: e);
    return 0;
  });
  ref.onDispose(() => unawaited(engine.dispose()));
  return engine;
});

final recentJobsProvider = StreamProvider.autoDispose<List<JobRecord>>(
  (ref) => ref.watch(jobRepositoryProvider).watchRecent(),
);

final jobProvider = StreamProvider.autoDispose.family<JobRecord?, String>(
  (ref, id) => ref.watch(jobRepositoryProvider).watch(id),
);

final jobLogProvider = StreamProvider.autoDispose.family<List<JobLogEntry>, String>(
  (ref, id) => ref.watch(jobRepositoryProvider).watchLog(id),
);

/// Changes when jobs start, finish or are queued in this session.
final jobEngineChangesProvider = StreamProvider<void>((ref) => ref.watch(jobEngineProvider).changes);

/// Jobs running or waiting in this session, for the sidebar.
final activeJobCountProvider = Provider<int>((ref) {
  ref.watch(jobEngineChangesProvider);
  return ref.watch(jobEngineProvider).activeCount;
});
