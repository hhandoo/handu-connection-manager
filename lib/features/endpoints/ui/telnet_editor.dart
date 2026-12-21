import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/security/validators.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/protocols/protocol.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../protocols/protocol_providers.dart';

/// Adds a Telnet endpoint, or edits [existing]. Returns the saved endpoint.
///
/// A Telnet endpoint keeps no password and never logs in by itself: the
/// device's own prompts appear in the terminal.
Future<Endpoint?> showTelnetEditor(BuildContext context, {Endpoint? existing, String? host, int? port}) =>
    showAppDialog<Endpoint>(context, (_) => TelnetEditor(existing: existing, host: host, port: port));

class TelnetEditor extends ConsumerStatefulWidget {
  const TelnetEditor({super.key, this.existing, this.host, this.port});
  final Endpoint? existing;

  /// Filled in for a new endpoint (Quick connect's "Save").
  final String? host;
  final int? port;

  @override
  ConsumerState<TelnetEditor> createState() => _TelnetEditorState();
}

class _TelnetEditorState extends ConsumerState<TelnetEditor> {
  late final Endpoint? _existing = widget.existing;
  late final TelnetEndpointOptions _initial = _existing?.telnet ?? const TelnetEndpointOptions();
  late final _name = TextEditingController(text: _existing?.name ?? '');
  late final _host = TextEditingController(text: _existing?.host ?? widget.host ?? '');
  late final _port = TextEditingController(
    text: '${_existing?.port ?? widget.port ?? ProtocolRegistry.telnet.defaultPort}',
  );
  late final _notes = TextEditingController(text: _existing?.description ?? '');
  late String _encoding = _initial.encoding;
  late EnterKey _enterKey = _initial.enterKey;
  late LocalEcho _localEcho = _initial.localEcho;
  late bool _throughSsh = _initial.throughSsh || _existing?.viaConnectionId != null;
  late String? _via = _existing?.viaConnectionId;
  String? _hostError;
  String? _portError;
  String? _viaError;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _host.dispose();
    _port.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    setState(() {
      _hostError = host.isEmpty ? 'Enter the host name or address.' : Validators.host(host);
      _portError = port == null || port < 1 || port > 65535 ? 'Enter a port between 1 and 65535.' : null;
      _viaError = _throughSsh && _via == null ? 'Choose the SSH connection to go through.' : null;
    });
    if (_hostError != null || _portError != null || _viaError != null) return;
    final now = DateTime.now();
    final name = _name.text.trim().isEmpty ? host : _name.text.trim();
    final options = TelnetEndpointOptions(
      encoding: _encoding,
      enterKey: _enterKey,
      localEcho: _localEcho,
      throughSsh: _throughSsh,
    );
    final endpoint =
        (_existing ??
                Endpoint(
                  id: const Uuid().v4(),
                  name: name,
                  protocol: ProtocolRegistry.telnet.id,
                  createdAt: now,
                  updatedAt: now,
                ))
            .copyWith(
              name: name,
              host: host,
              port: () => port == ProtocolRegistry.telnet.defaultPort ? null : port,
              viaConnectionId: () => _throughSsh ? _via : null,
              // Keys this version does not know are kept.
              options: {...?_existing?.options, ...options.toJson()}
                ..removeWhere((k, _) => k == 'throughSsh' && !_throughSsh),
              description: _notes.text.trim(),
            );
    setState(() => _saving = true);
    final saved = await guarded(context, () => ref.read(endpointServiceProvider).save(endpoint));
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved == null) return;
    ref.read(checkResultsProvider.notifier).remove(CheckKey.endpoint(saved.id));
    Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final destructive = Theme.of(context).colorScheme.destructive;
    Border? errorBorder(String? error) => error == null ? null : Border.all(color: destructive);
    return AppDialog(
      title: _existing == null ? 'Add Telnet connection' : 'Edit "${_existing.name}"',
      subtitle: 'A terminal on an older device that only offers Telnet, such as a switch or a console server.',
      icon: LucideIcons.terminal,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _saving ? null : _save,
          leading: _saving ? const CircularProgressIndicator(size: 14) : null,
          child: Text(_existing == null ? 'Add' : 'Save'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          NoticePanel(
            tone: NoticeTone.warning,
            message: _throughSsh
                ? 'Telnet is not encrypted. Through an SSH connection, only the hop from that server to the '
                      'device can be read by others.'
                : ProtocolRegistry.telnet.securityNote!,
          ),
          const SizedBox(height: Space.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Host',
                  help: _hostError,
                  child: TextField(
                    key: const Key('telnet-host'),
                    controller: _host,
                    autofocus: _existing == null && widget.host == null,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.url,
                    placeholder: const Text('switch.lan or 192.168.1.2'),
                    style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 13),
                    border: errorBorder(_hostError),
                    onSubmitted: (_) => _save(),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              SizedBox(
                width: 96,
                child: LabeledField(
                  label: 'Port',
                  help: _portError,
                  child: TextField(
                    key: const Key('telnet-port'),
                    controller: _port,
                    keyboardType: TextInputType.number,
                    border: errorBorder(_portError),
                    onSubmitted: (_) => _save(),
                  ),
                ),
              ),
            ],
          ),
          LabeledField(
            label: 'Name',
            child: TextField(
              controller: _name,
              placeholder: const Text('The host name if empty'),
              onSubmitted: (_) => _save(),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Character set',
                  child: AppSelect<String>(
                    value: _encoding,
                    options: TelnetEndpointOptions.encodings,
                    label: (e) => switch (e) {
                      'iso-8859-1' => 'Latin-1 (ISO 8859-1)',
                      'us-ascii' => 'ASCII',
                      _ => 'UTF-8',
                    },
                    onChanged: (v) => setState(() => _encoding = v ?? 'utf-8'),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: LabeledField(
                  label: 'Enter key sends',
                  child: AppSelect<EnterKey>(
                    value: _enterKey,
                    options: EnterKey.values,
                    label: (k) => k.label,
                    onChanged: (v) => setState(() => _enterKey = v ?? EnterKey.crlf),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: LabeledField(
                  label: 'Local echo',
                  child: AppSelect<LocalEcho>(
                    value: _localEcho,
                    options: LocalEcho.values,
                    label: (e) => e.label,
                    onChanged: (v) => setState(() => _localEcho = v ?? LocalEcho.auto),
                  ),
                ),
              ),
            ],
          ),
          LabeledField(
            label: 'Route',
            help:
                _viaError ??
                (_throughSsh
                    ? 'The SSH server opens the connection to the device, like "ssh -L". The line is never '
                          'opened directly from this computer, also if that SSH connection is deleted.'
                    : 'Connects from this computer.'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ToggleSemantics(
                  child: Checkbox(
                    state: _throughSsh ? CheckboxState.checked : CheckboxState.unchecked,
                    onChanged: (s) => setState(() {
                      _throughSsh = s == CheckboxState.checked;
                      _viaError = null;
                    }),
                    trailing: const Text('Reach through an SSH connection').small(),
                  ),
                ),
                if (_throughSsh) ...[
                  const SizedBox(height: Space.sm),
                  AppSelect<String>(
                    value: connections.any((c) => c.id == _via) ? _via : null,
                    options: [for (final c in connections) c.id],
                    placeholder: connections.isEmpty ? 'No saved SSH connections' : 'Choose an SSH connection',
                    label: (id) {
                      final c = connections.firstWhere((c) => c.id == id);
                      return '${c.name}  (${c.displayAddress})';
                    },
                    onChanged: (v) => setState(() {
                      _via = v;
                      _viaError = null;
                    }),
                  ),
                ],
              ],
            ),
          ),
          LabeledField(
            label: 'Notes',
            child: TextField(controller: _notes, minLines: 2, maxLines: 5),
          ),
          const Text(
            'No password is saved: the device asks in the terminal, and what you type there is sent unencrypted.',
          ).xSmall().muted(),
        ],
      ),
    );
  }
}
