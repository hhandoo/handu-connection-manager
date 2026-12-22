import 'dart:async';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/services/known_hosts.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../ssh_interaction.dart';

/// [SshInteraction] implemented with modal dialogs on the root navigator.
/// Prompts are serialised so concurrent connections never stack dialogs.
class DialogSshInteraction implements SshInteraction {
  DialogSshInteraction(this._navigatorKey);
  final GlobalKey<NavigatorState> _navigatorKey;
  Future<void> _queue = Future.value();

  Future<T> _serial<T>(Future<T> Function(BuildContext context) body) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      final context = _navigatorKey.currentContext;
      if (context == null || !context.mounted) {
        completer.completeError(AppException(FailureKind.cancelled, 'No window available for the prompt.'));
        return;
      }
      try {
        completer.complete(await body(context));
      } on Object catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  @override
  Future<HostKeyDecision> confirmHostKey(HostKeyPromptRequest request) => _serial((context) async {
    final result = await showAppDialog<HostKeyDecision>(
      context,
      (ctx) => _HostKeyDialog(request: request),
      dismissible: false,
    );
    return result ?? HostKeyDecision.reject;
  });

  @override
  Future<SecretAnswer?> requestPassword(PromptTarget target, {bool retry = false}) => _serial(
    (context) => showAppDialog<SecretAnswer>(
      context,
      (ctx) => _SecretDialog(
        title: retry ? 'Password rejected' : 'Password required',
        message: retry
            ? 'The server rejected the password for ${target.display}. Try again.'
            : 'Enter the password for ${target.display}.',
        label: 'Password',
        rememberLabel: switch (target.savedPassword) {
          final saved? => 'Update the saved password "$saved" for every server that uses it',
          null => 'Save in ${_storeName()}',
        },
        error: retry,
      ),
      dismissible: false,
    ),
  );

  @override
  Future<SecretAnswer?> requestPassphrase(String keyLabel, {bool retry = false}) => _serial(
    (context) => showAppDialog<SecretAnswer>(
      context,
      (ctx) => _SecretDialog(
        title: retry ? 'Incorrect passphrase' : 'Key passphrase',
        message: retry
            ? 'That passphrase did not unlock "$keyLabel". Try again.'
            : 'The private key "$keyLabel" is encrypted. Enter its passphrase.',
        label: 'Passphrase',
        rememberLabel: 'Remember passphrase in ${_storeName()}',
        error: retry,
      ),
      dismissible: false,
    ),
  );

  @override
  Future<List<String>?> keyboardInteractive(PromptTarget target, SSHUserInfoRequest request) => _serial(
    (context) => showAppDialog<List<String>>(
      context,
      (ctx) => _KeyboardInteractiveDialog(target: target, request: request),
      dismissible: false,
    ),
  );

  @override
  Future<AgentUseDecision> confirmAgentUse(AgentUseRequest request) => _serial(
    (context) async =>
        await showAppDialog<AgentUseDecision>(
          context,
          (ctx) => _AgentUseDialog(request: request),
          dismissible: false,
        ) ??
        AgentUseDecision.deny,
  );

  @override
  void Function() securityKeyPresence(SecurityKeyRequest request) {
    // A notice, not a dialog: the agent is waiting for the key, not for a
    // click, and other prompts must not queue behind it.
    final context = _navigatorKey.currentContext;
    if (context == null || !context.mounted) return () {};
    final key = request.keyComment.isEmpty ? request.fingerprint : request.keyComment;
    final overlay = showToast(
      context: context,
      location: ToastLocation.topCenter,
      showDuration: const Duration(seconds: 65),
      builder: (ctx, overlay) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm + 2),
          child: Semantics(
            container: true,
            liveRegion: true,
            label: 'Touch your security key to log in to ${request.server}. Key: $key',
            child: ExcludeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.fingerprint, size: 16),
                  const SizedBox(width: Space.sm),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Touch your security key for ${request.server}').small().medium(),
                        Text(key).xSmall().muted(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    var closed = false;
    return () {
      if (closed) return;
      closed = true;
      overlay.close();
    };
  }

  static String _storeName() => 'the system credential store';
}

class _AgentUseDialog extends StatelessWidget {
  const _AgentUseDialog({required this.request});
  final AgentUseRequest request;

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: 'Allow the server to use your key?',
      subtitle: request.server,
      icon: LucideIcons.keyRound,
      iconColor: AppTheme.destructiveText(context),
      width: 500,
      actions: [
        OutlineButton(
          onPressed: () => Navigator.of(context).pop(AgentUseDecision.allowForConnection),
          child: const Text('Allow for this connection'),
        ),
        OutlineButton(
          onPressed: () => Navigator.of(context).pop(AgentUseDecision.allowOnce),
          child: const Text('Allow once'),
        ),
        // Denying is the main action, and the only filled one.
        PrimaryButton(onPressed: () => Navigator.of(context).pop(AgentUseDecision.deny), child: const Text('Deny')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${request.server} wants to use your key ${request.keyDisplay} through agent forwarding. '
            'Allow it only if you started something on that server that needs your key, such as a git pull '
            'or an ssh to another server.',
          ).small(),
          const SizedBox(height: Space.md),
          const Text('Key fingerprint').xSmall().medium().muted(),
          const SizedBox(height: Space.xs),
          SelectableText(
            request.fingerprint,
            style: const TextStyle(fontFamily: monoFont, fontSize: TypeScale.body),
          ),
        ],
      ),
    );
  }
}

