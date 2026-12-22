import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/security/path_guard.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../credentials/ui/key_dialogs.dart';
import '../../ssh/ssh_target.dart';
import '../../ssh/ui/connection_test.dart';

/// Creates or edits a saved SFTP server. Returns the saved record.
///
/// [template] prefills a new record, for example from an SSH connection;
/// the result is still a record of its own.
Future<SftpProfile?> showSftpEditor(
  BuildContext context,
  WidgetRef ref, {
  SftpProfile? existing,
  SftpProfile? template,
  String? groupId,
}) => showAppDialog<SftpProfile>(
  context,
  (ctx) => SftpEditor(existing: existing, template: template, initialGroupId: groupId),
  dismissible: false,
);

class SftpEditor extends ConsumerStatefulWidget {
  const SftpEditor({super.key, this.existing, this.template, this.initialGroupId});
  final SftpProfile? existing;
  final SftpProfile? template;
  final String? initialGroupId;

  @override
  ConsumerState<SftpEditor> createState() => _SftpEditorState();
}

class _SftpEditorState extends ConsumerState<SftpEditor> {
  late final SftpProfile? _base = widget.existing ?? widget.template;
  late final AppSettings _defaults = ref.read(settingsProvider);
  late final _name = TextEditingController(text: _base?.name ?? '');
  late final _host = TextEditingController(text: _base?.host ?? '');
  late final _port = TextEditingController(text: '${_base?.port ?? _defaults.defaultPort}');
  late final _user = TextEditingController(text: _base?.username ?? _defaultUser());
  late final _description = TextEditingController(text: _base?.description ?? '');
  late final _tags = TextEditingController(text: _base?.tags.join(', ') ?? '');
  late final _timeout = TextEditingController(
    text: '${_base?.connectTimeoutSeconds ?? _defaults.connectTimeoutSeconds}',
  );
  late final _keepAlive = TextEditingController(text: '${_base?.keepAliveSeconds ?? _defaults.keepAliveSeconds}');
  late final _remotePath = TextEditingController(text: _base?.remotePath ?? '');
  late final _localPath = TextEditingController(text: _base?.localPath ?? '');
  final _password = TextEditingController();

  late AuthMethod _auth = _base?.authMethod ?? AuthMethod.password;
  late String? _groupId = _base?.groupId ?? widget.initialGroupId;
  late String? _credentialId = _base?.credentialId;
  late String? _keyId = _base?.keyId;
  late String? _jumpHostId = _base?.jumpHostId;
  late String? _proxyId = _base?.proxyId;
  late String? _agentKey = _base?.agentKeyFingerprint;
  late TransferConflictPolicy _conflict = _base?.conflictPolicy ?? _defaults.sftpConflictPolicy;
  late bool _preserveTimes = _base?.preserveTimestamps ?? _defaults.sftpPreserveTimestamps;
  late bool _showHidden = _base?.showHiddenFiles ?? _defaults.sftpShowHiddenFiles;
  late bool _favorite = _base?.favorite ?? false;
  bool _savePassword = true;
  bool _saving = false;
  final _errors = <String, String>{};

  String _defaultUser() =>
      _defaults.defaultUsername.isNotEmpty ? _defaults.defaultUsername : PlatformInfo.localUserName;

