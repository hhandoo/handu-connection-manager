import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/security/validators.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/services/ssh_config_parser.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../credentials/credential_vault.dart';
import '../../credentials/ui/key_dialogs.dart';
import '../../ssh/ssh_target.dart';
import '../../ssh/ui/connection_test.dart';
import 'env_vars_editor.dart';
import 'group_values.dart';
import 'profile_fields.dart';

/// Create or edit a connection. Returns the saved profile.
Future<ConnectionProfile?> showConnectionEditor(
  BuildContext context,
  WidgetRef ref, {
  ConnectionProfile? existing,
  ConnectionProfile? template,
  String? groupId,
}) {
  return showAppDialog<ConnectionProfile>(
    context,
    (ctx) => ConnectionEditor(existing: existing, template: template, initialGroupId: groupId),
    dismissible: false,
  );
}

class ConnectionEditor extends ConsumerStatefulWidget {
  const ConnectionEditor({super.key, this.existing, this.template, this.initialGroupId});
  final ConnectionProfile? existing;

  /// Prefill for "duplicate" and quick-connect "save as profile".
  final ConnectionProfile? template;
  final String? initialGroupId;

  @override
  ConsumerState<ConnectionEditor> createState() => _ConnectionEditorState();
}

class _ConnectionEditorState extends ConsumerState<ConnectionEditor> {
  late final ConnectionProfile? _base = widget.existing ?? widget.template;
  late final _name = TextEditingController(text: _base?.name ?? '');
  late final _host = TextEditingController(text: _base?.host ?? '');
  late final _port = TextEditingController(text: '${_base?.port ?? ref.read(settingsProvider).defaultPort}');
  late final _user = TextEditingController(text: _base?.username ?? _defaultUser());
  late final _description = TextEditingController(text: _base?.description ?? '');
  late final _tags = TextEditingController(text: _base?.tags.join(', ') ?? '');
  late final _startup = TextEditingController(text: _base?.startupCommand ?? '');
  late final _timeout = TextEditingController(
    text: '${_base?.connectTimeoutSeconds ?? ref.read(settingsProvider).connectTimeoutSeconds}',
  );
  late final _keepAlive = TextEditingController(
    text: '${_base?.keepAliveSeconds ?? ref.read(settingsProvider).keepAliveSeconds}',
  );
  late final _proxyJump = TextEditingController(text: _base?.proxyJump ?? '');
  late final _metadata = TextEditingController(
    text: (_base?.metadata ?? const {}).entries.map((e) => '${e.key}=${e.value}').join('\n'),
  );
  final _password = TextEditingController();

  late AuthMethod _auth = _base?.authMethod ?? AuthMethod.password;
  late String? _groupId = _base?.groupId ?? widget.initialGroupId;
  late String? _credentialId = _base?.credentialId;
  late String? _keyId = _base?.keyId;
  late String? _jumpHostId = _base?.jumpHostId;
  late String? _proxyId = _base?.proxyId;
  late String? _terminalProfileId = _base?.terminalProfileId;
  late EnvironmentTag _env = _base?.environment ?? EnvironmentTag.none;
  late ExecutionPolicy _policy = _base?.executionPolicy ?? ExecutionPolicy.standard;
  late bool _favorite = _base?.favorite ?? false;
  late bool _compression = _base?.compression ?? ref.read(settingsProvider).compression;
  late AgentForwarding _forwarding = _base?.agentForwarding ?? AgentForwarding.off;
  late String? _agentKey = _base?.agentKeyFingerprint;
  late final Set<InheritableField> _inherits = {...?_base?.inheritedFields};
  late final _envVars = EnvVarsController(_carriedEnvVars());
  List<String> _envProblems = const [];
  bool _savePassword = true;
  bool _saving = false;
  final _errors = <String, String>{};

  /// Marks the field each error belongs to, so that Save can bring the first
  /// one into view: the form is long, and an error below the fold would
  /// otherwise leave Save looking dead.
  final _anchors = <String, GlobalKey>{};