class _HostKeyDialog extends StatelessWidget {
  const _HostKeyDialog({required this.request});
  final HostKeyPromptRequest request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final changed = request.status == HostKeyStatus.changed;
    // A key of a type not trusted before is as suspect as a changed key: the
    // client asks for the trusted types first, so a server that still has
    // them presents one of those.
    final newType = request.status == HostKeyStatus.newKeyType;
    final warn = changed || newType;
    final name = KnownHostsMatcher.canonicalName(request.host, request.port);
    final danger = theme.colorScheme.destructive;

    Widget fingerprintBox(String label, String type, String fp, {bool emphasis = false}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.md),
      margin: const EdgeInsets.only(top: Space.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.muted,
        borderRadius: BorderRadius.circular(theme.radiusMd),
        border: Border.all(color: emphasis ? danger : theme.colorScheme.border, width: emphasis ? 1.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label).xSmall().medium().muted()),
              Text(
                type,
                style: TextStyle(fontFamily: monoFont, fontSize: 12, color: theme.colorScheme.mutedForeground),
              ),
            ],
          ),
          const SizedBox(height: Space.xs),
          SelectableText(
            fp,
            style: const TextStyle(fontFamily: monoFont, fontSize: TypeScale.body),
          ),
        ],
      ),
    );

    return AppDialog(
      title: changed
          ? 'Warning: the host key has changed'
          : newType
          ? 'Warning: new host key type'
          : 'Verify the host key',
      subtitle: name,
      icon: warn ? LucideIcons.shieldAlert : LucideIcons.shieldQuestion,
      iconColor: warn ? AppTheme.destructiveText(context) : null,
      width: 560,
      actions: warn
          ? [
              // No "connect once" for a changed key or a new key type: the
              // user must either abort or explicitly trust the new key.
              // Aborting is the main action, at the right.
              DestructiveButton(
                onPressed: () => Navigator.of(context).pop(HostKeyDecision.trust),
                child: Text(changed ? 'Replace key & connect' : 'Trust new key & connect'),
              ),
              PrimaryButton(
                onPressed: () => Navigator.of(context).pop(HostKeyDecision.reject),
                child: const Text('Abort connection'),
              ),
            ]
          : [
              OutlineButton(
                onPressed: () => Navigator.of(context).pop(HostKeyDecision.reject),
                child: const Text('Cancel'),
              ),
              OutlineButton(
                onPressed: () => Navigator.of(context).pop(HostKeyDecision.acceptOnce),
                child: const Text('Connect once'),
              ),
              PrimaryButton(
                onPressed: () => Navigator.of(context).pop(HostKeyDecision.trust),
                child: const Text('Trust & connect'),
              ),
            ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (warn)
            Semantics(
              container: true,
              label: 'Warning',
              child: Container(
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(
                  color: danger.withValues(alpha: 0.1),
                  border: Border.all(color: danger.withValues(alpha: 0.6)),
                  borderRadius: BorderRadius.circular(theme.radiusMd),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.triangleAlert, size: 16, color: AppTheme.destructiveText(context)),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            changed
                                ? 'This server is not presenting the key you trusted.'
                                : 'This server presented a ${request.keyType} key, not the key you trusted.',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.destructiveText(context),
                            ),
                          ),
                          const SizedBox(height: Space.xs),
                          Text(
                            changed
                                ? 'Someone could be intercepting this connection (a man-in-the-middle attack), '
                                      'or the server was reinstalled or had its keys rotated. Do not continue '
                                      'unless the server\'s administrator has confirmed the new fingerprint.'
                                : 'Someone could be intercepting this connection, or the server was reinstalled. '
                                      'Do not continue unless the server\'s administrator has confirmed the new '
                                      'fingerprint.',
                          ).small(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            const Text(
              'This is the first connection to this server. Before you trust it, compare the fingerprint below '
              'with the one the server shows. On the server, run:',
            ).small(),
            const SizedBox(height: Space.xs),
            SelectableText(
              'ssh-keygen -lf /etc/ssh/ssh_host_*_key.pub',
              style: TextStyle(fontFamily: monoFont, fontSize: 12, color: theme.colorScheme.mutedForeground),
            ),
          ],
          const SizedBox(height: Space.sm),
          fingerprintBox(
            warn ? 'New key, presented now' : 'Key fingerprint',
            request.keyType,
            request.fingerprint,
            emphasis: warn,
          ),
          for (final old in request.previous)
            fingerprintBox(warn ? 'Previously trusted key' : 'Already trusted key', old.keyType, old.fingerprint),
          if (request.previous.isNotEmpty && request.previous.first.lastSeenAt != null) ...[
            const SizedBox(height: Space.xs),
            Text('Last seen ${formatDateTime(request.previous.first.lastSeenAt!)}').xSmall().muted(),
          ],
          const SizedBox(height: Space.sm),
          Row(children: [_CopyFingerprintButton(request.fingerprint)]),
        ],
      ),
    );
  }
}

