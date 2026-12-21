import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/platform/capabilities.dart';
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

/// Whether the Ansible page is offered: Linux or macOS, with
/// ansible-playbook found.
final ansibleAvailableProvider = Provider<bool>(
  (ref) => ref.watch(capabilityRegistryProvider).status(Capability.ansible).level == SupportLevel.available,
);
