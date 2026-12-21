import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Settings a group can give a connection must be read from the connection
/// as it is used (`effectiveConnectionsProvider`, `effectiveProfileLoaderProvider`,
/// `SshTargetResolver`), never from the stored row, or a group's stricter
/// policy or its jump host is ignored. Every file under lib/features that
/// reads one of them is listed here with why it may; a new reader fails this
/// test until it is checked and added.
void main() {
  const allowed = {
    // Edits and stores the connection's own values.
    'lib/features/connections/ui/connection_editor.dart',
    'lib/features/connections/ui/group_editor.dart',
    // Read group settings (not a connection's) to show or compare them.
    'lib/features/connections/ui/group_values.dart',
    'lib/features/connections/group_service.dart',
    // Reads ssh_config entries, not saved profiles.
    'lib/features/connections/ssh_config_importer.dart',
    'lib/features/connections/ui/import_dialogs.dart',
    // Given effective profiles by its caller (import_dialogs resolves them).
    'lib/features/connections/ssh_config_exporter.dart',
    // Shows effectiveConnectionsProvider / effectiveConnectionProvider values.
    'lib/features/connections/ui/connections_page.dart',
    'lib/features/connections/ui/connection_actions.dart',
    // Backup: stores both the own values and the flattened ones.
    'lib/features/settings/backup_service.dart',
    // The resolver itself, and what reads the SshTarget it fills.
    'lib/features/ssh/ssh_target.dart',
    'lib/features/ssh/ssh_connector.dart',
    'lib/features/ssh/connection_manager.dart',
    'lib/features/ssh/session_setup_notice.dart',
    'lib/features/terminal/session_origin.dart',
    'lib/features/terminal/terminal_session.dart',
    'lib/features/terminal/ui/terminal_workspace.dart',
    'lib/features/terminal/workspace_controller.dart',
    // Given profiles from effectiveProfileLoaderProvider.
    'lib/features/server_monitoring/server_monitor.dart',
    // Resolves its choices with resolveConnections.
    'lib/features/server_monitoring/ui/watch_dialog.dart',
    // Given effective profiles by AnsibleRunner.plan (effectiveProfiles; the
    // stored ones go to SshTargetResolver.resolve).
    'lib/features/ansible/ansible_plan.dart',
    // Given effective profiles by runSnippetOnServers (effectiveProfiles) and
    // checked again with effectiveProfileLoaderProvider; the picker and the
    // confirmation show those.
    'lib/features/snippets/multi_run/multi_run_service.dart',
    'lib/features/snippets/multi_run/multi_run_dialog.dart',
    // SFTP records take no group settings.
    'lib/features/sftp/ui/sftp_editor.dart',
  };
  final field = RegExp(r'\.(executionPolicy|agentForwarding|startupCommand|proxyJump|jumpHostId|terminalProfileId)\b');

  test('inheritable settings are read only where the effective value is used', () {
    final readers = <String>{};
    for (final f in Directory('lib/features').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      if (field.hasMatch(f.readAsStringSync())) readers.add(f.path.replaceAll(r'\', '/'));
    }
    expect(readers.difference(allowed), isEmpty, reason: 'new readers of inheritable settings');
  });
}
