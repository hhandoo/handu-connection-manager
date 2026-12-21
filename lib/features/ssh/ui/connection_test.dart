import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utilities/format.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../terminal/workspace_controller.dart' show sshInteractionProvider;
import '../ssh_connector.dart';
import '../ssh_target.dart';

/// What a connection test found.
class ConnectionTestResult {
  const ConnectionTestResult({this.latency, this.sftpHome, this.error});
  final Duration? latency;

  /// The login folder, when SFTP was tested and works.
  final String? sftpHome;
  final AppException? error;
  bool get ok => error == null;
}

/// Connects to [target] once and disconnects, without saving anything: no
/// history entry, no "last connected" date, no entry in the open
/// connections. With [sftp] the SFTP subsystem is opened as well.
///
/// A password typed in a form but not yet saved is passed as [password]; it
/// is held only for this attempt and forgotten afterwards.
Future<ConnectionTestResult> testConnection(
  WidgetRef ref,
  SshTarget target, {
  String? password,
  bool sftp = false,
  ConnectCancellation? cancellation,
}) async {
  final vault = ref.read(credentialVaultProvider);
  final connector = ref.read(sshConnectorProvider);
  final probe = connectionTestProbe(target, password: password);
  final previous = await vault.sessionPassword(probe.cacheKey);
  if (password != null && password.isNotEmpty) await vault.cacheSessionPassword(probe.cacheKey, password);
  try {
    final conn = await connector.connect(probe, ref.read(sshInteractionProvider), cancellation: cancellation);
    try {
      String? home;
      if (sftp) home = await (await conn.sftp()).absolute('.');
      return ConnectionTestResult(latency: conn.handshakeLatency, sftpHome: home);
    } finally {
      await conn.close();
    }
  } on Object catch (e) {
    return ConnectionTestResult(error: AppException.from(e));
  } finally {
    if (password != null && password.isNotEmpty) {
      if (previous == null) {
        await vault.clearSessionPassword(probe.cacheKey);
      } else {
        await vault.cacheSessionPassword(probe.cacheKey, previous);
      }
    }
  }
}

/// The target a connection test connects with: [target] detached from any
/// saved record, so nothing is recorded against it, and without keep-alive.
/// The route is kept as it is: the proxy, jump hosts and agent key. A test
/// never reaches a server another way than a real connection would.
/// Agent forwarding and environment variables are left out: no terminal
/// opens.
SshTarget connectionTestProbe(SshTarget target, {String? password}) => SshTarget(
  label: target.label,
  host: target.host,
  port: target.port,
  username: target.username,
  authMethod: target.authMethod,
  credentialId: password != null && password.isNotEmpty ? null : target.credentialId,
  keyId: target.keyId,
  connectTimeout: target.connectTimeout,
  keepAlive: null,
  jumpChain: target.jumpChain,
  proxy: target.proxy,
  agentKeyFingerprint: target.agentKeyFingerprint,
  tryAgentAndPassword: target.tryAgentAndPassword,
);

/// A "Test connection" button for the connection forms. [target] returns
/// null when the form is not valid yet.
class TestConnectionButton extends ConsumerStatefulWidget {
  const TestConnectionButton({super.key, required this.target, this.password, this.sftp = false});
  final Future<SshTarget?> Function() target;
  final String? Function()? password;
  final bool sftp;

  @override
  ConsumerState<TestConnectionButton> createState() => _TestConnectionButtonState();
}

class _TestConnectionButtonState extends ConsumerState<TestConnectionButton> {
  ConnectCancellation? _running;

  Future<void> _run() async {
    if (_running != null) {
      _running!.cancel();
      return;
    }
    final SshTarget? target;
    try {
      target = await widget.target();
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Cannot test yet');
      return;
    }
    if (target == null || !mounted) return;
    final cancel = ConnectCancellation();
    setState(() => _running = cancel);
    final result = await testConnection(
      ref,
      target,
      password: widget.password?.call(),
      sftp: widget.sftp,
      cancellation: cancel,
    );
    if (!mounted) return;
    setState(() => _running = null);
    if (result.error?.kind == FailureKind.cancelled) return;
    await showAppDialog<void>(
      context,
      (ctx) => AppDialog(
        title: result.ok ? 'Connection works' : 'Connection failed',
        subtitle: target!.address,
        icon: result.ok ? LucideIcons.circleCheck : LucideIcons.circleAlert,
        iconColor: result.ok ? StatusColors.success : StatusColors.danger,
        actions: [PrimaryButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (result.ok) ...[
              Text('Signed in as ${target.username} in ${formatLatency(result.latency!)}.').small(),
              if (widget.sftp) Text('SFTP is available. Login folder: ${result.sftpHome ?? '/'}').small(),
              const SizedBox(height: Space.sm),
              const Text('Nothing was saved by this test.').xSmall().muted(),
            ] else ...[
              Text(result.error!.message).small(),
              if (result.error!.hint != null) ...[
                const SizedBox(height: Space.sm),
                Text(result.error!.hint!).xSmall().muted(),
              ],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => OutlineButton(
    onPressed: _run,
    leading: _running != null
        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(size: 14))
        : const Icon(LucideIcons.plugZap, size: 14),
    child: Text(_running != null ? 'Cancel test' : 'Test connection'),
  );
}
