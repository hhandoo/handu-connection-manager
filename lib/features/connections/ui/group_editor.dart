import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../group_service.dart';
import 'env_vars_editor.dart';
import 'group_values.dart';
import 'profile_fields.dart';

/// Edit the settings [group] gives the connections inside it that take
/// them. Returns the saved settings.
Future<GroupDefaults?> showGroupEditor(BuildContext context, ConnectionGroup group) =>
    showAppDialog<GroupDefaults>(context, (_) => GroupEditor(group: group), dismissible: false);

/// The fields a group can set, and the risky ones: those are unticked when
/// existing connections are offered the group's settings.
const riskyGroupFields = {
  InheritableField.login,
  InheritableField.jump,
  InheritableField.proxy,
  InheritableField.agentForwarding,
  InheritableField.executionPolicy,
  InheritableField.startupCommand,
};

class GroupEditor extends ConsumerStatefulWidget {
  const GroupEditor({super.key, required this.group});
  final ConnectionGroup group;

  @override
  ConsumerState<GroupEditor> createState() => _GroupEditorState();
}

class _GroupEditorState extends ConsumerState<GroupEditor> {
  GroupDefaults? _before;
  bool _loaded = false;
  final _set = <InheritableField>{};

  final _user = TextEditingController();
  final _port = TextEditingController(text: '22');
  final _timeout = TextEditingController(text: '15');
  final _keepAlive = TextEditingController(text: '30');
  final _startup = TextEditingController();
  final _proxyJump = TextEditingController();
  AuthMethod _auth = AuthMethod.publicKey;
  String? _credentialId;
  String? _keyId;
  String? _jumpHostId;
  String? _proxyId;
  String? _terminalProfileId;
  bool _compression = false;
  AgentForwarding _forwarding = AgentForwarding.off;
  ExecutionPolicy _policy = ExecutionPolicy.standard;
  EnvironmentTag _env = EnvironmentTag.none;
  EnvVarsController _envVars = EnvVarsController(const []);
  List<String> _envProblems = const [];
  final _errors = <String, String>{};
  bool _saving = false;

  /// The error key of each row that can have one, in form order: Save
  /// brings the first row with an error into view.
  static const _errorKeys = {
    InheritableField.username: 'user',
    InheritableField.port: 'port',
    InheritableField.login: 'key',
    InheritableField.jump: 'jump',
    InheritableField.proxy: 'proxy',
    InheritableField.connectTimeout: 'timeout',
    InheritableField.keepAlive: 'keepAlive',
    InheritableField.envVars: 'env',
  };
  final _anchors = <String, GlobalKey>{};

  GlobalKey _anchorFor(String errorKey) => _anchors.putIfAbsent(errorKey, () => GlobalKey(debugLabel: errorKey));

