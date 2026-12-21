import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/security/redaction.dart';
import '../../../core/security/shell.dart';
import '../../../core/utilities/cancellation.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/services/execution_gate.dart';
import '../../activity/activity_recorder.dart';
import '../../remote/command_runner.dart';

final _log = Logger('snippets.multi_run');

/// A command runner held for one target, released when its run ends.
class MultiRunLink {
  MultiRunLink(this.runner, this.release);
  final CommandRunner runner;
  final Future<void> Function() release;
}

enum MultiRunStatus {
  /// Waiting for a free slot.
  pending('Waiting'),
  running('Running'),
  succeeded('Succeeded'),

  /// Ran and exited with a non-zero status, or could not be run.
  failed('Failed'),

  /// The server's policy does not let the command run.
  refused('Refused'),
  cancelled('Stopped');

  const MultiRunStatus(this.label);
  final String label;

  bool get finished => this != pending && this != running;
}

/// One server in a run on several.
class MultiRunTarget {
  MultiRunTarget(this.profile, this.command);

  final ConnectionProfile profile;

  /// The command for this server, its `{{@host}}`, `{{@user}}` and
  /// `{{@name}}` filled in.
  final String command;

  MultiRunStatus status = MultiRunStatus.pending;
  int? exitCode;
  String? exitSignal;

  /// Output (stdout then stderr), held in memory only and capped.
  String output = '';
  bool truncated = false;

  /// Why it failed, was refused or stopped, for the user.
  String? message;
  Duration? duration;

  void _reset() {
    status = MultiRunStatus.pending;
    exitCode = null;
    exitSignal = null;
    output = '';
    truncated = false;
    message = null;
    duration = null;
  }
}

/// What the policy concluded for one server before the run, shown in the
/// confirmation dialog.
class MultiRunCheck {
  const MultiRunCheck(this.profile, this.command, this.decision);
  final ConnectionProfile profile;
  final String command;
  final ExecutionDecision decision;

  bool get refused => decision is ExecutionRefused;
  bool get needsApproval => decision is ExecutionNeedsApproval;
  String? get refusal => switch (decision) {
    ExecutionRefused(:final reason) => reason,
    _ => null,
  };
}

