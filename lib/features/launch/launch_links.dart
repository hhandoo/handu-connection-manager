import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/capabilities.dart';
import '../../domain/entities/entities.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../settings/app_lock.dart';
import '../terminal/workspace_controller.dart';
import 'launch_request.dart';

final _log = Logger('launch');

/// The program's command-line arguments, set by bootstrap.
final launchArgumentsProvider = Provider<List<String>>((ref) => const []);

/// The record a request names, once found.
sealed class LaunchTarget {
  const LaunchTarget();
  String get title;
  String get address;
}

class SshLaunchTarget extends LaunchTarget {
  const SshLaunchTarget(this.profile);
  final ConnectionProfile profile;
  @override
  String get title => profile.name;
  @override
  String get address => profile.displayAddress;
}

class SftpLaunchTarget extends LaunchTarget {
  const SftpLaunchTarget(this.profile);
  final SftpProfile profile;
  @override
  String get title => profile.name;
  @override
  String get address => profile.address;
}

/// Finds the saved record a request names. Throws a [LaunchRefusal] with a
/// reason the user can read when there is none, or more than one.
Future<LaunchTarget> resolveLaunch(
  LaunchRequest r, {
  required Future<List<ConnectionProfile>> Function() connections,
  required Future<List<SftpProfile>> Function() sftp,
}) async {
  if (r.kind == LaunchKind.sftp) {
    final hit = (await sftp()).where((p) => p.id.toLowerCase() == r.id);
    if (hit.isEmpty) throw const LaunchRefusal('No saved SFTP connection has that id.');
    return SftpLaunchTarget(hit.first);
  }
  final all = await connections();
  if (r.id case final id?) {
    final hit = all.where((p) => p.id.toLowerCase() == id);
    if (hit.isEmpty) throw const LaunchRefusal('No saved SSH connection has that id.');
    return SshLaunchTarget(hit.first);
  }
  final name = r.name!.toLowerCase();
  final hits = all.where((p) => p.name.trim().toLowerCase() == name).toList();
  if (hits.isEmpty) throw LaunchRefusal('No saved SSH connection is named "${r.name}".');
  if (hits.length > 1) {
    throw LaunchRefusal('${hits.length} saved connections are named "${r.name}". Open one by its id instead.');
  }
  return SshLaunchTarget(hits.single);
}

class LaunchRefusal implements Exception {
  const LaunchRefusal(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The command line that opens [id], for "Copy command line".
String launchCommandLine(String id, {LaunchKind kind = LaunchKind.ssh, String? executable, HostOs? os}) {
  final exe = executable ?? Platform.resolvedExecutable;
  final flag = kind == LaunchKind.sftp ? '--open-sftp' : '--open';
  final windows = (os ?? HostOs.current) == HostOs.windows;
  final quoted = windows ? '"$exe"' : "'${exe.replaceAll("'", r"'\''")}'";
  return '$quoted $flag $id';
}

/// Opens saved connections named by `--open` arguments, after the app lock
/// and only once the user confirms. A request that names nothing saved, or
/// arrives while its kind of link is turned off in Settings → Integrations,
/// is refused with a message; nothing else happens.
class LaunchLinkListener extends ConsumerStatefulWidget {
  const LaunchLinkListener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<LaunchLinkListener> createState() => _LaunchLinkListenerState();
}

class _LaunchLinkListenerState extends ConsumerState<LaunchLinkListener> {
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    final initial = LaunchRequestParser.fromArguments(ref.read(launchArgumentsProvider));
    if (initial != null) WidgetsBinding.instance.addPostFrameCallback((_) => _enqueue(initial));
  }

  void _enqueue(LaunchParse parse) {
    // One at a time: a second request waits for the first dialog.
    _queue = _queue.then((_) => _handle(parse)).catchError((Object e) => _log.warn('Launch request failed', error: e));
  }

  Future<void> _unlocked() async {
    if (!ref.read(appLockProvider).locked) return;
    final done = Completer<void>();
    final sub = ref.listenManual(appLockProvider.select((s) => s.locked), (_, locked) {
      if (!locked && !done.isCompleted) done.complete();
    });
    await done.future;
    sub.close();
  }

  BuildContext? get _context => rootNavigatorKey.currentContext;

  Future<void> _handle(LaunchParse parse) async {
    // The app lock comes first, before anything about the request shows.
    await _unlocked();
    if (!mounted) return;
    final settings = ref.read(settingsProvider);
    final request = parse.request;
    if (request == null) {
      _log.event('Launch request refused', {'reason': 'malformed'});
      _refuse('The launch request was not opened: ${parse.error}');
      return;
    }
    final allowed = switch (request.source) {
      LaunchSource.commandLine => settings.launchLinksCommandLine,
      LaunchSource.url => settings.launchLinksUrls,
    };
    if (!allowed) {
      _log.event('Launch request refused', {'reason': 'off', 'source': request.source.name});
      _refuse(
        request.source == LaunchSource.url
            ? 'A handulink:// link was ignored: links are turned off in Settings, under Integrations.'
            : 'The --open option was ignored: it is turned off in Settings, under Integrations.',
      );
      return;
    }
    final LaunchTarget target;
    try {
      target = await resolveLaunch(
        request,
        connections: ref.read(connectionRepositoryProvider).getAll,
        sftp: ref.read(sftpProfileRepositoryProvider).getAll,
      );
    } on LaunchRefusal catch (e) {
      _log.event('Launch request refused', {'reason': 'not found'});
      _refuse(e.message);
      return;
    }
    // Where it really goes: a user, port or jump host its group gives it.
    var address = target.address;
    if (target case SshLaunchTarget(:final profile)) {
      try {
        address = (await ref.read(targetResolverProvider).effectiveProfile(profile, settings)).displayAddress;
      } on Object catch (e) {
        _log.warn('Could not apply group settings for the launch dialog', error: e.runtimeType.toString());
      }
    }
    if (!mounted) return;
    final context = _context;
    if (context == null || !context.mounted) return;
    final from = request.source == LaunchSource.url ? 'A handulink:// link' : 'The command line';
    final ok = await confirmDialog(
      context,
      title: 'Open "${target.title}"?',
      message:
          '$from asks to open this saved ${target is SftpLaunchTarget ? 'SFTP ' : ''}connection '
          '($address). Open it only if you started this yourself.',
      confirmLabel: 'Open',
    );
    if (!mounted) return;
    final activity = ref.read(activityRecorderProvider);
    if (!ok) {
      _log.event('Launch request declined', {'source': request.source.name});
      return;
    }
    final ctx = _context;
    if (ctx == null || !ctx.mounted) return;
    switch (target) {
      case SshLaunchTarget(:final profile):
        GoRouter.of(ctx).go('/terminal');
        await guarded(ctx, () => ref.read(workspaceProvider.notifier).openProfile(profile));
        await activity.record(
          ActivityCategory.connection,
          'launch_link',
          outcome: ActivityOutcome.info,
          summary:
              'Opened "${profile.name}" from ${request.source == LaunchSource.url ? 'a link' : 'the command line'}',
          connectionId: profile.id,
          target: address,
        );
      case SftpLaunchTarget(:final profile):
        GoRouter.of(ctx).go('/sftp?server=${profile.id}');
        await activity.record(
          ActivityCategory.connection,
          'launch_link',
          outcome: ActivityOutcome.info,
          summary:
              'Opened the SFTP connection "${profile.name}" from '
              '${request.source == LaunchSource.url ? 'a link' : 'the command line'}',
          target: target.address,
        );
    }
  }

  void _refuse(String message) {
    final context = _context;
    if (context != null && context.mounted) showInfo(context, message);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