  void _revealFirstError() {
    final first = [..._errorKeys.values, 'save'].where(_errors.containsKey).firstOrNull;
    if (first == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _anchors[first]?.currentContext;
      if (target == null || !target.mounted) return;
      final reduce = MediaQuery.maybeDisableAnimationsOf(target) ?? false;
      Scrollable.ensureVisible(
        target,
        alignment: 0.2,
        duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
      focusFirstTextField(target);
    });
  }

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _port.text = '${s.defaultPort}';
    _timeout.text = '${s.connectTimeoutSeconds}';
    _keepAlive.text = '${s.keepAliveSeconds}';
    _compression = s.compression;
    _load();
  }

  Future<void> _load() async {
    final d = await ref.read(groupSettingsRepositoryProvider).get(widget.group.id);
    if (!mounted) return;
    setState(() {
      _before = d;
      _loaded = true;
      if (d == null) return;
      for (final f in InheritableField.values) {
        if (d.sets(f)) _set.add(f);
      }
      _user.text = d.username ?? _user.text;
      if (d.port != null) _port.text = '${d.port}';
      if (d.connectTimeoutSeconds != null) _timeout.text = '${d.connectTimeoutSeconds}';
      if (d.keepAliveSeconds != null) _keepAlive.text = '${d.keepAliveSeconds}';
      _startup.text = d.startupCommand ?? '';
      _proxyJump.text = d.proxyJump ?? '';
      _auth = d.authMethod ?? _auth;
      _credentialId = d.credentialId;
      _keyId = d.keyId;
      _jumpHostId = d.jumpHostId;
      _proxyId = d.proxyId;
      _terminalProfileId = d.terminalProfileId;
      _compression = d.compression ?? _compression;
      _forwarding = d.agentForwarding ?? _forwarding;
      _policy = d.executionPolicy ?? _policy;
      _env = d.environment ?? _env;
      _envVars.dispose();
      _envVars = EnvVarsController(d.envVars ?? const []);
    });
  }

  @override
  void dispose() {
    for (final c in [_user, _port, _timeout, _keepAlive, _startup, _proxyJump]) {
      c.dispose();
    }
    _envVars.dispose();
    super.dispose();
  }

  bool _validate() {
    _errors.clear();
    int? number(TextEditingController c, String key, int min, int max, String message) {
      final v = int.tryParse(c.text.trim());
      if (v == null || v < min || v > max) _errors[key] = message;
      return v;
    }

    if (_set.contains(InheritableField.username) && _user.text.trim().isEmpty) {
      _errors['user'] = 'Enter a username, or leave it to the parent.';
    }
    if (_set.contains(InheritableField.port)) number(_port, 'port', 1, 65535, 'Port must be 1–65535.');
    if (_set.contains(InheritableField.connectTimeout)) number(_timeout, 'timeout', 1, 300, '1–300 seconds.');
    if (_set.contains(InheritableField.keepAlive)) number(_keepAlive, 'keepAlive', 0, 3600, '0–3600 seconds.');
    if (_set.contains(InheritableField.login) && _auth == AuthMethod.publicKey && _keyId == null) {
      _errors['key'] = 'Select a key.';
    }
    if (_set.contains(InheritableField.jump) && _jumpHostId != null && _proxyJump.text.trim().isNotEmpty) {
      _errors['jump'] = 'Use either a saved jump host or a ProxyJump string, not both.';
    }
    if (_set.contains(InheritableField.proxy) && _proxyId == null) {
      _errors['proxy'] = 'Choose a proxy, or leave it to the parent.';
    }
    _envProblems = _set.contains(InheritableField.envVars) ? _envVars.validate() : const [];
    if (_envProblems.isNotEmpty) _errors['env'] = _envProblems.first;
    setState(() {});
    return _errors.isEmpty;
  }

  GroupDefaults _defaults() {
    bool on(InheritableField f) => _set.contains(f);
    return GroupDefaults(
      groupId: widget.group.id,
      username: on(InheritableField.username) ? _user.text.trim() : null,
      port: on(InheritableField.port) ? int.parse(_port.text.trim()) : null,
      authMethod: on(InheritableField.login) ? _auth : null,
      credentialId: on(InheritableField.login) && _auth != AuthMethod.publicKey && _auth != AuthMethod.agent
          ? _credentialId
          : null,
      keyId: on(InheritableField.login) && _auth == AuthMethod.publicKey ? _keyId : null,
      jumpHostId: on(InheritableField.jump) ? _jumpHostId : null,
      // Set but empty means "no jump host": it does not fall through.
      proxyJump: on(InheritableField.jump) ? (_jumpHostId != null ? '' : _proxyJump.text.trim()) : null,
      proxyId: on(InheritableField.proxy) ? _proxyId : null,
      connectTimeoutSeconds: on(InheritableField.connectTimeout) ? int.parse(_timeout.text.trim()) : null,
      keepAliveSeconds: on(InheritableField.keepAlive) ? int.parse(_keepAlive.text.trim()) : null,
      compression: on(InheritableField.compression) ? _compression : null,
      terminalProfileId: on(InheritableField.terminalProfile) ? _terminalProfileId : null,
      startupCommand: on(InheritableField.startupCommand) ? _startup.text.trim() : null,
      envVars: on(InheritableField.envVars) ? _envVars.value : null,
      agentForwarding: on(InheritableField.agentForwarding) ? _forwarding : null,
      executionPolicy: on(InheritableField.executionPolicy) ? _policy : null,
      environment: on(InheritableField.environment) ? _env : null,
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_validate()) {
      _revealFirstError();
      return;
    }
    final defaults = _defaults();
    final app = ref.read(settingsProvider);
    final service = ref.read(groupServiceProvider);
    setState(() => _saving = true);
    try {
      final saving = defaults;
      final impact = await service.previewImpact(_before, saving, app);
      if (impact.isNotEmpty && mounted) {
        final ok = await confirmDialog(
          context,
          title:
              'This changes how ${plural(_count(impact), 'connection')} ${_count(impact) == 1 ? 'behaves' : 'behave'}',
          message: [
            for (final i in impact)
              '${i.message} (${i.connections.take(4).join(', ')}${i.connections.length > 4 ? ' and ${i.connections.length - 4} more' : ''})',
          ].join('\n'),
          confirmLabel: 'Save anyway',
          destructive: true,
        );
        if (!ok) return;
      }
      final saved = await service.save(saving, app, previous: _before);
      if (mounted) Navigator.of(context).pop(saved);
    } on AppException catch (e) {
      if (mounted) {
        setState(() => _errors['save'] = e.message);
        _revealFirstError();
      }
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Could not save');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static int _count(List<GroupImpact> impact) => {for (final i in impact) ...i.connections}.length;

  /// "Make existing connections use these settings…": an opt-in checklist,
  /// risky fields unticked.
  Future<void> _applyToExisting() async {
    final members = await ref.read(groupServiceProvider).members(widget.group.id);
    if (!mounted) return;
    final saved = _before;
    if (saved == null || saved.isEmpty) {
      showInfo(context, 'Save some settings for this group first.');
      return;
    }
    final offered = [
      for (final f in InheritableField.values)
        if (saved.sets(f)) f,
    ];
    final chosen = await showAppDialog<Set<InheritableField>>(
      context,
      (_) => _ApplyDialog(group: widget.group, members: members, fields: offered),
    );
    if (chosen == null || chosen.isEmpty || !mounted) return;
    final n = await guarded(
      context,
      () => ref.read(groupServiceProvider).applyToExisting(members.map((c) => c.id), chosen),
    );
    if (n != null && mounted) {
      showSuccess(context, '${plural(n, 'connection')} now ${n == 1 ? 'uses' : 'use'} these settings');
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsProvider).value ?? const <ConnectionGroup>[];
    final tree = GroupTree(groups);
    return AppDialog(
      title: 'Group settings: ${tree.path(widget.group.id)}',
      subtitle: 'Connections in this group, and its subgroups, that take a setting from their group use these.',
      icon: LucideIcons.folderCog,
      width: 680,
      actions: [
        GhostButton(
          onPressed: _loaded ? _applyToExisting : null,
          child: const Text('Make existing connections use these settings…'),
        ),
        const Spacer(),
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _saving || !_loaded ? null : _save,
          leading: _saving ? const CircularProgressIndicator(size: 14) : null,
          child: const Text('Save'),
        ),
      ],
      child: !_loaded
          ? const Padding(
              padding: EdgeInsets.all(Space.lg),
              child: Center(child: CircularProgressIndicator()),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'A setting left to the parent comes from the parent group, or from the app settings at the top. '
                  'Existing connections keep their own values until they choose a group value (in their editor, or '
                  'with "Make existing connections use these settings…"). SFTP servers never use group settings.',
                ).xSmall().muted(),
                const SizedBox(height: Space.md),
                const FormSection('Login'),
                _row(InheritableField.username, 'Username', _input(_user, 'user', mono: true), help: _errors['user']),
                _row(
                  InheritableField.port,
                  'Port',
                  _input(_port, 'port', number: true, mono: true),
                  help: _errors['port'],
                ),
                _row(InheritableField.login, 'Login', _login(), help: _errors['key']),
                const FormSection('Route'),
                _row(InheritableField.jump, 'Jump', _jump(), help: _errors['jump']),
                _row(InheritableField.proxy, 'Proxy', _proxy(), help: _errors['proxy']),
                const FormSection('Session'),
                _row(
                  InheritableField.connectTimeout,
                  'Connect timeout (s)',
                  _input(_timeout, 'timeout', number: true),
                  help: _errors['timeout'],
                ),
                _row(
                  InheritableField.keepAlive,
                  'Keep-alive interval (s)',
                  _input(_keepAlive, 'keepAlive', number: true),
                  help: _errors['keepAlive'] ?? '0 disables',
                ),
                _row(
                  InheritableField.compression,
                  'Compression',
                  ProfileCheckbox(
                    label: 'Request compression',
                    value: _compression,
                    onChanged: (v) => setState(() => _compression = v),
                  ),
                ),
                _row(InheritableField.terminalProfile, 'Terminal profile', _terminalProfile()),
                _row(
                  InheritableField.startupCommand,
                  'Startup command',
                  _input(_startup, 'startup', mono: true),
                  help: 'Sent to the shell after it opens.',
                ),
                _row(
                  InheritableField.envVars,
                  'Environment variables',
                  EnvVarsEditor(controller: _envVars, problems: _envProblems),
                  help: 'Merged with each connection\'s own; a connection\'s variable of the same name wins.',
                ),
                _row(InheritableField.agentForwarding, 'Agent forwarding', _forwardingSelect()),
                const FormSection('Safety'),
                _row(InheritableField.executionPolicy, 'Commands run without a terminal', _policySelect()),
                _row(InheritableField.environment, 'Environment', _environmentSelect()),
                if (_errors['save'] case final error?)
                  KeyedSubtree(
                    key: _anchorFor('save'),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        error,
                        style: TextStyle(color: StatusColors.text(StatusColors.error, Theme.of(context).brightness)),
                      ).small(),
                    ),
                  ),
              ],
            ),
    );
  }

  /// A setting the group sets, or leaves to its parent (shown with the
  /// parent's value).
  Widget _row(InheritableField field, String label, Widget child, {String? help}) {
    final groups = ref.watch(groupsProvider).value ?? const <ConnectionGroup>[];
    final parent = groupSetting(
      field,
      widget.group.parentId,
      groups: groups,
      defaults: ref.watch(groupSettingsProvider).value ?? const [],
    );
    final from = parent == null
        ? Inheritance<Object?>(
            groupName: 'the app settings',
            value: null,
            valueLabel: appDefaultLabel(field, ref.watch(settingsProvider)),
            inherited: !_set.contains(field),
          )
        : Inheritance<Object?>(
            groupName: GroupTree(groups).path(parent.group.id),
            value: null,
            valueLabel: groupValueLabel(field, parent.defaults, _lookups()),
            inherited: !_set.contains(field),
          );
    // A reference this group set that was deleted since: shown, with why.
    String? note;
    if (_set.contains(field) && _before != null) {
      final label = groupValueLabel(field, _before!, _lookups());
      if (label.contains('deleted')) {
        note = 'Not set: ${label.toLowerCase()}. Choose another, or leave it to the parent.';
      }
    }
    final row = InheritableRow<Object?>(
      key: ValueKey('group-${field.name}'),
      label: label,
      help: note ?? help,
      inheritance: from,
      inheritLabel: 'Leave to the parent',
      onInheritChanged: (inherit) => setState(() => inherit ? _set.remove(field) : _set.add(field)),
      child: child,
    );
    final errorKey = _errorKeys[field];
    return errorKey == null ? row : KeyedSubtree(key: _anchorFor(errorKey), child: row);
  }

  GroupValueLookups _lookups() => GroupValueLookups(
    keys: ref.watch(sshKeysProvider).value ?? const [],
    credentials: ref.watch(credentialsProvider).value ?? const [],
    connections: ref.watch(connectionsProvider).value ?? const [],
    proxies: ref.watch(networkProxiesProvider).value ?? const [],
    terminalProfiles: ref.watch(terminalProfilesProvider).value ?? const [],
  );

  Widget _input(TextEditingController c, String key, {bool number = false, bool mono = false}) => TextField(
    controller: c,
    autocorrect: false,
    enableSuggestions: false,
    keyboardType: number ? TextInputType.number : null,
    style: mono ? const TextStyle(fontFamily: monoFont, fontSize: 14) : null,
    border: _errors[key] != null ? Border.all(color: Theme.of(context).colorScheme.destructive) : null,
  );

  Widget _login() {
    final creds = ref.watch(credentialsProvider).value ?? const [];
    final keys = ref.watch(sshKeysProvider).value ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSelect<AuthMethod>(
          value: _auth,
          options: AuthMethod.available(includeAgent: PlatformInfo.hasSshAgent || _auth == AuthMethod.agent),
          label: (a) => a.label,
          onChanged: (v) => setState(() => _auth = v ?? _auth),
        ),
        const SizedBox(height: Space.sm),
        if (_auth == AuthMethod.password || _auth == AuthMethod.keyboardInteractive)
          AppSelect<String?>(
            value: _credentialId,
            options: [null, ...creds.map((c) => c.id)],
            label: (id) => id == null
                ? 'Ask every time'
                : creds.where((c) => c.id == id).map((c) => 'Saved as ${c.label}').firstOrNull ?? 'Missing credential',
            onChanged: (v) => setState(() => _credentialId = v),
          ),
        if (_auth == AuthMethod.publicKey)
          AppSelect<String>(
            value: keys.any((k) => k.id == _keyId) ? _keyId : null,
            options: keys.map((k) => k.id).toList(),
            placeholder: 'Select a key',
            label: (id) => keys.where((k) => k.id == id).map((k) => '${k.label} (${k.algorithm})').first,
            onChanged: (v) => setState(() => _keyId = v),
          ),
      ],
    );
  }

  Widget _jump() {
    final profiles = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSelect<String?>(
          value: _jumpHostId,
          options: [null, ...profiles.map((p) => p.id)],
          label: (id) => id == null
              ? 'No saved jump host'
              : profiles.where((p) => p.id == id).firstOrNull?.name ?? 'Missing connection',
          onChanged: (v) => setState(() => _jumpHostId = v),
        ),
        const SizedBox(height: Space.sm),
        TextField(
          controller: _proxyJump,
          autocorrect: false,
          enableSuggestions: false,
          enabled: _jumpHostId == null,
          placeholder: const Text('Or a ProxyJump value: user@bastion:22'),
          style: const TextStyle(fontFamily: monoFont, fontSize: 14),
        ),
      ],
    );
  }

  Widget _proxy() {
    final proxies = ref.watch(networkProxiesProvider).value ?? const <NetworkProxy>[];
    return AppSelect<String?>(
      value: _proxyId,
      options: proxies.map((p) => p.id).toList(),
      placeholder: 'Select a proxy',
      label: (id) => id == null
          ? 'Select a proxy'
          : proxies.where((p) => p.id == id).map((p) => '${p.name} (${p.address})').firstOrNull ?? 'Missing proxy',
      onChanged: (v) => setState(() => _proxyId = v),
    );
  }

  Widget _terminalProfile() {
    final profiles = ref.watch(terminalProfilesProvider).value ?? const <TerminalProfile>[];
    return AppSelect<String?>(
      value: _terminalProfileId,
      options: [null, ...profiles.map((t) => t.id)],
      label: (id) => id == null ? 'Default' : profiles.where((t) => t.id == id).firstOrNull?.name ?? 'Default',
      onChanged: (v) => setState(() => _terminalProfileId = v),
    );
  }

  Widget _forwardingSelect() => AppSelect<AgentForwarding>(
    value: _forwarding,
    options: AgentForwarding.values,
    label: (f) => f.label,
    onChanged: (v) => setState(() => _forwarding = v ?? AgentForwarding.off),
  );

  Widget _policySelect() => AppSelect<ExecutionPolicy>(
    value: _policy,
    options: ExecutionPolicy.values,
    label: (p) => p.label,
    onChanged: (v) => setState(() => _policy = v ?? _policy),
  );

  Widget _environmentSelect() => AppSelect<EnvironmentTag>(
    value: _env,
    options: EnvironmentTag.values,
    label: (e) => e == EnvironmentTag.none ? 'Not set' : e.label,
    icon: (e) => StatusDot(color: AppTheme.environmentColor(e.name), size: 7),
    onChanged: (v) => setState(() => _env = v ?? EnvironmentTag.none),
  );
}

