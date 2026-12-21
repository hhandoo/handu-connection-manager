import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/security/validators.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../connections/ui/profile_fields.dart';

/// Settings → Network: the saved SOCKS5 and HTTP CONNECT proxies that SSH
/// and SFTP connections can reach their servers through.
class NetworkSection extends ConsumerWidget {
  const NetworkSection({super.key});

  Future<void> _delete(BuildContext context, WidgetRef ref, NetworkProxy proxy) async {
    final repo = ref.read(networkProxyRepositoryProvider);
    final usage = await guarded(context, () => repo.usage(proxy.id));
    if (usage == null || !context.mounted) return;
    final users = [
      ...usage.connections.map((n) => 'SSH connection "$n"'),
      ...usage.sftpServers.map((n) => 'SFTP server "$n"'),
      ...usage.groups.map((n) => 'group "$n"'),
    ];
    final ok = await confirmDialog(
      context,
      title: 'Delete proxy "${proxy.name}"?',
      message: [
        if (users.isEmpty) 'Nothing uses this proxy.',
        if (users.isNotEmpty)
          'Used by ${users.take(5).join(', ')}${users.length > 5 ? ' and ${users.length - 5} more' : ''}. '
              'They will connect directly, without a proxy.',
        if (proxy.credentialId != null) 'Its saved password stays under Credentials.',
      ].join(' '),
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await guarded(context, () async {
      await repo.delete(proxy.id);
      await ref
          .read(activityRecorderProvider)
          .record(
            ActivityCategory.configuration,
            'proxy_deleted',
            outcome: ActivityOutcome.success,
            summary: 'Deleted the proxy "${proxy.name}"',
            target: proxy.address,
          );
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proxies = ref.watch(networkProxiesProvider);
    final theme = Theme.of(context);
    final list = proxies.value ?? const <NetworkProxy>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Network').large().semiBold(),
              const Text(
                'Saved proxies that SSH and SFTP connections can reach their servers through. '
                'Choose one in a connection\'s Route section.',
              ).small().muted(),
            ],
          ),
        ),
        SectionCard(
          title: 'Proxies',
          trailing: OutlineButton(
            size: ButtonSize.small,
            leading: const Icon(LucideIcons.plus, size: 14),
            onPressed: () => showProxyEditor(context),
            child: const Text('Add proxy'),
          ),
          child: proxies.isLoading && list.isEmpty
              ? const LoadingState()
              : list.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: Space.md),
                  child: Text(
                    'No proxies yet. Add a SOCKS5 proxy (such as Tor on 127.0.0.1:9050) or an HTTP CONNECT proxy.',
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, proxy) in list.indexed) ...[
                      if (i > 0) Divider(color: theme.colorScheme.border),
                      _ProxyRow(
                        proxy: proxy,
                        onEdit: () => showProxyEditor(context, existing: proxy),
                        onDelete: () => _delete(context, ref, proxy),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _ProxyRow extends StatelessWidget {
  const _ProxyRow({required this.proxy, required this.onEdit, required this.onDelete});
  final NetworkProxy proxy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.xs),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TitleWithPills(
                title: Text(proxy.name, maxLines: 1, overflow: TextOverflow.ellipsis).small().semiBold(),
                pills: [Pill(label: proxy.type.label)],
              ),
              Text(
                [
                  proxy.address,
                  if (proxy.username.isNotEmpty) 'login ${proxy.username}',
                  if (proxy.type == ProxyType.socks5) proxy.remoteDns ? 'names looked up by the proxy' : 'local DNS',
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ).xSmall().muted(),
            ],
          ),
        ),
        IconAction(icon: LucideIcons.pencil, tooltip: 'Edit ${proxy.name}', onPressed: onEdit),
        IconAction(icon: LucideIcons.trash2, tooltip: 'Delete ${proxy.name}', onPressed: onDelete),
      ],
    ),
  );
}

/// Add or edit a proxy. Returns the saved proxy.
Future<NetworkProxy?> showProxyEditor(BuildContext context, {NetworkProxy? existing}) =>
    showAppDialog<NetworkProxy>(context, (_) => ProxyEditor(existing: existing), dismissible: false);

class ProxyEditor extends ConsumerStatefulWidget {
  const ProxyEditor({super.key, this.existing});
  final NetworkProxy? existing;

  @override
  ConsumerState<ProxyEditor> createState() => _ProxyEditorState();
}

