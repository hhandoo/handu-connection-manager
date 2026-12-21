import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/protocols/protocol.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/common.dart';
import '../../protocols/protocol_providers.dart';
import 'serial_editor.dart';
import 'telnet_editor.dart';

/// Adds an endpoint of [protocol] (a web service when null), or edits
/// [existing] in the editor of its own protocol: Telnet and serial
/// endpoints never open the web service editor. Returns the saved
/// endpoint.
Future<Endpoint?> showEndpointEditor(BuildContext context, WidgetRef ref, {Endpoint? existing, String? protocol}) {
  final kind = existing?.protocol ?? protocol;
  if (kind == ProtocolRegistry.telnet.id) return showTelnetEditor(context, existing: existing);
  if (kind == ProtocolRegistry.serial.id) return showSerialEditor(context, existing: existing);
  if (existing != null && !existing.isHttp) {
    // A protocol from a newer version: nothing here can edit it safely.
    showInfo(context, 'This version cannot edit ${existing.descriptor?.label ?? existing.protocol} endpoints.');
    return Future.value();
  }
  return showAppDialog<Endpoint>(context, (_) => _EndpointEditor(existing: existing));
}

class _EndpointEditor extends ConsumerStatefulWidget {
  const _EndpointEditor({this.existing});
  final Endpoint? existing;

  @override
  ConsumerState<_EndpointEditor> createState() => _EndpointEditorState();
}

class _EndpointEditorState extends ConsumerState<_EndpointEditor> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _address = TextEditingController(text: widget.existing?.uri.toString() ?? '');
  late final _notes = TextEditingController(text: widget.existing?.description ?? '');
  String? _addressError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _address.addListener(() => setState(() => _addressError = null));
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _unencrypted => _address.text.trim().toLowerCase().startsWith('http://');

  Future<void> _save() async {
    final HttpAddress address;
    try {
      address = HttpAddress.parse(_address.text);
    } on AppException catch (e) {
      setState(() => _addressError = e.hint == null ? e.message : '${e.message} ${e.hint}');
      return;
    }
    final existing = widget.existing;
    final now = DateTime.now();
    final defaultPort = ProtocolRegistry.byId(address.protocol)!.defaultPort;
    // A trusted certificate belongs to one server: keep it only while the
    // protocol, host and port stay the same.
    final samePlace =
        existing != null &&
        existing.protocol == address.protocol &&
        existing.host.toLowerCase() == address.host.toLowerCase() &&
        existing.effectivePort == (address.port ?? defaultPort);
    final options = HttpEndpointOptions(
      path: address.path,
      pinnedCertificate: samePlace ? existing.http.pinnedCertificate : null,
    );
    final name = _name.text.trim().isEmpty ? address.host : _name.text.trim();
    final endpoint =
        (existing ??
                Endpoint(id: const Uuid().v4(), name: name, protocol: address.protocol, createdAt: now, updatedAt: now))
            .copyWith(
              name: name,
              protocol: address.protocol,
              host: address.host,
              port: () => address.port,
              options: {...?existing?.options, ...options.toJson()}
                ..removeWhere((k, _) => k == 'pinnedCertificate' && options.pinnedCertificate == null),
              description: _notes.text.trim(),
            );
    setState(() => _saving = true);
    final saved = await guarded(context, () => ref.read(endpointServiceProvider).save(endpoint));
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved == null) return;
    if (existing != null && existing.uri != saved.uri) {
      ref.read(checkResultsProvider.notifier).remove(CheckKey.endpoint(saved.id));
    }
    Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final pinned = existing?.http.pinnedCertificate != null;
    return AppDialog(
      title: existing == null ? 'Add endpoint' : 'Edit "${existing.name}"',
      subtitle: 'A web service to check and open, such as an admin page or a health URL.',
      icon: LucideIcons.globe,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _saving ? null : _save,
          leading: _saving ? const CircularProgressIndicator(size: 14) : null,
          child: Text(existing == null ? 'Add' : 'Save'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LabeledField(
            label: 'Address',
            help:
                _addressError ??
                'Without "http://" or "https://", HTTPS is used. No passwords or tokens in the address.',
            child: TextField(
              controller: _address,
              autofocus: existing == null,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.url,
              placeholder: const Text('https://grafana.example.com:3000'),
              style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 13),
              border: _addressError != null ? Border.all(color: Theme.of(context).colorScheme.destructive) : null,
              onSubmitted: (_) => _save(),
            ),
          ),
          if (_unencrypted) ...[
            NoticePanel(tone: NoticeTone.warning, message: ProtocolRegistry.http.securityNote!),
            const SizedBox(height: Space.md),
          ],
          if (pinned) ...[
            const NoticePanel(
              message: 'You trust a certificate for this endpoint.',
              hint: 'Changing the protocol, host or port forgets it.',
            ),
            const SizedBox(height: Space.md),
          ],
          LabeledField(
            label: 'Name',
            child: TextField(
              controller: _name,
              placeholder: const Text('The host name if empty'),
              onSubmitted: (_) => _save(),
            ),
          ),
          LabeledField(
            label: 'Notes',
            child: TextField(controller: _notes, minLines: 2, maxLines: 5),
          ),
        ],
      ),
    );
  }
}