class _ApplyDialog extends StatefulWidget {
  const _ApplyDialog({required this.group, required this.members, required this.fields});
  final ConnectionGroup group;
  final List<ConnectionProfile> members;
  final List<InheritableField> fields;

  @override
  State<_ApplyDialog> createState() => _ApplyDialogState();
}

class _ApplyDialogState extends State<_ApplyDialog> {
  late final _chosen = {
    for (final f in widget.fields)
      if (!riskyGroupFields.contains(f)) f,
  };

  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Make existing connections use these settings',
    icon: LucideIcons.folderCog,
    actions: [
      OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      PrimaryButton(
        onPressed: _chosen.isEmpty || widget.members.isEmpty ? null : () => Navigator.of(context).pop({..._chosen}),
        child: Text('Apply to ${plural(widget.members.length, 'connection')}'),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.members.isEmpty
              ? 'No connection is in this group.'
              : '${widget.members.length == 1 ? 'The connection' : 'The ${widget.members.length} connections'} in "${widget.group.name}" and its subgroups will take the '
                    'ticked settings from their group. Their own values stay saved, for when they stop.',
        ).small(),
        const SizedBox(height: Space.sm),
        const Text(
          'Login, route, agent forwarding, command policy and startup command change what is sent to servers: '
          'they are unticked until you tick them.',
        ).xSmall().muted(),
        const SizedBox(height: Space.md),
        for (final f in widget.fields)
          ProfileCheckbox(
            label: '${f.label}${riskyGroupFields.contains(f) ? ' (changes what servers see)' : ''}',
            value: _chosen.contains(f),
            onChanged: (v) => setState(() => v ? _chosen.add(f) : _chosen.remove(f)),
          ),
      ],
    ),
  );
}