class _ProxyEditorState extends ConsumerState<ProxyEditor> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _host = TextEditingController(text: widget.existing?.host ?? '');
  late final _port = TextEditingController(text: '${widget.existing?.port ?? ProxyType.socks5.defaultPort}');
  late final _user = TextEditingController(text: widget.existing?.username ?? '');
  final _password = TextEditingController();
  late ProxyType _type = widget.existing?.type ?? ProxyType.socks5;
  late bool _remoteDns = widget.existing?.remoteDns ?? true;
  bool _forgetPassword = false;
  bool _saving = false;
  final _errors = <String, String>{};

  @override
  void dispose() {
    for (final c in [_name, _host, _port, _user]) {
      c.dispose();
    }
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  bool get _hasSavedPassword => widget.existing?.credentialId != null;

  bool _validate() {
    _errors.clear();
    final host = _host.text.trim();
    if (host.isEmpty) {
      _errors['host'] = 'Host is required.';
    } else if (Validators.sshHost(host) case final error?) {
      _errors['host'] = error;
    }
    final port = int.tryParse(_port.text.trim());
    if (port == null || Validators.port(port) != null) _errors['port'] = 'Port must be 1–65535.';
    final user = _user.text.trim();
    if (user.length > 255 || user.contains(RegExp(r'[\x00-\x1f]'))) {
      _errors['user'] = 'Use at most 255 printable characters.';
    }
    if (_password.text.isNotEmpty && user.isEmpty) _errors['user'] = 'A password needs a username.';
    setState(() {});
    return _errors.isEmpty;
  }

  Future<void> _save() async {
    if (_saving || !_validate()) return;
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final host = _host.text.trim();
      final name = _name.text.trim().isEmpty ? host : _name.text.trim();
      final user = _user.text.trim();
      var credentialId = _forgetPassword || user.isEmpty ? null : widget.existing?.credentialId;
      if (_password.text.isNotEmpty) {
        final credentials = ref.read(credentialsProvider).value ?? const [];
        final shared = credentials.where((c) => c.id == credentialId).firstOrNull;
        final saved = await ref
            .read(credentialVaultProvider)
            .savePassword(
              existingId: credentialId,
              label: shared?.label ?? 'Proxy: $name',
              username: shared?.username ?? user,
              password: _password.text,
            );
        credentialId = saved.id;
      }
      final proxy = NetworkProxy(
        id: widget.existing?.id ?? const Uuid().v4(),
        name: name,
        type: _type,
        host: host,
        port: int.parse(_port.text.trim()),
        username: user,
        credentialId: credentialId,
        remoteDns: _remoteDns,
        createdAt: widget.existing?.createdAt ?? now,
        updatedAt: now,
      );
      await ref.read(networkProxyRepositoryProvider).upsert(proxy);
      await ref
          .read(activityRecorderProvider)
          .record(
            ActivityCategory.configuration,
            widget.existing == null ? 'proxy_added' : 'proxy_updated',
            outcome: ActivityOutcome.success,
            summary: '${widget.existing == null ? 'Added' : 'Changed'} the proxy "${proxy.name}"',
            target: proxy.address,
          );
      if (mounted) Navigator.of(context).pop(proxy);
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Could not save');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: widget.existing == null ? 'New proxy' : 'Edit proxy',
      subtitle: widget.existing?.address,
      icon: LucideIcons.waypoints,
      width: 560,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _saving ? null : _save,
          leading: _saving ? const CircularProgressIndicator(size: 14) : null,
          child: const Text('Save'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldRow(
            children: [
              ProfileTextField(label: 'Name', controller: _name, placeholder: 'Defaults to the host'),
              LabeledField(
                label: 'Type',
                child: AppSelect<ProxyType>(
                  value: _type,
                  options: ProxyType.values,
                  label: (t) => t.label,
                  onChanged: (v) => setState(() {
                    final next = v ?? _type;
                    // Follow the type's usual port unless one was typed.
                    if (_port.text.trim() == '${_type.defaultPort}') _port.text = '${next.defaultPort}';
                    _type = next;
                  }),
                ),
              ),
            ],
          ),
          FieldRow(
            children: [
              ProfileTextField(
                label: 'Host',
                controller: _host,
                error: _errors['host'],
                placeholder: '127.0.0.1 or proxy.example.com',
                autofocus: widget.existing == null,
              ),
              ProfileTextField(label: 'Port', controller: _port, error: _errors['port'], number: true),
            ],
          ),
          ProfileTextField(
            label: 'Username',
            controller: _user,
            error: _errors['user'],
            help: 'Leave empty when the proxy needs no login.',
          ),
          LabeledField(
            label: _hasSavedPassword ? 'Change saved password' : 'Password',
            help: _type == ProxyType.http
                ? 'An HTTP proxy receives the password unencrypted; use one only on a network you trust. '
                      'Stored in ${PlatformInfo.credentialStoreName}.'
                : 'Stored in ${PlatformInfo.credentialStoreName}, never in the application database.',
            child: TextField(
              controller: _password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              features: const [InputFeature.passwordToggle()],
            ),
          ),
          if (_hasSavedPassword)
            ProfileCheckbox(
              label: 'Forget the saved password',
              value: _forgetPassword,
              onChanged: (v) => setState(() => _forgetPassword = v),
            ),
          if (_type == ProxyType.socks5) ...[
            ProfileCheckbox(
              label: 'Look up names on the proxy',
              value: _remoteDns,
              onChanged: (v) => setState(() => _remoteDns = v),
            ),
            const SizedBox(height: 2),
            const Text(
              'Keeps server names away from this computer\'s DNS, as Tor needs. Turn off only for a proxy that '
              'cannot resolve names.',
            ).xSmall().muted(),
          ],
        ],
      ),
    );
  }
}
