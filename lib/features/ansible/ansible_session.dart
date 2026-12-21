import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/platform/local_process.dart';
import '../../core/utilities/cancellation.dart';
import 'ansible_plan.dart';
import 'ansible_providers.dart';
import 'ansible_runner.dart';

/// The Ansible page's run: its output and how it ended. Kept while the app
/// runs, so leaving the page neither stops a run nor loses its output.
class AnsibleSessionState {
  const AnsibleSessionState({
    this.running = false,
    this.lines = const [],
    this.dropped = 0,
    this.result,
    this.error,
    this.plan,
    this.options,
  });

  final bool running;

  /// The output, oldest first; at most [AnsibleSession.maxLines].
  final List<ProcessLine> lines;

  /// Lines dropped from the start to stay under the limit.
  final int dropped;
  final AnsibleRunResult? result;
  final AppException? error;
  final AnsiblePlan? plan;
  final AnsibleOptions? options;
}

class AnsibleSession extends Notifier<AnsibleSessionState> {
  static const maxLines = 20000;
  CancellationToken? _cancel;
  Completer<void>? _finished;

  @override
  AnsibleSessionState build() => const AnsibleSessionState();

  bool get running => state.running;

  /// Starts [options] on [plan]. Returns when the run has ended.
  Future<AnsibleRunResult?> start(AnsiblePlan plan, AnsibleOptions options, {required PassphrasePrompt ask}) async {
    if (state.running) return null;
    final cancel = _cancel = CancellationToken();
    final finished = _finished = Completer<void>();
    state = AnsibleSessionState(running: true, plan: plan, options: options);
    final buffer = <ProcessLine>[];
    var dropped = 0;
    var pending = false;
    void flush() {
      pending = false;
      if (!identical(_cancel, cancel)) return;
      state = AnsibleSessionState(
        running: true,
        lines: List.unmodifiable(buffer),
        dropped: dropped,
        plan: plan,
        options: options,
      );
    }

    try {
      final result = await ref
          .read(ansibleRunnerProvider)
          .run(
            plan,
            options,
            askPassphrase: ask,
            cancel: cancel,
            onLine: (line) {
              buffer.add(line);
              if (buffer.length > maxLines) {
                buffer.removeAt(0);
                dropped++;
              }
              // Batches lines: one rebuild per frame or so, not per line.
              if (!pending) {
                pending = true;
                Future<void>.delayed(const Duration(milliseconds: 50), flush);
              }
            },
          );
      state = AnsibleSessionState(
        lines: List.unmodifiable(buffer),
        dropped: dropped,
        result: result,
        error: result.error,
        plan: plan,
        options: options,
      );
      return result;
    } on Object catch (e) {
      state = AnsibleSessionState(
        lines: List.unmodifiable(buffer),
        dropped: dropped,
        error: AppException.from(e),
        plan: plan,
        options: options,
      );
      return null;
    } finally {
      if (identical(_cancel, cancel)) _cancel = null;
      if (identical(_finished, finished)) _finished = null;
      finished.complete();
    }
  }

  /// Stops the run: ansible-playbook and everything it started.
  void stop() => _cancel?.cancel();

  /// Stops the run, if any, and returns once ansible-playbook and the
  /// programs it started are stopped and the run folder (inventory, keys'
  /// public halves, private agent socket) is removed. For the app closing:
  /// a playbook left running would lose its agent halfway through.
  Future<void> shutdown() async {
    final finished = _finished;
    if (finished == null) return;
    stop();
    await finished.future;
  }

  void clear() {
    if (!state.running) state = const AnsibleSessionState();
  }
}

final ansibleSessionProvider = NotifierProvider<AnsibleSession, AnsibleSessionState>(AnsibleSession.new);
