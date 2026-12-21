import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/platform/local_process.dart';
import 'package:handu_link/core/utilities/cancellation.dart';
import 'package:handu_link/features/ansible/ansible_plan.dart';
import 'package:handu_link/features/ansible/ansible_providers.dart';
import 'package:handu_link/features/ansible/ansible_runner.dart';
import 'package:handu_link/features/ansible/ansible_session.dart';

/// Runs until cancelled, then takes a moment to clean up, as the real
/// runner does (kill the process tree, close the agent, remove the folder).
class _WaitingRunner implements AnsibleRunner {
  bool started = false;
  bool cleanedUp = false;

  @override
  Future<AnsibleRunResult> run(
    AnsiblePlan plan,
    AnsibleOptions options, {
    required PassphrasePrompt askPassphrase,
    required void Function(ProcessLine line) onLine,
    CancellationToken? cancel,
  }) async {
    started = true;
    await cancel!.whenCancelled;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    cleanedUp = true;
    return const AnsibleRunResult(exitCode: -1, duration: Duration.zero, recap: [], stoppedBy: FailureKind.cancelled);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('shutdown stops a running playbook and waits until it has cleaned up', () async {
    final runner = _WaitingRunner();
    final container = ProviderContainer(overrides: [ansibleRunnerProvider.overrideWithValue(runner)]);
    addTearDown(container.dispose);
    final session = container.read(ansibleSessionProvider.notifier);
    final run = session.start(
      const AnsiblePlan(hosts: [], excluded: []),
      const AnsibleOptions(playbook: '/tmp/site.yml', checkMode: false),
      ask: (_, {required retry}) async => null,
    );
    await Future<void>.delayed(Duration.zero);
    expect(runner.started, isTrue);
    expect(session.running, isTrue);

    await session.shutdown();
    expect(runner.cleanedUp, isTrue);
    expect(session.running, isFalse);
    expect((await run)?.cancelled, isTrue);
  });

  test('shutdown with nothing running returns at once', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(ansibleSessionProvider.notifier).shutdown();
  });
}