/// Runs one command on several saved servers and collects each one's
/// output, a few at a time.
///
/// * Each server's [ExecutionPolicy] is applied twice: by [check], for the
///   confirmation dialog, and again just before the command is sent, with
///   the policy as saved at that moment. The second check cannot ask
///   anyone: the approval is the one given in the dialog.
/// * `{{@host}}`, `{{@user}}` and `{{@name}}` are replaced per server by its
///   values, shell-quoted.
/// * Output is capped per server and held in memory only; [clearOutput]
///   drops it (the results close, or the app locks).
/// * Each finished server is recorded in the activity log with the command
///   (redacted), its exit status and how long it took; never its output.
class MultiRunService extends ChangeNotifier {
  MultiRunService({
    required this.snippetName,
    required this.template,
    required this.profiles,
    required this.connect,
    required this.loadProfile,
    this.activity,
    this.elevation = Elevation.none,
    this.concurrency = defaultConcurrency,
    this.timeout = const Duration(minutes: 5),
    this.maxOutputBytes = defaultMaxOutputBytes,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    targets = [for (final p in profiles) MultiRunTarget(p, renderFor(template, p))];
  }

  static const defaultConcurrency = 4;
  static const defaultMaxOutputBytes = 1 << 20;

  /// The most servers one run takes.
  static const maxTargets = 200;

  /// From this many servers on, a destructive command needs the number of
  /// servers typed to confirm.
  static const typedConfirmationFrom = 3;

  final String snippetName;

  /// The command with the user's placeholders filled in; the per-server
  /// ones are left for [renderFor].
  final String template;
  final List<ConnectionProfile> profiles;
  final Future<MultiRunLink> Function(ConnectionProfile profile) connect;

  /// The server as saved now (its policy may have changed), or null when it
  /// was deleted.
  final Future<ConnectionProfile?> Function(String id) loadProfile;
  final ActivityRecorder? activity;
  final Elevation elevation;
  final int concurrency;
  final Duration timeout;
  final int maxOutputBytes;
  final DateTime Function() _clock;

  late final List<MultiRunTarget> targets;

  CancellationToken? _cancel;
  bool _running = false;
  bool _disposed = false;

  bool get running => _running;

  static final _perServer = RegExp(r'\{\{\s*@(host|user|name)\s*\}\}');

  /// Whether [command] uses `{{@host}}`, `{{@user}}` or `{{@name}}`.
  static bool hasPerServerValues(String command) => _perServer.hasMatch(command);

  /// [template] with the per-server values of [p], each shell-quoted.
  static String renderFor(String template, ConnectionProfile p) => template.replaceAllMapped(
    _perServer,
    (m) => shellQuote(switch (m.group(1)) {
      'host' => p.host,
      'user' => p.username,
      _ => p.name,
    }),
  );

  /// Servers the dialog said would not run: they stay out of the run even
  /// if their policy is loosened meanwhile.
  final _refusedAtCheck = <String>{};

  /// The policy's decision for each server, for the confirmation dialog.
  List<MultiRunCheck> check() {
    final checks = [
      for (final t in targets)
        MultiRunCheck(
          t.profile,
          t.command,
          ExecutionGate.decide(policy: t.profile.executionPolicy, command: t.command, server: t.profile.name),
        ),
    ];
    _refusedAtCheck
      ..clear()
      ..addAll([
        for (final c in checks)
          if (c.refused) c.profile.id,
      ]);
    return checks;
  }

  /// "6 succeeded, 1 failed, 1 refused".
  String get summary {
    final counts = <MultiRunStatus, int>{};
    for (final t in targets) {
      counts[t.status] = (counts[t.status] ?? 0) + 1;
    }
    final parts = [
      for (final s in MultiRunStatus.values)
        if ((counts[s] ?? 0) > 0) '${counts[s]} ${s.label.toLowerCase()}',
    ];
    return parts.join(', ');
  }

  /// Runs the command on every server whose policy allows it. [approved]
  /// is the user's approval from the confirmation dialog, which lets
  /// commands run on servers set to "Ask before changes".
  Future<void> start({required bool approved}) => _run(targets, approved: approved);

  /// Runs again on the servers that failed or were stopped.
  Future<void> rerunFailed({required bool approved}) => _run([
    for (final t in targets)
      if (t.status == MultiRunStatus.failed || t.status == MultiRunStatus.cancelled) t,
  ], approved: approved);

  /// Stops every running command and skips the ones still waiting.
  void stopAll() {
    _cancel?.cancel();
  }

  /// Drops every server's output from memory.
  void clearOutput() {
    for (final t in targets) {
      t.output = '';
    }
    _notify();
  }

  Future<void> _run(List<MultiRunTarget> list, {required bool approved}) async {
    if (_running || list.isEmpty) return;
    _running = true;
    final cancel = _cancel = CancellationToken();
    for (final t in list) {
      t._reset();
    }
    _notify();
    final queue = List.of(list);
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final t = queue.removeAt(0);
        if (cancel.isCancelled) {
          t
            ..status = MultiRunStatus.cancelled
            ..message = 'Stopped before it started.';
          _notify();
          continue;
        }
        await _runOne(t, cancel, approved: approved);
      }
    }

