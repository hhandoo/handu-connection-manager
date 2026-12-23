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
import '../../../core/security/validators.dart';
import '../../../domain/protocols/protocol.dart';
import '../../protocols/protocol_providers.dart';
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

/// A Telnet line or serial port typed in Quick connect: `telnet host
/// [port]`, `telnet host:port`, `telnet://host:port`, `serial COM3 [baud]`.
typedef QuickEndpoint = ({String protocol, String host, int? port, int? baudRate});

/// Parses a Telnet or serial address typed in Quick connect; null when
/// [input] is neither (an SSH address), or is not valid.
QuickEndpoint? parseQuickEndpoint(String input) {
  final s = input.trim();
  final lower = s.toLowerCase();
  if (lower.startsWith('telnet://')) {
    final uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    return (protocol: 'telnet', host: uri.host, port: uri.hasPort ? uri.port : null, baudRate: null);
  }
  final parts = s.split(RegExp(r'\s+'));
  if (parts.length < 2 || parts.length > 3) return null;
  switch (parts.first.toLowerCase()) {
    case 'telnet':
      if (parts[1].contains('@')) return null;
      int? port;
      var host = parts[1];
      if (parts.length == 3) {
        port = int.tryParse(parts[2]);
        if (port == null) return null;
      } else {
        final a = parseAddress(host);
        if (a == null) return null;
        host = a.host;
        port = a.port;
      }
      if (port != null && (port < 1 || port > 65535)) return null;
      if (Validators.host(host) != null) return null;
      return (protocol: 'telnet', host: host, port: port, baudRate: null);
    case 'serial':
      int? baud;
      if (parts.length == 3) {
        baud = int.tryParse(parts[2]);
        if (baud == null || baud < SerialEndpointOptions.minBaudRate || baud > SerialEndpointOptions.maxBaudRate) {
          return null;
        }
      }
      return (protocol: 'serial', host: parts[1], port: null, baudRate: baud);
  }
  return null;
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

  /// Opens a Telnet line or serial port typed as `telnet host [port]` or
  /// `serial PORT [baud]`; saved as an endpoint when asked.
  Future<void> _connectEndpoint(QuickEndpoint q) async {
    final serial = q.protocol == ProtocolRegistry.serial.id;
    final driver = ref.read(serialDriverProvider);
    if (serial && driver == null) return setState(() => _error = 'Serial ports cannot be opened on this device.');
    if (serial && !driver!.isPortName(q.host)) {
      return setState(
        () => _error = PlatformInfo.isWindows ? 'Enter a COM port, such as COM3.' : 'Enter a port under /dev.',
      );
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final now = DateTime.now();
      final name = _name.text.trim().isEmpty ? q.host : _name.text.trim();
      var endpoint = Endpoint(
        id: const Uuid().v4(),
        name: name,
        protocol: q.protocol,
        host: q.host,
        port: q.port == ProtocolRegistry.telnet.defaultPort ? null : q.port,
        options: serial
            ? SerialEndpointOptions(baudRate: q.baudRate ?? 9600).toJson()
            : const TelnetEndpointOptions().toJson(),
        createdAt: now,
        updatedAt: now,
      );
      final service = ref.read(endpointServiceProvider);
      if (_save) endpoint = await service.save(endpoint);
      ref.read(workspaceProvider.notifier).openEndpoint(endpoint);
      if (_save) await service.openedTerminal(endpoint);
      _address.clear();
      _name.clear();
      widget.onConnected?.call();
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _connect() async {
    final settings = ref.read(settingsProvider);
    final endpoint = parseQuickEndpoint(_address.text);
    if (endpoint != null) return _connectEndpoint(endpoint);
    final lower = _address.text.trim().toLowerCase();
    if (lower.startsWith('telnet ') || lower.startsWith('telnet://') || lower.startsWith('serial ')) {
      return setState(() => _error = 'Enter "telnet host [port]" or "serial PORT [baud rate]".');
    }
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
    // The placeholders are examples only; these labels stay once text is typed.
    final address = Semantics(
      label: 'Address',
      child: TextField(
        controller: _address,
        autofocus: !widget.compact,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.emailAddress,
        placeholder: const Text('user@host:port'),
        style: const TextStyle(fontFamily: monoFont, fontSize: 14),
        features: const [InputFeature.leading(Icon(LucideIcons.terminal, size: 14))],
        onSubmitted: (_) => _connect(),
      ),
    );
    final method = Semantics(
      label: 'Sign-in method',
      child: AppSelect<AuthMethod>(
        value: _auth,
        options: AuthMethod.available(includeAgent: PlatformInfo.hasSshAgent),
        label: (a) => a.label,
        onChanged: (v) => setState(() => _auth = v ?? AuthMethod.password),
      ),
    );
    final checkbox = ToggleSemantics(
      child: Checkbox(
        state: _save ? CheckboxState.checked : CheckboxState.unchecked,
        onChanged: (s) => setState(() => _save = s == CheckboxState.checked),
        trailing: const Text('Save as connection').small(),
      ),
    );
    // The whole row is the target: at least 48 high on a touch screen and
    // 24 with a pointer. The checkbox stays the one node screen readers see.
    final save = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () => setState(() => _save = !_save),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: Layout.isTouch(context) ? 48 : Targets.minDesktop),
          child: Align(alignment: AlignmentDirectional.centerStart, child: checkbox),
        ),
      ),
    );
    final name = Semantics(
      label: 'Connection name',
      child: TextField(controller: _name, placeholder: const Text('Name (optional)')),
    );
    final connect = PrimaryButton(
      onPressed: _busy ? null : _connect,
      leading: _busy ? const CircularProgressIndicator(size: 14) : const Icon(LucideIcons.plug, size: 14),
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
          Semantics(
            label: 'Key',
            child: AppSelect<String>(
              value: keys.any((k) => k.id == _keyId) ? _keyId : null,
              options: keys.map((k) => k.id).toList(),
              placeholder: keys.isEmpty ? 'No keys yet. Import one under SSH keys.' : 'Select a key',
              label: (id) => keys.firstWhere((k) => k.id == id).label,
              onChanged: (v) => setState(() => _keyId = v),
            ),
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
        if (_error != null) ...[
          const SizedBox(height: Space.sm),
          // Announced as it appears: the field above does not say what is wrong.
          Semantics(
            liveRegion: true,
            child: Text(_error!, style: TextStyle(fontSize: 12, color: AppTheme.destructiveText(context))),
          ),
        ],
        if (!widget.compact) ...[
          const SizedBox(height: Space.md),
          const Text(
            'Passwords are asked for when connecting. Unknown host keys are always shown for verification first. '
            'Also "telnet host [port]" (not encrypted) and "serial PORT [baud rate]".',
          ).xSmall().muted(),
        ],
      ],
    );
  }
}