/// Asks how to delete [group]: returns whether its connections keep the
/// values they took from it (the default), or null when cancelled.
Future<bool?> showDeleteGroupDialog(BuildContext context, ConnectionGroup group) =>
    showAppDialog<bool>(context, (_) => DeleteGroupDialog(group: group));

class DeleteGroupDialog extends StatefulWidget {
  const DeleteGroupDialog({super.key, required this.group});
  final ConnectionGroup group;

  @override
  State<DeleteGroupDialog> createState() => _DeleteGroupDialogState();
}

class _DeleteGroupDialogState extends State<DeleteGroupDialog> {
  bool _keep = true;

  @override
  Widget build(BuildContext context) => AppDialog(
    title: 'Delete group "${widget.group.name}"?',
    // As every other confirmation of a deletion.
    icon: LucideIcons.triangleAlert,
    iconColor: Theme.of(context).colorScheme.destructive,
    actions: [
      OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      DestructiveButton(onPressed: () => Navigator.of(context).pop(_keep), child: const Text('Delete group')),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Subgroups and connections move up to the parent group. No connection is deleted.').small(),
        const SizedBox(height: Space.md),
        const Text('Connections that take settings from this group:').small().semiBold(),
        const SizedBox(height: Space.sm),
        RadioGroup<bool>(
          value: _keep,
          onChanged: (v) => setState(() => _keep = v),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RadioItem<bool>(
                key: ValueKey('delete-group-keep'),
                value: true,
                trailing: Text('Keep their current values'),
              ),
              SizedBox(height: Space.sm),
              RadioItem<bool>(
                key: ValueKey('delete-group-parent'),
                value: false,
                trailing: Text("Use the parent group's settings"),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// "1 connection", "3 connections".