  /// The error keys in the order their fields appear in the form.
  static const _fieldOrder = ['host', 'port', 'user', 'key', 'jump', 'timeout', 'keepAlive', 'env', 'metadata'];

  Widget _anchor(String errorKey, Widget child) => KeyedSubtree(
    key: _anchors.putIfAbsent(errorKey, () => GlobalKey(debugLabel: errorKey)),
    child: child,
  );

  /// Scrolls the first field with an error into view and puts the cursor in
  /// it when it is a text field.
  void _revealFirstError() {
    final first = _fieldOrder.where(_errors.containsKey).firstOrNull ?? _errors.keys.firstOrNull;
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

  String _defaultUser() {
    final d = ref.read(settingsProvider).defaultUsername;
    return d.isNotEmpty ? d : PlatformInfo.localUserName;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _host,
      _port,
      _user,
      _description,
      _tags,
      _startup,
      _timeout,
      _keepAlive,
      _proxyJump,
      _metadata,
    ]) {
      c.dispose();
    }
    _password.clear();
    _password.dispose();
    _envVars.dispose();
    super.dispose();
  }

  bool _validate() {
    _errors.clear();
    final host = _host.text.trim();
    if (host.isEmpty) {
      _errors['host'] = 'Host is required.';
    } else if (host.contains(' ') || host.contains('@')) {
      _errors['host'] = 'Enter only the host name or IP address (put the user in the Username field).';
    } else if (Validators.sshHost(host) case final error?) {
      _errors['host'] = error;
    }
    final port = int.tryParse(_port.text.trim());
    if (port == null || port < 1 || port > 65535) _errors['port'] = 'Port must be 1–65535.';
    if (_user.text.trim().isEmpty && !_inherits.contains(InheritableField.username)) {
      _errors['user'] = 'Username is required.';
    }
    final timeout = int.tryParse(_timeout.text.trim());
    if (timeout == null || timeout < 1 || timeout > 300) _errors['timeout'] = '1–300 seconds.';
    final ka = int.tryParse(_keepAlive.text.trim());
    if (ka == null || ka < 0 || ka > 3600) _errors['keepAlive'] = '0–3600 seconds (0 disables).';
    if (_auth == AuthMethod.publicKey && _keyId == null && !_inherits.contains(InheritableField.login)) {
      _errors['key'] = 'Select or import a private key.';
    }
    if (_proxyJump.text.trim().isNotEmpty && _jumpHostId != null) {
      _errors['jump'] = 'Use either a saved jump host or a ProxyJump string, not both.';
    }
    if (_proxyJump.text.trim().isNotEmpty) {
      try {
        final names = {for (final c in ref.read(connectionsProvider).value ?? const <ConnectionProfile>[]) c.name};
        if (JumpHop.parseList(_proxyJump.text.trim(), isSavedName: names.contains).isEmpty) {
          _errors['jump'] = 'Invalid ProxyJump value.';
        }
      } on Object {
        _errors['jump'] = 'Invalid ProxyJump value. Use [user@]host[:port][,…].';
      }
    }
    for (final line in _metadata.text.split('\n')) {
      if (line.trim().isNotEmpty && !line.contains('=')) {
        _errors['metadata'] = 'Use one key=value pair per line.';
        break;
      }
    }
    _envProblems = _envVars.validate();
    if (_envProblems.isNotEmpty) _errors['env'] = _envProblems.first;
    setState(() {});
    return _errors.isEmpty;
  }

  /// The variables to save. An edited connection keeps its own; a copy
  /// takes only the plain ones, as secret values belong to the original's
  /// id in the credential store.
  List<ConnectionEnvVar> _carriedEnvVars() {
    final base = _base;
    if (base == null) return const [];
    if (widget.existing != null) return base.envVars;
    return [
      for (final v in base.envVars.where((v) => !v.secret))
        ConnectionEnvVar.create(v.name, value: v.value, secret: false),
    ];
  }

  /// What a test connects to: the form as it is, saved or not. Jump hosts
  /// are resolved from the saved connections.
  Future<SshTarget?> _testTarget() async {
    if (!_validate()) {
      _revealFirstError();
      return null;
    }
    final now = DateTime.now();
    final draft = ConnectionProfile(
      id: widget.existing?.id ?? 'draft',
      name: _name.text.trim().isEmpty ? _host.text.trim() : _name.text.trim(),
      host: _host.text.trim(),
      port: int.parse(_port.text.trim()),
      username: _user.text.trim(),
      authMethod: _auth,
      credentialId: _auth == AuthMethod.password || _auth == AuthMethod.keyboardInteractive ? _credentialId : null,
      keyId: _auth == AuthMethod.publicKey ? _keyId : null,
      connectTimeoutSeconds: int.parse(_timeout.text.trim()),
      keepAliveSeconds: int.parse(_keepAlive.text.trim()),
      jumpHostId: _jumpHostId,
      proxyJump: _proxyJump.text.trim(),
      groupId: _groupId,
      proxyId: _proxyId,
      agentKeyFingerprint: _agentKey,
      inheritedFields: _inherits,
      createdAt: now,
      updatedAt: now,
    );
    return ref.read(targetResolverProvider).resolve(draft, ref.read(settingsProvider));
  }

  /// The group (or app) value of [field] when the connection takes it,
  /// else [own].
  T _effective<T>(InheritableField field, T own, T Function(GroupDefaults d) groupValue, T appValue) {
    if (!_inherits.contains(field)) return own;
    final from = _groupFor(field);
    return from == null ? appValue : groupValue(from.defaults);
  }

  ({ConnectionGroup group, GroupDefaults defaults})? _groupFor(InheritableField field) => groupSetting(
    field,
    _groupId,
    groups: ref.read(groupsProvider).value ?? const [],
    defaults: ref.read(groupSettingsProvider).value ?? const [],
  );

  /// Agent forwarding on a Production server lets anyone with root there use
  /// the user's keys: turning it on asks first.
  Future<bool> _confirmForwarding() async {
    final env = _effective(InheritableField.environment, _env, (d) => d.environment!, EnvironmentTag.none);
    final forwarding = _effective(
      InheritableField.agentForwarding,
      _forwarding,
      (d) => d.agentForwarding!,
      AgentForwarding.off,
    );
    if (env != EnvironmentTag.production || forwarding == AgentForwarding.off) return true;
    final before = widget.existing;
    if (before != null &&
        before.environment == EnvironmentTag.production &&
        !forwarding.allowsMoreThan(before.agentForwarding) &&
        !before.inheritedFields.contains(InheritableField.agentForwarding)) {
      return true;
    }
    return confirmDialog(
      context,
      title: 'Forward your SSH agent to a Production server?',
      message:
          'While connected, anyone with root on this server can use the keys in your agent to log in to other '
          'servers as you. ${forwarding == AgentForwarding.ask ? 'You will be asked before each key is used.' : 'They will not be asked about.'}',
      confirmLabel: 'Forward the agent',
      destructive: true,
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_validate()) {
      _revealFirstError();
      return;
    }
    if (!await _confirmForwarding() || !mounted) return;
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final id = widget.existing?.id ?? const Uuid().v4();
      // Secret values go to the credential store under this connection's id;
      // the database gets the variables with those values empty.
      final entered = _envVars.value;
      final envVars = SecretScope.isUsableId(id)
          ? await ref
                .read(credentialVaultProvider)
                .saveEnvVars(SecretScope.connection(id), entered, previous: widget.existing?.envVars ?? const [])
          : [for (final v in entered.where((v) => !v.secret)) v];
      final name = _name.text.trim().isEmpty ? _host.text.trim() : _name.text.trim();
      var credentialId = _auth == AuthMethod.password || _auth == AuthMethod.keyboardInteractive ? _credentialId : null;
      if (_auth == AuthMethod.password && _password.text.isNotEmpty && _savePassword) {
        // A saved credential may be shared: change its secret, not its name.
        final shared = (ref.read(credentialsProvider).value ?? const []).where((c) => c.id == credentialId).firstOrNull;
        final cred = await ref
            .read(credentialVaultProvider)
            .savePassword(
              existingId: credentialId,
              label: shared?.label ?? name,
              username: shared?.username ?? _user.text.trim(),
              password: _password.text,
            );
        credentialId = cred.id;
      }
      final metadata = <String, String>{
        for (final line in _metadata.text.split('\n'))
          if (line.contains('='))
            line.substring(0, line.indexOf('=')).trim(): line.substring(line.indexOf('=') + 1).trim(),
      }..removeWhere((k, _) => k.isEmpty);
      final profile = ConnectionProfile(
        id: id,
        name: name,
        host: _host.text.trim(),
        port: int.parse(_port.text.trim()),
        username: _user.text.trim(),
        description: _description.text.trim(),
        groupId: _groupId,
        tags: _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toSet().toList(),
        authMethod: _auth,
        credentialId: credentialId,
        keyId: _auth == AuthMethod.publicKey ? _keyId : null,
        terminalProfileId: _terminalProfileId,
        startupCommand: _startup.text.trim(),
        connectTimeoutSeconds: int.parse(_timeout.text.trim()),
        keepAliveSeconds: int.parse(_keepAlive.text.trim()),
        compression: _compression,
        jumpHostId: _jumpHostId,
        proxyJump: _proxyJump.text.trim(),
        environment: _env,
        executionPolicy: _policy,
        metadata: metadata,
        favorite: _favorite,
        sortOrder: widget.existing?.sortOrder ?? 0,
        createdAt: widget.existing?.createdAt ?? now,
        updatedAt: now,
        lastConnectedAt: widget.existing?.lastConnectedAt,
        connectCount: widget.existing?.connectCount ?? 0,
        agentForwarding: _forwarding,
        proxyId: _proxyId,
        envVars: envVars,
        agentKeyFingerprint: _auth == AuthMethod.agent || _inherits.contains(InheritableField.login) ? _agentKey : null,
        inheritedFields: {..._inherits},
      );
      if (_jumpHostId != null) {
        // Refuse cycles (A jumps via B which jumps via A).
        final all = {for (final c in await ref.read(connectionRepositoryProvider).getAll()) c.id: c}
          ..[profile.id] = profile;
        final seen = <String>{profile.id};
        String? cur = _jumpHostId;
        while (cur != null) {
          if (!seen.add(cur)) {
            setState(() => _errors['jump'] = 'This jump host chain loops back to this connection.');
            _revealFirstError();
            return;
          }
          cur = all[cur]?.jumpHostId;
        }
      }
      await ref.read(connectionRepositoryProvider).upsert(profile);
      await ref
          .read(activityRecorderProvider)
          .record(
            ActivityCategory.configuration,
            widget.existing == null ? 'connection_added' : 'connection_updated',
            outcome: ActivityOutcome.success,
            summary: '${widget.existing == null ? 'Added' : 'Changed'} the connection "${profile.name}"',
            connectionId: profile.id,
            target: profile.displayAddress,
            // Names only: values may be secrets.
            details: {
              if (profile.agentForwarding != AgentForwarding.off) 'agentForwarding': profile.agentForwarding.name,
              if (profile.envVars.isNotEmpty) 'variables': profile.envVars.map((v) => v.name).join(','),
            },
          );
      if (mounted) Navigator.of(context).pop(profile);
    } on Object catch (e) {
      if (mounted) showError(context, e, title: 'Could not save');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _section(ProfileSection section) => FormSection(section.title);

  Widget _field(
    String label,
    TextEditingController c, {
    String? errorKey,
    String? placeholder,
    String? help,
    bool mono = false,
    bool number = false,
    int? maxLines = 1,
    bool autofocus = false,
  }) {
    final field = ProfileTextField(
      label: label,
      controller: c,
      error: _errors[errorKey],
      placeholder: placeholder,
      help: help,
      mono: mono,
      number: number,
      maxLines: maxLines,
      autofocus: autofocus,
    );
    return errorKey == null ? field : _anchor(errorKey, field);
  }

  /// A bare text input, for rows whose label an [InheritableRow] draws.
  Widget _input(
    TextEditingController c, {
    String? errorKey,
    bool number = false,
    bool mono = false,
    String? placeholder,
  }) => TextField(
    controller: c,
    autocorrect: false,
    enableSuggestions: false,
    keyboardType: number ? TextInputType.number : null,
    placeholder: placeholder == null ? null : Text(placeholder),
    style: mono ? const TextStyle(fontFamily: monoFont, fontSize: 14) : null,
    border: _errors[errorKey] != null ? Border.all(color: Theme.of(context).colorScheme.destructive) : null,
  );

  /// A row a group can set: the group's (or the app's) value while the
  /// connection takes it, else [child] with "Use group's value".
  Widget _inheritable(InheritableField field, String label, Widget child, {String? help, Widget? trailing}) {
    final from = _groupFor(field);
    final inherited = _inherits.contains(field);
    final Inheritance<Object?>? inheritance;
    if (from != null) {
      inheritance = Inheritance(
        groupName: GroupTree(ref.watch(groupsProvider).value ?? const []).path(from.group.id),
        value: null,
        valueLabel: groupValueLabel(field, from.defaults, _lookups()),
        inherited: inherited,
      );
    } else if (inherited) {
      inheritance = Inheritance(
        groupName: 'the app settings',
        value: null,
        valueLabel: appDefaultLabel(field, ref.watch(settingsProvider)),
        inherited: true,
      );
    } else {
      inheritance = null;
    }
    return InheritableRow<Object?>(
      key: ValueKey('inheritable-${field.name}'),
      label: label,
      help: help,
      trailing: trailing,
      inheritance: inheritance,
      onInheritChanged: (v) => setState(() => v ? _inherits.add(field) : _inherits.remove(field)),
      child: child,
    );
  }

  GroupValueLookups _lookups() => GroupValueLookups(
    keys: ref.watch(sshKeysProvider).value ?? const [],
    credentials: ref.watch(credentialsProvider).value ?? const [],
    connections: ref.watch(connectionsProvider).value ?? const [],
    proxies: ref.watch(networkProxiesProvider).value ?? const [],
    terminalProfiles: ref.watch(terminalProfilesProvider).value ?? const [],
  );

  @override
  Widget build(BuildContext context) {
    // Group values follow the group chosen in the form.
    ref
      ..watch(groupSettingsProvider)
      ..watch(groupsProvider);
    return AppDialog(
      title: widget.existing == null ? 'New SSH connection' : 'Edit SSH connection',
      subtitle: widget.existing?.displayAddress,
      icon: LucideIcons.server,
      width: 680,
      actions: [
        TestConnectionButton(target: _testTarget, password: () => _auth == AuthMethod.password ? _password.text : null),
        if (!Layout.isPhone(context)) const Spacer(),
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
          for (final section in ProfileSection.values) ...[
            _section(section),
            ...switch (section) {
              ProfileSection.general => _general(context),
              ProfileSection.login => _login(context),
              ProfileSection.route => _route(context),
              ProfileSection.session => _session(context),
              ProfileSection.safety => _safety(context),
              ProfileSection.advanced => _advanced(context),
            },
          ],
        ],
      ),
    );
  }

  /// Name, group, labels, and the address.
  List<Widget> _general(BuildContext context) {
    final groups = ref.watch(groupsProvider).value ?? const [];
    final tree = GroupTree(groups);
    final sortedGroups = [...groups]..sort((a, b) => tree.path(a.id).compareTo(tree.path(b.id)));
    final phone = Layout.isPhone(context);
    final host = _field(
      'Host',
      _host,
      errorKey: 'host',
      placeholder: 'server.example.com or 10.0.0.5',
      mono: true,
      // Typing can start at once (Ctrl+Shift+N); a phone keeps its keyboard
      // down until a field is chosen.
      autofocus: widget.existing == null && !Layout.isTouch(context),
    );
    return [
      if (phone) host,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!phone) ...[Expanded(flex: 5, child: host), const SizedBox(width: Space.md)],
          SizedBox(
            width: _groupFor(InheritableField.port) != null || _inherits.contains(InheritableField.port) ? 200 : 90,
            child: _anchor(
              'port',
              _inheritable(
                InheritableField.port,
                'Port',
                _input(_port, errorKey: 'port', number: true, mono: true),
                help: _errors['port'],
              ),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            flex: 3,
            child: _anchor(
              'user',
              _inheritable(
                InheritableField.username,
                'Username',
                _input(_user, errorKey: 'user', mono: true),
                help: _errors['user'],
              ),
            ),
          ),
        ],
      ),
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
      FieldRow(
        children: [
          _field('Tags', _tags, placeholder: 'web, eu-west, docker', help: 'Comma separated'),
          _inheritable(
            InheritableField.environment,
            'Environment',
            AppSelect<EnvironmentTag>(
              value: _env,
              options: EnvironmentTag.values,
              label: (e) => e == EnvironmentTag.none ? 'Not set' : e.label,
              icon: (e) => StatusDot(color: AppTheme.environmentColor(e.name), size: 7),
              onChanged: (v) => setState(() => _env = v ?? EnvironmentTag.none),
            ),
          ),
        ],
      ),
      _field('Description', _description, maxLines: 2),
      ProfileCheckbox(label: 'Favorite', value: _favorite, onChanged: (v) => setState(() => _favorite = v)),
    ];
  }

  /// How the connection proves who it is: one bundle a group can give.
  List<Widget> _login(BuildContext context) {
    final inherited = _inherits.contains(InheritableField.login);
    final effectiveMethod = _effective(InheritableField.login, _auth, (d) => d.authMethod!, AuthMethod.password);
    return [
      _inheritable(
        InheritableField.login,
        'Login',
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _ownLogin(context)),
        help: inherited ? null : 'The method, with its password or key.',
      ),
      if (effectiveMethod == AuthMethod.agent) _agentKeyPicker(),
    ];
  }

  /// Which agent key to offer: any, or only one (its certificates too).
  Widget _agentKeyPicker() {
    final agentKeys = ref.watch(agentKeysProvider).value ?? const [];
    final saved = ref.watch(sshKeysProvider).value ?? const <SshKeyMetadata>[];
    final labels = <String, String>{
      for (final k in saved)
        k.fingerprint: '${k.label}${k.source == SshKeySource.securityKey ? ' (security key)' : ''}',
      for (final k in agentKeys)
        if (!k.isCertificate) k.fingerprint: k.comment.isEmpty ? k.fingerprint : k.comment,
    };
    final options = <String?>[null, ...labels.keys, if (_agentKey != null && !labels.containsKey(_agentKey)) _agentKey];
    return LabeledField(
      label: 'Agent key',
      help:
          'Offer only this key (and its certificates) from the agent, so the server sees no other key. '
          'A security key asks for a touch when it is used.',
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

  /// The connection's own login fields.
  List<Widget> _ownLogin(BuildContext context) {
    final creds = ref.watch(credentialsProvider).value ?? const [];
    final keys = ref.watch(sshKeysProvider).value ?? const [];
    return [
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
            ProfileCheckbox(
              label: 'Save this password',
              value: _savePassword,
              onChanged: (v) => setState(() => _savePassword = v),
            ),
        ],
      ],
      if (_auth == AuthMethod.publicKey)
        _anchor(
          'key',
          LabeledField(
            label: 'Private key',
            help:
                _errors['key'] ?? (keys.isEmpty ? 'No keys yet: import an existing key or generate a new one.' : null),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GhostButton(
                  size: ButtonSize.small,
                  onPressed: () async {
                    final k = await showImportKeyDialog(context, ref);
                    if (k != null) setState(() => _keyId = k.id);
                  },
                  child: const Text('Import key…'),
                ),
                GhostButton(
                  size: ButtonSize.small,
                  onPressed: () async {
                    final k = await showGenerateKeyDialog(context, ref);
                    if (k != null) setState(() => _keyId = k.id);
                  },
                  child: const Text('Generate key…'),
                ),
              ],
            ),
            child: AppSelect<String>(
              value: keys.any((k) => k.id == _keyId) ? _keyId : null,
              options: keys.map((k) => k.id).toList(),
              placeholder: 'Select a key',
              label: (id) {
                final k = keys.firstWhere((k) => k.id == id);
                final notes = [
                  k.algorithm,
                  if (k.encrypted) 'encrypted',
                  if (k.source == SshKeySource.securityKey) 'security key, through the agent',
                  if (k.hasCertificate) 'with certificate',
                ];
                return '${k.label} (${notes.join(', ')})';
              },
              onChanged: (v) => setState(() => _keyId = v),
            ),
          ),
        ),
      if (_auth == AuthMethod.agent)
        Text(
          !PlatformInfo.hasSshAgent
              ? 'ssh-agent is not available on Android. Choose a password or a saved key instead.'
              : PlatformInfo.isWindows
              ? 'Uses keys from the Windows OpenSSH agent (\\\\.\\pipe\\openssh-ssh-agent).'
              : 'Uses keys from the agent at SSH_AUTH_SOCK. Start ssh-agent and add keys with ssh-add.',
        ).xSmall().muted(),
    ];
  }

  /// How the connection reaches the server.
  List<Widget> _route(BuildContext context) {
    final profiles = (ref.watch(connectionsProvider).value ?? const [])
        .where((p) => p.id != widget.existing?.id)
        .toList();
    final proxies = ref.watch(networkProxiesProvider).value ?? const <NetworkProxy>[];
    final jumpRow = FieldRow(
      children: [
        LabeledField(
          label: 'Saved jump host',
          help: _errors['jump'],
          child: AppSelect<String?>(
            value: _jumpHostId,
            options: [null, ...profiles.map((p) => p.id)],
            label: (id) => id == null ? 'None' : (profiles.where((p) => p.id == id).firstOrNull?.name ?? 'Missing'),
            onChanged: (v) => setState(() => _jumpHostId = v),
          ),
        ),
        _field('Or a ProxyJump value', _proxyJump, placeholder: 'user@bastion:22,other', mono: true),
      ],
    );
    return [
      _anchor(
        'jump',
        _groupFor(InheritableField.jump) == null && !_inherits.contains(InheritableField.jump)
            ? jumpRow
            : _inheritable(InheritableField.jump, 'Jump', jumpRow),
      ),
      _inheritable(
        InheritableField.proxy,
        'Proxy',
        help: 'Reaches the server, or its first jump host, through a saved proxy. Add proxies in Settings → Network.',
        AppSelect<String?>(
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
      FieldRow(
        children: [
          _anchor(
            'timeout',
            _inheritable(
              InheritableField.connectTimeout,
              'Connect timeout (s)',
              _input(_timeout, errorKey: 'timeout', number: true),
              help: _errors['timeout'],
            ),
          ),
          _anchor(
            'keepAlive',
            _inheritable(
              InheritableField.keepAlive,
              'Keep-alive interval (s)',
              _input(_keepAlive, errorKey: 'keepAlive', number: true),
              help: _errors['keepAlive'] ?? '0 disables',
            ),
          ),
        ],
      ),
    ];
  }

  /// What happens once connected.
  List<Widget> _session(BuildContext context) {
    final termProfiles = ref.watch(terminalProfilesProvider).value ?? const [];
    // The error shade made for text: the bright red falls short as small
    // text on a dark card.
    final warning = StatusColors.text(StatusColors.error, Theme.of(context).brightness);
    return [
      _inheritable(
        InheritableField.terminalProfile,
        'Terminal profile',
        AppSelect<String?>(
          value: _terminalProfileId,
          options: [null, ...termProfiles.map((t) => t.id)],
          label: (id) =>
              id == null ? 'Default' : (termProfiles.where((t) => t.id == id).firstOrNull?.name ?? 'Default'),
          onChanged: (v) => setState(() => _terminalProfileId = v),
        ),
      ),
      _inheritable(
        InheritableField.startupCommand,
        'Startup command',
        _input(_startup, mono: true, placeholder: 'e.g. tmux new -A -s main'),
        help: 'Sent to the shell after it opens.',
      ),
      _anchor(
        'env',
        _inheritable(
          InheritableField.envVars,
          'Environment variables',
          help: _inherits.contains(InheritableField.envVars)
              ? 'The group\'s variables are sent too; a variable of this connection with the same name wins.'
              : null,
          EnvVarsEditor(controller: _envVars, problems: _envProblems),
        ),
      ),
      // Inherited variables merge with the connection's own: those stay editable.
      if (_inherits.contains(InheritableField.envVars))
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: EnvVarsEditor(controller: _envVars, problems: _envProblems),
        ),
      _inheritable(
        InheritableField.agentForwarding,
        'Agent forwarding',
        AppSelect<AgentForwarding>(
          value: _forwarding,
          options: PlatformInfo.hasSshAgent || _forwarding != AgentForwarding.off
              ? AgentForwarding.values
              : const [AgentForwarding.off],
          label: (f) => f.label,
          onChanged: (v) => setState(() => _forwarding = v ?? AgentForwarding.off),
        ),
      ),
      if (_effective(InheritableField.agentForwarding, _forwarding, (d) => d.agentForwarding!, AgentForwarding.off) !=
          AgentForwarding.off)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Text(
            'While connected, anyone with root on this server can use the keys in your agent to log in elsewhere '
            'as you. The server can list and use keys, never add or remove them. Each use is recorded in Activity. '
            'Turn it on only for servers you trust.',
            style: TextStyle(color: warning),
          ).xSmall(),
        ),
      _inheritable(
        InheritableField.compression,
        'Compression',
        ProfileCheckbox(
          label: 'Request compression',
          value: _compression,
          onChanged: (v) => setState(() => _compression = v),
        ),
      ),
      const SizedBox(height: 2),
      const Text(
        'The SSH library used does not implement zlib compression yet; the preference is saved and exported to ssh_config but has no effect on connections.',
      ).xSmall().muted(),
    ];
  }

  /// What the app may do on the server by itself.
  List<Widget> _safety(BuildContext context) => [
    _inheritable(
      InheritableField.executionPolicy,
      'Commands run without a terminal',
      AppSelect<ExecutionPolicy>(
        value: _policy,
        options: ExecutionPolicy.values,
        label: (p) => p.label,
        onChanged: (v) => setState(() => _policy = v ?? _policy),
      ),
    ),
    const SizedBox(height: 2),
    Text(
      '${_effective(InheritableField.executionPolicy, _policy, (d) => d.executionPolicy!, ExecutionPolicy.standard).description} It applies to every command the app runs for you without a terminal, '
      'such as server monitoring. What you type in a terminal is not affected.',
    ).xSmall().muted(),
  ];

  List<Widget> _advanced(BuildContext context) => [
    _field(
      'Custom fields',
      _metadata,
      errorKey: 'metadata',
      maxLines: 3,
      mono: true,
      placeholder: 'owner=platform-team\nticket=OPS-123',
    ),
  ];
}
