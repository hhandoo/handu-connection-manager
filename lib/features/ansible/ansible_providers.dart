import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import 'ansible_runner.dart';

/// Runs playbooks with the installed ansible-playbook.
final ansibleRunnerProvider = Provider<AnsibleRunner>(
  (ref) => AnsibleRunner(
    runner: ref.watch(localProcessRunnerProvider),
    locator: ref.watch(externalToolLocatorProvider),
    resolver: ref.watch(targetResolverProvider),
    keys: ref.watch(sshKeyRepositoryProvider),
    knownHosts: ref.watch(knownHostRepositoryProvider),
    vault: ref.watch(credentialVaultProvider),
    activity: ref.watch(activityRecorderProvider),
  ),
);