/// Copies the fingerprint and says so on the button for a moment: a toast
/// would land behind this dialog.
class _CopyFingerprintButton extends StatefulWidget {
  const _CopyFingerprintButton(this.fingerprint);
  final String fingerprint;

  @override
  State<_CopyFingerprintButton> createState() => _CopyFingerprintButtonState();
}

class _CopyFingerprintButtonState extends State<_CopyFingerprintButton> {
  Timer? _reset;
  bool _copied = false;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.fingerprint));
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: GhostButton(
      size: ButtonSize.small,
      leading: Icon(_copied ? LucideIcons.check : LucideIcons.copy, size: 13),
      onPressed: _copy,
      child: Text(_copied ? 'Copied' : 'Copy fingerprint'),
    ),
  );
}

class _SecretDialog extends StatefulWidget {
  const _SecretDialog({
    required this.title,
    required this.message,
    required this.label,
    required this.rememberLabel,
    this.error = false,
  });
  final String title;
  final String message;
  final String label;
  final String rememberLabel;
  final bool error;

  @override
  State<_SecretDialog> createState() => _SecretDialogState();
}

class _SecretDialogState extends State<_SecretDialog> {
  final _controller = TextEditingController();
  bool _remember = false;

  @override
  void dispose() {
    _controller.clear();
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.isEmpty) return;
    Navigator.of(context).pop(SecretAnswer(_controller.text, remember: _remember));
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: widget.title,
      width: 440,
      icon: LucideIcons.keyRound,
      iconColor: widget.error ? AppTheme.destructiveText(context) : null,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: _submit, child: const Text('Continue')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.message).small(),
          const SizedBox(height: Space.md),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            placeholder: Text(widget.label),
            onSubmitted: (_) => _submit(),
            features: const [InputFeature.passwordToggle()],
          ),
          const SizedBox(height: Space.md),
          Checkbox(
            state: _remember ? CheckboxState.checked : CheckboxState.unchecked,
            onChanged: (s) => setState(() => _remember = s == CheckboxState.checked),
            trailing: Flexible(child: Text(widget.rememberLabel).small()),
          ),
        ],
      ),
    );
  }
}

class _KeyboardInteractiveDialog extends StatefulWidget {
  const _KeyboardInteractiveDialog({required this.target, required this.request});
  final PromptTarget target;
  final SSHUserInfoRequest request;

  @override
  State<_KeyboardInteractiveDialog> createState() => _KeyboardInteractiveDialogState();
}

class _KeyboardInteractiveDialogState extends State<_KeyboardInteractiveDialog> {
  late final _controllers = [for (final _ in widget.request.prompts) TextEditingController()];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop([for (final c in _controllers) c.text]);

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    return AppDialog(
      title: r.name.isNotEmpty ? r.name : 'Authentication',
      subtitle: widget.target.display,
      width: 460,
      icon: LucideIcons.lock,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: _submit, child: const Text('Continue')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (r.instruction.isNotEmpty) ...[Text(r.instruction).small(), const SizedBox(height: Space.md)],
          for (var i = 0; i < r.prompts.length; i++) ...[
            Text(r.prompts[i].promptText.trim()).small().medium(),
            const SizedBox(height: Space.xs),
            TextField(
              controller: _controllers[i],
              autofocus: i == 0,
              obscureText: !r.prompts[i].echo,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              onSubmitted: (_) => i == r.prompts.length - 1 ? _submit() : null,
            ),
            const SizedBox(height: Space.md),
          ],
        ],
      ),
    );
  }
}