    try {
      await Future.wait([for (var i = 0; i < concurrency.clamp(1, 8); i++) worker()]);
    } finally {
      _running = false;
      if (identical(_cancel, cancel)) _cancel = null;
      _notify();
    }
  }

  Future<void> _runOne(MultiRunTarget t, CancellationToken cancel, {required bool approved}) async {
    final started = _clock();
    if (_refusedAtCheck.contains(t.profile.id)) {
      t
        ..status = MultiRunStatus.refused
        ..message = switch (ExecutionGate.decide(
          policy: t.profile.executionPolicy,
          command: t.command,
          server: t.profile.name,
        )) {
          ExecutionRefused(:final reason) => reason,
          _ => 'Refused when the run was confirmed.',
        };
      await _finish(t, started);
      return;
    }
    // The second check, with the policy as saved now.
    final current = await loadProfile(t.profile.id);
    if (current == null) {
      t
        ..status = MultiRunStatus.refused
        ..message = '${t.profile.name} is no longer saved.';
      await _finish(t, started);
      return;
    }
    final decision = ExecutionGate.decide(
      policy: current.executionPolicy,
      command: t.command,
      server: current.name,
      approved: approved,
    );
    switch (decision) {
      case ExecutionRefused(:final reason):
        t
          ..status = MultiRunStatus.refused
          ..message = reason;
        await _finish(t, started);
        return;
      case ExecutionNeedsApproval():
        t
          ..status = MultiRunStatus.refused
          ..message = '${current.name} asks for approval before changes, and none was given.';
        await _finish(t, started);
        return;
      case ExecutionAllowed():
        break;
    }
    t.status = MultiRunStatus.running;
    _notify();
    MultiRunLink? link;
    try {
      link = await connect(current);
      cancel.throwIfCancelled();
      final result = await link.runner.run(
        t.command,
        timeout: timeout,
        cancel: cancel,
        elevation: elevation,
        maxOutputBytes: maxOutputBytes,
      );
      t
        ..exitCode = result.exitCode
        ..exitSignal = result.exitSignal
        ..output = _cap([result.stdout, result.stderr].where((s) => s.isNotEmpty).join('\n'))
        ..truncated = t.truncated || result.stdoutTruncated || result.stderrTruncated
        ..status = result.ok ? MultiRunStatus.succeeded : MultiRunStatus.failed
        ..message = result.ok
            ? null
            : result.exitCode != null
            ? 'Exited with status ${result.exitCode}.'
            : 'Stopped${result.exitSignal == null ? '' : ' by SIG${result.exitSignal}'}.';
    } on Object catch (e) {
      final error = AppException.from(e, action: 'Running on ${current.name}');
      t
        ..status = error.kind == FailureKind.cancelled ? MultiRunStatus.cancelled : MultiRunStatus.failed
        ..message = error.kind == FailureKind.cancelled ? 'Stopped.' : error.message;
    } finally {
      if (link != null) {
        try {
          await link.release();
        } on Object catch (e) {
          _log.info('Releasing ${current.name} failed: ${e.runtimeType}');
        }
      }
    }
    await _finish(t, started);
  }

  String _cap(String text) {
    // Characters, not bytes: near enough for a display cap.
    if (text.length <= maxOutputBytes) return text;
    return text.substring(0, maxOutputBytes);
  }

  Future<void> _finish(MultiRunTarget t, DateTime started) async {
    t.duration = _clock().difference(started);
    _notify();
    final a = activity;
    if (a == null) return;
    await a.record(
      ActivityCategory.command,
      'snippet.multiRun',
      outcome: switch (t.status) {
        MultiRunStatus.succeeded => ActivityOutcome.success,
        MultiRunStatus.cancelled => ActivityOutcome.cancelled,
        _ => ActivityOutcome.failure,
      },
      summary: switch (t.status) {
        MultiRunStatus.succeeded => 'Ran "$snippetName" on ${t.profile.name}',
        MultiRunStatus.refused => 'Refused "$snippetName" on ${t.profile.name}',
        MultiRunStatus.cancelled => 'Stopped "$snippetName" on ${t.profile.name}',
        _ => '"$snippetName" failed on ${t.profile.name}',
      },
      connectionId: t.profile.id,
      target: t.profile.displayAddress,
      details: {
        'command': redactKnown(t.command, const []),
        'exitCode': t.exitCode,
        'signal': t.exitSignal,
        'status': t.status.name,
        if (t.status != MultiRunStatus.succeeded) 'reason': t.message,
        if (elevation == Elevation.sudo) 'elevation': 'sudo',
      },
      duration: t.duration,
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel?.cancel();
    for (final t in targets) {
      t.output = '';
    }
    super.dispose();
  }
}
