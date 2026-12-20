import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../shared/layout.dart';
import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/platform_info.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../terminal/workspace_controller.dart';

/// Parses "user@host:port" (IPv6 as "[::1]:22").
({String? user, String host, int? port})? parseAddress(String input) {
  var s = input.trim();
  if (s.isEmpty) return null;
  if (s.startsWith('ssh ')) s = s.substring(4).trim();
  String? user;
  final at = s.lastIndexOf('@');
  if (at > 0) {
    user = s.substring(0, at);
    s = s.substring(at + 1);
  }
  int? port;
  if (s.startsWith('[')) {
    final end = s.indexOf(']');
    if (end < 0) return null;
    final rest = s.substring(end + 1);
    if (rest.startsWith(':')) port = int.tryParse(rest.substring(1));
    s = s.substring(1, end);
  } else if (':'.allMatches(s).length == 1) {
    final i = s.indexOf(':');
    port = int.tryParse(s.substring(i + 1));
    if (port == null) return null;
    s = s.substring(0, i);
  }
  if (s.isEmpty || s.contains(' ')) return null;
  if (port != null && (port < 1 || port > 65535)) return null;
  return (user: user, host: s, port: port);
}

Future<void> showQuickConnectDialog(BuildContext context, WidgetRef ref) =>
    showAppDialog<void>(context, (_) => const _QuickConnectDialog());

class _QuickConnectDialog extends ConsumerWidget {
  const _QuickConnectDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppDialog(
    title: 'Quick connect',
    icon: LucideIcons.zap,
    width: 560,
    child: QuickConnectForm(onConnected: () => Navigator.of(context).pop()),
  );
}

/// Inline form used by the dashboard and the quick-connect dialog.
class QuickConnectForm extends ConsumerStatefulWidget {
  const QuickConnectForm({super.key, this.onConnected, this.compact = false});
  final VoidCallback? onConnected;
  final bool compact;

  @override
  ConsumerState<QuickConnectForm> createState() => _QuickConnectFormState();
}

class _QuickConnectFormState extends ConsumerState<QuickConnectForm> {
  final _address = TextEditingController();
  final _name = TextEditingController();
  AuthMethod _auth = AuthMethod.password;
  String? _keyId;
  bool _save = false;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final settings = ref.read(settingsProvider);
    final parsed = parseAddress(_address.text);
    if (parsed == null) return setState(() => _error = 'Enter user@host or host[:port].');
    final user =
        parsed.user ?? (settings.defaultUsername.isNotEmpty ? settings.defaultUsername : PlatformInfo.localUserName);
    if (user.isEmpty) return setState(() => _error = 'Add the user name in front, for example root@${parsed.host}.');
    if (_auth == AuthMethod.publicKey && _keyId == null) return setState(() => _error = 'Select a key.');
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final now = DateTime.now();
      final profile = ConnectionProfile(
        id: const Uuid().v4(),
        name: _name.text.trim().isEmpty ? parsed.host : _name.text.trim(),
        host: parsed.host,
        port: parsed.port ?? settings.defaultPort,
        username: user,
        authMethod: _auth,
        keyId: _auth == AuthMethod.publicKey ? _keyId : null,
        connectTimeoutSeconds: settings.connectTimeoutSeconds,
        keepAliveSeconds: settings.keepAliveSeconds,
        createdAt: now,
        updatedAt: now,
      );
      final ws = ref.read(workspaceProvider.notifier);
      if (_save) {
        await ref.read(connectionRepositoryProvider).upsert(profile);
        await ref
            .read(activityRecorderProvider)
            .record(
              ActivityCategory.configuration,
              'connection_added',
              outcome: ActivityOutcome.success,
              summary: 'Added the connection "${profile.name}"',
              connectionId: profile.id,
              target: profile.displayAddress,
            );
        await ws.openProfile(profile);
      } else {
        // Unsaved: no profile id, so history is recorded by address only.
        final target = await ws.targetFor(profile);
        ws.openTarget(target.withoutProfile());
      }
      _address.clear();
      _name.clear();
      widget.onConnected?.call();
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final keys = ref.watch(sshKeysProvider).value ?? const [];
    final address = TextField(
      controller: _address,
      autofocus: !widget.compact,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.emailAddress,
      placeholder: const Text('user@host:port'),
      style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 13),
      features: const [InputFeature.leading(Icon(LucideIcons.terminal, size: 14))],
      onSubmitted: (_) => _connect(),
    );
    final method = AppSelect<AuthMethod>(
      value: _auth,
      options: AuthMethod.available(includeAgent: PlatformInfo.hasSshAgent),
      label: (a) => a.label,
      onChanged: (v) => setState(() => _auth = v ?? AuthMethod.password),
    );
    final save = ToggleSemantics(
      child: Checkbox(
        state: _save ? CheckboxState.checked : CheckboxState.unchecked,
        onChanged: (s) => setState(() => _save = s == CheckboxState.checked),
        trailing: const Text('Save as connection').small(),
      ),
    );
    final name = TextField(controller: _name, placeholder: const Text('Name (optional)'));
    final connect = PrimaryButton(
      onPressed: _busy ? null : _connect,
      leading: const Icon(LucideIcons.plug, size: 14),
      child: const Text('Connect'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (Layout.isPhone(context)) ...[
          address,
          const SizedBox(height: Space.sm),
          method,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: address),
              const SizedBox(width: Space.sm),
              SizedBox(width: 150, child: method),
            ],
          ),
        if (_auth == AuthMethod.publicKey) ...[
          const SizedBox(height: Space.sm),
          AppSelect<String>(
            value: keys.any((k) => k.id == _keyId) ? _keyId : null,
            options: keys.map((k) => k.id).toList(),
            placeholder: keys.isEmpty ? 'No keys — import one under SSH keys' : 'Select a key',
            label: (id) => keys.firstWhere((k) => k.id == id).label,
            onChanged: (v) => setState(() => _keyId = v),
          ),
        ],
        const SizedBox(height: Space.sm),
        if (Layout.isPhone(context)) ...[
          save,
          if (_save) ...[const SizedBox(height: Space.sm), name],
          const SizedBox(height: Space.md),
          connect,
        ] else
          Row(
            children: [
              save,
              const SizedBox(width: Space.md),
              Expanded(child: _save ? name : const SizedBox.shrink()),
              const SizedBox(width: Space.md),
              connect,
            ],
          ),
        if (_error != null) ...[const SizedBox(height: Space.sm), Text(_error!).xSmall().muted()],
        if (!widget.compact) ...[
          const SizedBox(height: Space.md),
          const Text(
            'Passwords are asked for when connecting. Unknown host keys are always shown for verification first.',
          ).xSmall().muted(),
        ],
      ],
    );
  }
}