  @override
  void dispose() {
    for (final c in [_name, _host, _port, _user, _description, _tags, _timeout, _keepAlive, _remotePath, _localPath]) {
      c.dispose();
    }
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  bool _validate() {
    _errors.clear();
    final host = _host.text.trim();
    if (host.isEmpty) {
      _errors['host'] = 'Host is required.';
    } else if (host.contains(' ') || host.contains('@') || host.contains('/')) {
      _errors['host'] = 'Enter only the host name or IP address (put the user in the Username field).';
    }
    final port = int.tryParse(_port.text.trim());
    if (port == null || port < 1 || port > 65535) _errors['port'] = 'Port must be 1–65535.';
    if (_user.text.trim().isEmpty) _errors['user'] = 'Username is required.';
    final timeout = int.tryParse(_timeout.text.trim());
    if (timeout == null || timeout < 1 || timeout > 300) _errors['timeout'] = '1–300 seconds.';
    final ka = int.tryParse(_keepAlive.text.trim());
    if (ka == null || ka < 0 || ka > 3600) _errors['keepAlive'] = '0–3600 seconds (0 disables).';
    if (_auth == AuthMethod.publicKey && _keyId == null) _errors['key'] = 'Select or import a private key.';
    final remote = _remotePath.text.trim();
    if (remote.isNotEmpty && !remote.startsWith('/') && !remote.startsWith('~')) {
      _errors['remotePath'] = 'Use an absolute path such as /var/www, or leave empty.';
    }
    if (PathGuard.isNetworkPath(_localPath.text.trim())) {
      _errors['localPath'] = 'Use a folder on this computer, not a network path.';
    }
    setState(() {});
    return _errors.isEmpty;
  }

  /// The record as the form describes it, without saving a password.
  SftpProfile _profile({String? credentialId}) {
    final now = DateTime.now();
    final name = _name.text.trim().isEmpty ? _host.text.trim() : _name.text.trim();
    final usesPassword = _auth == AuthMethod.password || _auth == AuthMethod.keyboardInteractive;
    return SftpProfile(
      id: widget.existing?.id ?? const Uuid().v4(),
      name: name,
      host: _host.text.trim(),
      port: int.parse(_port.text.trim()),
      username: _user.text.trim(),
      description: _description.text.trim(),
      groupId: _groupId,
      tags: _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toSet().toList(),
      authMethod: _auth,
      credentialId: usesPassword ? (credentialId ?? _credentialId) : null,
      keyId: _auth == AuthMethod.publicKey ? _keyId : null,
      connectTimeoutSeconds: int.parse(_timeout.text.trim()),
      keepAliveSeconds: int.parse(_keepAlive.text.trim()),
      jumpHostId: _jumpHostId,
      proxyId: _proxyId,
      agentKeyFingerprint: _auth == AuthMethod.agent ? _agentKey : null,
      remotePath: _remotePath.text.trim(),
      localPath: _localPath.text.trim(),
      conflictPolicy: _conflict,
      preserveTimestamps: _preserveTimes,
      showHiddenFiles: _showHidden,
      favorite: _favorite,
      createdAt: widget.existing?.createdAt ?? now,
      updatedAt: now,
      lastConnectedAt: widget.existing?.lastConnectedAt,
      connectCount: widget.existing?.connectCount ?? 0,
    );
  }

  Future<SshTarget?> _testTarget() async {
    if (!_validate()) return null;
    return ref.read(targetResolverProvider).resolveSftp(_profile(), ref.read(settingsProvider));
  }

  Future<void> _save() async {
    if (_saving || !_validate()) return;
    setState(() => _saving = true);
    try {
      String? credentialId;
      if (_auth == AuthMethod.password && _password.text.isNotEmpty && _savePassword) {
        final shared = (ref.read(credentialsProvider).value ?? const [])
            .where((c) => c.id == _credentialId)
            .firstOrNull;
        final name = _name.text.trim().isEmpty ? _host.text.trim() : _name.text.trim();
        final cred = await ref
            .read(credentialVaultProvider)
            .savePassword(
              existingId: _credentialId,
              label: shared?.label ?? name,
              username: shared?.username ?? _user.text.trim(),
              password: _password.text,
            );
        credentialId = cred.id;
      }
      final profile = _profile(credentialId: credentialId);
      await ref.read(sftpProfileRepositoryProvider).upsert(profile);
      await ref
          .read(activityRecorderProvider)
          .record(
            ActivityCategory.configuration,
            widget.existing == null ? 'sftp_server_added' : 'sftp_server_updated',
            outcome: ActivityOutcome.success,
            summary: '${widget.existing == null ? 'Added' : 'Changed'} the SFTP server "${profile.name}"',
            target: profile.address,
          );
      if (mounted) Navigator.of(context).pop(profile);
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Could not save');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _section(String title) => FormSection(title);

  Widget _field(
    String label,
    TextEditingController c, {
    String? errorKey,
    String? placeholder,
    String? help,
    bool mono = false,
    bool number = false,
    int? maxLines = 1,
    Widget? trailing,
  }) => LabeledField(
    label: label,
    help: help,
    error: _errors[errorKey],
    trailing: trailing,
    child: TextField(
      controller: c,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: number ? TextInputType.number : null,
      placeholder: placeholder == null ? null : Text(placeholder),
      maxLines: maxLines,
      style: mono ? const TextStyle(fontFamily: monoFont, fontSize: TypeScale.body) : null,
      border: _errors.containsKey(errorKey) ? Border.all(color: Theme.of(context).colorScheme.destructive) : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsProvider).value ?? const [];
    final tree = GroupTree(groups);
    final creds = ref.watch(credentialsProvider).value ?? const [];
    final keys = ref.watch(sshKeysProvider).value ?? const [];
    final sshConnections = ref.watch(connectionsProvider).value ?? const [];
    final proxies = ref.watch(networkProxiesProvider).value ?? const <NetworkProxy>[];
    final sortedGroups = [...groups]..sort((a, b) => tree.path(a.id).compareTo(tree.path(b.id)));
    final phone = Layout.isPhone(context);
    final host = _field('Host', _host, errorKey: 'host', placeholder: 'files.example.com or 10.0.0.5', mono: true);

    return AppDialog(
      title: widget.existing == null ? 'New SFTP connection' : 'Edit SFTP connection',
      subtitle: widget.existing?.address,
      icon: LucideIcons.hardDrive,
      width: 680,
      actions: [
        TestConnectionButton(
          sftp: true,
          target: _testTarget,
          password: () => _auth == AuthMethod.password ? _password.text : null,
        ),
        if (!phone) const Spacer(),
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
          _section('General'),
          FieldRow(
            children: [
              _field('Name', _name, placeholder: 'Defaults to the host'),
              LabeledField(
                label: 'Group',
                child: AppSelect<String?>(
                  value: _groupId,
                  options: [null, ...sortedGroups.map((g) => g.id)],
                  label: (id) => id == null ? 'No group' : tree.path(id),
                  onChanged: (v) => setState(() => _groupId = v),
                ),
              ),
            ],
          ),
          _field('Tags', _tags, placeholder: 'backups, media', help: 'Comma separated'),
          _field('Description', _description, maxLines: 2),
          Checkbox(
            state: _favorite ? CheckboxState.checked : CheckboxState.unchecked,
            onChanged: (s) => setState(() => _favorite = s == CheckboxState.checked),
            trailing: Flexible(child: const Text('Favorite').small()),
          ),
          _section('Server'),
          if (phone) host,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!phone) ...[Expanded(flex: 5, child: host), const SizedBox(width: Space.md)],
              SizedBox(width: 90, child: _field('Port', _port, errorKey: 'port', number: true, mono: true)),
              const SizedBox(width: Space.md),
              Expanded(flex: 3, child: _field('Username', _user, errorKey: 'user', mono: true)),
            ],
          ),
          _section('Authentication'),
          LabeledField(
            label: 'Method',
            child: AppSelect<AuthMethod>(
              value: _auth,
              options: AuthMethod.available(includeAgent: PlatformInfo.hasSshAgent || _auth == AuthMethod.agent),
              label: (a) => a.label,
              onChanged: (v) => setState(() => _auth = v ?? AuthMethod.password),
            ),
          ),
          if (_auth == AuthMethod.password || _auth == AuthMethod.keyboardInteractive) ...[
            LabeledField(
              label: 'Saved password',
              help: 'Leave empty to be asked when connecting.',
              child: AppSelect<String?>(
                value: _credentialId,
                options: [null, ...creds.map((c) => c.id)],
                label: (id) {
                  if (id == null) return 'Ask every time';
                  final c = creds.where((c) => c.id == id).firstOrNull;
                  return c == null ? 'Missing credential' : '${c.label}${c.username.isEmpty ? '' : ' (${c.username})'}';
                },
                onChanged: (v) => setState(() => _credentialId = v),
              ),
            ),
            if (_auth == AuthMethod.password) ...[
              LabeledField(
                label: _credentialId == null ? 'Password' : 'Change saved password',
                help: 'Stored in ${PlatformInfo.credentialStoreName}, never in the application database.',
                child: TextField(
                  controller: _password,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  features: const [InputFeature.passwordToggle()],
                ),
              ),
              if (_credentialId == null)
                Checkbox(
                  state: _savePassword ? CheckboxState.checked : CheckboxState.unchecked,
                  onChanged: (s) => setState(() => _savePassword = s == CheckboxState.checked),
                  trailing: Flexible(child: const Text('Save this password').small()),
                ),
            ],
          ],
          if (_auth == AuthMethod.publicKey)
            LabeledField(
              label: 'Private key',
              help: keys.isEmpty
                  ? 'No keys yet: import a key file or generate a new one. A key passphrase is kept with the key.'
                  : 'A key passphrase is kept with the key in ${PlatformInfo.credentialStoreName}.',
              error: _errors['key'],
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GhostButton(
                    size: ButtonSize.small,
                    onPressed: () async {
                      final k = await showImportKeyDialog(context, ref);
                      if (k != null) setState(() => _keyId = k.id);
                    },
                    child: const Text('Import key file…'),
                  ),
                  GhostButton(
                    size: ButtonSize.small,
                    onPressed: () async {
                      final k = await showGenerateKeyDialog(context, ref);
                      if (k != null) setState(() => _keyId = k.id);
                    },
                    child: const Text('Generate…'),
                  ),
                ],
              ),
              child: AppSelect<String>(
                value: keys.any((k) => k.id == _keyId) ? _keyId : null,
                options: keys.map((k) => k.id).toList(),
                placeholder: 'Select a key',
                label: (id) {
                  final k = keys.firstWhere((k) => k.id == id);
                  return '${k.label} (${k.algorithm}${k.encrypted ? ', encrypted' : ''})';
                },
                onChanged: (v) => setState(() => _keyId = v),
              ),
            ),
          if (_auth == AuthMethod.agent) ...[
            Text(
              !PlatformInfo.hasSshAgent
                  ? 'ssh-agent is not available on Android. Choose a password or a saved key instead.'
                  : 'Uses keys from the running SSH agent.',
            ).xSmall().muted(),
            if (PlatformInfo.hasSshAgent || _agentKey != null) _agentKeyPicker(keys),
          ],
          _section('Transfer preferences'),
          FieldRow(
            children: [
              _field(
                'Remote start folder',
                _remotePath,
                errorKey: 'remotePath',
                mono: true,
                placeholder: 'Login folder',
              ),
              _field(
                'Local start folder',
                _localPath,
                errorKey: 'localPath',
                mono: true,
                placeholder: 'Home folder',
                trailing: PlatformInfo.isAndroid
                    ? null
                    : GhostButton(
                        size: ButtonSize.small,
                        onPressed: () async {
                          final dir = await pickFolder(title: 'Local start folder');
                          if (dir != null) setState(() => _localPath.text = dir);
                        },
                        child: const Text('Browse…'),
                      ),
              ),
            ],
          ),
          LabeledField(
            label: 'When a file already exists',
            child: AppSelect<TransferConflictPolicy>(
              value: _conflict,
              options: TransferConflictPolicy.values,
              label: (p) => p.label,
              onChanged: (v) => setState(() => _conflict = v ?? _conflict),
            ),
          ),
          Checkbox(
            state: _preserveTimes ? CheckboxState.checked : CheckboxState.unchecked,
            onChanged: (s) => setState(() => _preserveTimes = s == CheckboxState.checked),
            trailing: Flexible(child: const Text('Keep modification times').small()),
          ),
          Checkbox(
            state: _showHidden ? CheckboxState.checked : CheckboxState.unchecked,
            onChanged: (s) => setState(() => _showHidden = s == CheckboxState.checked),
            trailing: Flexible(child: const Text('Show hidden files').small()),
          ),
          _section('Advanced'),
          FieldRow(
            children: [
              _field('Connect timeout (s)', _timeout, errorKey: 'timeout', number: true),
              _field('Keep-alive interval (s)', _keepAlive, errorKey: 'keepAlive', number: true, help: '0 disables'),
            ],
          ),
          LabeledField(
            label: 'Reach through an SSH connection',
            help: 'Optional. The SSH connection is used as a jump host; it is not changed.',
            child: AppSelect<String?>(
              value: _jumpHostId,
              options: [null, ...sshConnections.map((p) => p.id)],
              label: (id) =>
                  id == null ? 'Direct' : (sshConnections.where((p) => p.id == id).firstOrNull?.name ?? 'Missing'),
              onChanged: (v) => setState(() => _jumpHostId = v),
            ),
          ),
          LabeledField(
            label: 'Proxy',
            help:
                'Reaches the server, or the SSH connection above, through a saved proxy. '
                'If the proxy fails the connection fails: it never goes direct. Add proxies in Settings, under Network.',
            child: AppSelect<String?>(
              value: _proxyId,
              options: [
                null,
                ...proxies.map((p) => p.id),
                // A proxy that no longer exists stays visible until changed.
                if (_proxyId != null && !proxies.any((p) => p.id == _proxyId)) _proxyId,
              ],
              label: (id) {
                if (id == null) return 'None (connect directly)';
                final p = proxies.where((p) => p.id == id).firstOrNull;
                return p == null ? 'Missing proxy' : '${p.name} (${p.address})';
              },
              onChanged: (v) => setState(() => _proxyId = v),
            ),
          ),
        ],
      ),
    );
  }

  /// Which agent key to offer: any, or only one (its certificates too).
  Widget _agentKeyPicker(List<SshKeyMetadata> saved) {
    final agentKeys = ref.watch(agentKeysProvider).value ?? const [];
    final labels = <String, String>{
      for (final k in saved)
        k.fingerprint: '${k.label}${k.source == SshKeySource.securityKey ? ' (security key)' : ''}',
      for (final k in agentKeys)
        if (!k.isCertificate) k.fingerprint: k.comment.isEmpty ? k.fingerprint : k.comment,
    };
    final options = <String?>[null, ...labels.keys, if (_agentKey != null && !labels.containsKey(_agentKey)) _agentKey];
    return LabeledField(
      label: 'Agent key',
      help: 'Offer only this key (and its certificates) from the agent, so the server sees no other key.',
      child: AppSelect<String?>(
        value: _agentKey,
        options: options,
        label: (fp) {
          if (fp == null) return 'Any key in the agent';
          final name = labels[fp];
          return name == null ? '$fp (not in the agent now)' : '$name ($fp)';
        },
        onChanged: (v) => setState(() => _agentKey = v),
      ),
    );
  }
}
