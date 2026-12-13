import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/protocols/check_result.dart';
import '../endpoints/endpoint_service.dart';
import 'connection_check.dart';
import 'http_check.dart';

final httpCheckProvider = Provider<HttpCheck>((ref) => HttpCheck());

final endpointServiceProvider = Provider<EndpointService>(
  (ref) => EndpointService(
    repository: ref.watch(endpointRepositoryProvider),
    http: ref.watch(httpCheckProvider),
    activity: ref.watch(activityRecorderProvider),
  ),
);

final connectionCheckerProvider = Provider<ConnectionChecker>(
  (ref) => ConnectionChecker(
    resolveTarget: (profile) => ref.read(targetResolverProvider).resolve(profile, ref.read(settingsProvider)),
    activity: ref.watch(activityRecorderProvider),
  ),
);

/// The latest check of each endpoint and connection while the app runs,
/// keyed by [CheckKey]. Checks run only when the user asks; nothing is
/// checked in the background.
class CheckResults extends Notifier<Map<String, CheckResult>> {
  @override
  Map<String, CheckResult> build() => const {};

  void put(String key, CheckResult result) => state = {...state, key: result};

  void remove(String key) => state = {...state}..remove(key);
}

final checkResultsProvider = NotifierProvider<CheckResults, Map<String, CheckResult>>(CheckResults.new);

/// Keys of the checks that are running.
class RunningChecks extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void start(String key) => state = {...state, key};

  void stop(String key) => state = {...state}..remove(key);
}

final runningChecksProvider = NotifierProvider<RunningChecks, Set<String>>(RunningChecks.new);

abstract final class CheckKey {
  static String endpoint(String id) => 'endpoint:$id';
  static String connection(String id) => 'connection:$id';
}
