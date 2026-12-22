import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/external_tool.dart';
import '../../../core/platform/capabilities.dart';
import '../../../core/utilities/cancellation.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../cloud_import_plan.dart';
import '../cloud_import_service.dart';
import '../cloud_models.dart';
import '../cloud_providers.dart';

/// Opens the cloud import: who the tool is signed in as, the servers it
/// lists, and what to save. Desktop only.
Future<void> showCloudImport(BuildContext context, {CloudProvider? provider}) =>
    showAppDialog<void>(context, (_) => CloudImportDialog(initialProvider: provider), dismissible: false);

enum _Step { signIn, preview, done }

class CloudImportDialog extends ConsumerStatefulWidget {
  const CloudImportDialog({super.key, this.initialProvider});
  final CloudProvider? initialProvider;

  @override
  ConsumerState<CloudImportDialog> createState() => _CloudImportDialogState();
}

class _CloudImportDialogState extends ConsumerState<CloudImportDialog> {
  late CloudProvider _provider = widget.initialProvider ?? _firstFound();
  final _scope = TextEditingController();
  final _region = TextEditingController();
  final _user = TextEditingController();
  final _group = TextEditingController();
  _Step _step = _Step.signIn;
  bool _busy = false;
  CancellationToken? _cancel;
  CloudAccount? _account;
  AppException? _error;
  CloudListing? _listing;
  List<CloudPlanRow> _rows = const [];
  final _ticked = <String>{};
  AddressChoice _address = AddressChoice.publicIp;
  CloudLogin _login = CloudLogin.password;
  String? _keyId;
  String? _optionsError;
  CloudImportResult? _result;

  // The listing these values were read with; edits after it do not apply.
  String _listedScope = '';
  String _listedRegion = '';

  CloudProvider _firstFound() {
    final service = ref.read(cloudImportServiceProvider);
    return CloudProvider.values.firstWhere((p) => service.locate(p).found, orElse: () => CloudProvider.aws);
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _scope.dispose();
    _region.dispose();
    _user.dispose();
    _group.dispose();
    super.dispose();
  }

  void _reset(CloudProvider p) => setState(() {
    _provider = p;
    _account = null;
    _error = null;
  });

  String get _scopeText => _scope.text.trim();
  String get _regionText => _provider.hasRegion ? _region.text.trim() : '';

  Future<T?> _work<T>(Future<T> Function(CancellationToken cancel) body) async {
    final cancel = _cancel = CancellationToken();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      return await body(cancel);
    } on Object catch (e) {
      if (mounted && !cancel.isCancelled) setState(() => _error = AppException.from(e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  Future<void> _checkSignIn() async {
    final service = ref.read(cloudImportServiceProvider);
    setState(() => _account = null);
    final account = await _work(
      (cancel) => service.account(_provider, scope: _scopeText, region: _regionText, cancel: cancel),
    );
    if (account != null && mounted) setState(() => _account = account);
  }

  Future<void> _list() async {
    final service = ref.read(cloudImportServiceProvider);
    final scope = _scopeText;
    final region = _regionText;
    final listing = await _work((cancel) => service.list(_provider, scope: scope, region: region, cancel: cancel));
    if (listing == null || !mounted) return;
    _listedScope = scope;
    _listedRegion = region;
    _listing = listing;
    if (_group.text.trim().isEmpty) {
      _group.text = [
        _provider.label,
        if (scope.isNotEmpty && _provider != CloudProvider.azure) scope,
        if (region.isNotEmpty) region,
      ].join(' ');
    }
    _replan(selectNew: true);
    setState(() => _step = _Step.preview);
  }

  void _replan({bool selectNew = false}) {
    final listing = _listing;
    if (listing == null) return;
    final saved = ref.read(connectionsProvider).value ?? const <ConnectionProfile>[];
    _rows = CloudImportPlanner.plan(
      _provider,
      listing.servers,
      saved,
      addressChoice: _address,
      source: CloudMetadata.sourceOf(_provider, _listedScope, _listedRegion),
    );
    if (selectNew) {
      _ticked
        ..clear()
        ..addAll([
          for (final r in _rows)
            if (r.status == CloudRowStatus.newServer) r.server!.id,
        ]);
    }
    _ticked.removeWhere((id) => !_rows.any((r) => r.actionable && r.server?.id == id));
  }

  CloudImportOptions get _options => CloudImportOptions(
    groupName: _group.text,
    username: _user.text,
    login: _login,
    keyId: _keyId,
    addressChoice: _address,
  );

  Future<void> _import() async {
    final options = _options;
    final problem = CloudImportService.validate(options);
    setState(() => _optionsError = problem);
    if (problem != null) return;
    final rows = [
      for (final r in _rows)
        if (r.actionable && _ticked.contains(r.server?.id)) r,
    ];
    final service = ref.read(cloudImportServiceProvider);
    final result = await _work(
      (_) => service.apply(_provider, rows, options, scope: _listedScope, region: _listedRegion),
    );
    if (result != null && mounted) {
      setState(() {
        _result = result;
        _step = _Step.done;
      });
    }
  }

  @override
  Widget build(BuildContext context) => switch (_step) {
    _Step.signIn => _signIn(context),
    _Step.preview => _preview(context),
    _Step.done => _done(context),
  };

  Widget _errorPanel() {
    final e = _error;
    if (e == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: ErrorPanel(message: e.message, hint: e.hint),
    );
  }

  Widget _signIn(BuildContext context) {
    final service = ref.watch(cloudImportServiceProvider);
    final lookup = service.locate(_provider);
    final android = ref.watch(capabilityRegistryProvider).os == HostOs.android;
    final scopeProblem = _provider.validateScope(_scopeText);
    final regionProblem = _provider.validateRegion(_regionText);
    final canAsk = !android && lookup.found && !_busy && scopeProblem == null && regionProblem == null;
    final login = _provider.loginCommand(_scopeText);
    return AppDialog(
      title: 'Import from a cloud',
      subtitle: 'Uses the ${_provider.tool.label} installed on this computer, with your own sign-in.',
      icon: LucideIcons.cloudDownload,
      width: 640,
      actions: [
        if (_busy) OutlineButton(onPressed: () => _cancel?.cancel(), child: const Text('Stop')),
        const Spacer(),
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        if (_account == null)
          PrimaryButton(onPressed: canAsk ? _checkSignIn : null, child: const Text('Check sign-in'))
        else
          PrimaryButton(onPressed: canAsk ? _list : null, child: Text('List ${_provider.serversLabel.toLowerCase()}')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (android)
            const NoticePanel(message: 'The cloud command-line tools do not run on Android.')
          else ...[
            LabeledField(
              label: 'Cloud',
              help: switch (lookup) {
                ToolLookup(path: final path?) => 'Found at $path.',
                ToolLookup(:final problem?) => problem,
                _ =>
                  '${_provider.tool.program} was not found. Install the ${_provider.tool.label}, or set its path in '
                      'Settings, under Integrations.',
              },
              child: AppSelect<CloudProvider>(
                value: _provider,
                options: CloudProvider.values,
                label: (p) => '${p.label} (${p.tool.program})',
                onChanged: (p) => p == null ? null : _reset(p),
                enabled: !_busy,
              ),
            ),
            FieldRow(
              children: [
                LabeledField(
                  label: _provider.scopeLabel,
                  help: scopeProblem ?? 'Leave empty for the tool\'s default.',
                  child: TextField(
                    controller: _scope,
                    enabled: !_busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    placeholder: const Text('Default'),
                    onChanged: (_) => setState(() => _account = null),
                  ),
                ),
                if (_provider.hasRegion)
                  LabeledField(
                    label: 'Region',
                    help: regionProblem ?? 'Such as eu-west-1. Empty: the profile\'s region.',
                    child: TextField(
                      controller: _region,
                      enabled: !_busy,
                      autocorrect: false,
                      enableSuggestions: false,
                      placeholder: const Text('Profile default'),
                      onChanged: (_) => setState(() => _account = null),
                    ),
                  ),
              ],
            ),
            Text(
              'The app runs only "${_provider.tool.program} ${_provider.identityArguments().take(2).join(' ')}" and '
              '"${_provider.tool.program} ${_provider.listArguments().take(_provider == CloudProvider.digitalOcean ? 3 : 2).join(' ')}", '
              'which read and change nothing in your cloud. It stores no cloud keys, never signs in for you, '
              'and keeps no account id.',
            ).xSmall().muted(),
            if (_busy) ...[const SizedBox(height: Space.md), const LoadingState(label: 'Asking the tool…')],
            if (_account case final account?) ...[const SizedBox(height: Space.md), _AccountCard(account: account)],
            _errorPanel(),
            if (_error != null) ...[const SizedBox(height: Space.sm), _LoginHint(command: login)],
          ],
        ],
      ),
    );
  }

  Widget _preview(BuildContext context) {
    final theme = Theme.of(context);
    final keys = ref.watch(sshKeysProvider).value ?? const <SshKeyMetadata>[];
    final listing = _listing!;
    final selectable = _rows.where((r) => r.actionable).toList();
    final ticked = selectable.where((r) => _ticked.contains(r.server!.id)).toList();
    final creating = ticked.where((r) => r.status == CloudRowStatus.newServer).length;
    final updating = ticked.length - creating;
    final label = [if (creating > 0) 'Import $creating', if (updating > 0) 'update $updating'].join(', ');
    return AppDialog(
      title: '${_provider.label} ${_provider.serversLabel.toLowerCase()}',
      subtitle: _account == null ? null : 'Signed in as ${_account!.identity}',
      icon: LucideIcons.cloudDownload,
      width: 860,
      actions: [
        OutlineButton(onPressed: _busy ? null : () => setState(() => _step = _Step.signIn), child: const Text('Back')),
        const Spacer(),
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _busy || ticked.isEmpty ? null : _import,
          child: Text(label.isEmpty ? 'Import' : label[0].toUpperCase() + label.substring(1)),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (listing.truncated || listing.skipped > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: NoticePanel(
                tone: NoticeTone.warning,
                message: [
                  if (listing.truncated) 'Only the first ${listing.servers.length} servers are shown.',
                  if (listing.skipped > 0)
                    '${listing.skipped} ${listing.skipped == 1 ? 'entry was' : 'entries were'} left out: '
                        'not a server the app could read.',
                ].join(' '),
              ),
            ),
          if (_rows.isEmpty)
            const Text('The tool listed no servers here.').small()
          else
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.border),
                borderRadius: BorderRadius.circular(theme.radiusMd),
              ),
              child: Column(
                children: [
                  for (final r in _rows)
                    _ServerRow(
                      row: r,
                      ticked: r.server != null && _ticked.contains(r.server!.id),
                      onTick: !r.actionable || _busy
                          ? null
                          : (v) => setState(() => v ? _ticked.add(r.server!.id) : _ticked.remove(r.server!.id)),
                    ),
                ],
              ),
            ),
          const FormSection('New connections'),
          FieldRow(
            children: [
              LabeledField(
                label: 'Address',
                help: 'When a server has no such address, the next available one is used.',
                child: AppSelect<AddressChoice>(
                  value: _address,
                  options: AddressChoice.values,
                  label: (a) => a.label,
                  onChanged: (a) => setState(() {
                    if (a != null) _address = a;
                    _replan();
                  }),
                ),
              ),
              LabeledField(
                label: 'Group',
                help: 'Made when it does not exist. Empty: no group.',
                child: TextField(controller: _group, autocorrect: false),
              ),
            ],
          ),
          FieldRow(
            children: [
              LabeledField(
                label: 'User name',
                help: 'Empty: the user the cloud reports, or the default in Settings.',
                child: TextField(
                  controller: _user,
                  autocorrect: false,
                  enableSuggestions: false,
                  placeholder: const Text('Automatic'),
                ),
              ),
              LabeledField(
                label: 'Sign in with',
                child: AppSelect<CloudLogin>(
                  value: _login,
                  options: CloudLogin.values,
                  label: (l) => l.label,
                  onChanged: (l) => setState(() => _login = l ?? _login),
                ),
              ),
            ],
          ),
          if (_login == CloudLogin.key)
            LabeledField(
              label: 'SSH key',
              child: AppSelect<String>(
                value: _keyId,
                options: [for (final k in keys) k.id],
                label: (id) => keys.where((k) => k.id == id).firstOrNull?.label ?? id,
                placeholder: keys.isEmpty ? 'No saved keys' : 'Choose a key…',
                onChanged: (id) => setState(() => _keyId = id),
              ),
            ),
          if (_optionsError case final problem?)
            Text(
              problem,
              style: TextStyle(fontSize: 12, color: StatusColors.text(StatusColors.error, theme.brightness)),
            ),
          const SizedBox(height: Space.xs),
          const Text(
            'No password or key is copied from the cloud. Address changes are saved only for the rows you check, '
            'and nothing is ever deleted.',
          ).xSmall().muted(),
          _errorPanel(),
        ],
      ),
    );
  }

  Widget _done(BuildContext context) {
    final r = _result!;
    return AppDialog(
      title: 'Import complete',
      icon: LucideIcons.circleCheck,
      width: 480,
      actions: [PrimaryButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
      child: Text(
        [
              '${r.created} ${r.created == 1 ? 'connection' : 'connections'} created',
              if (r.updated > 0) '${r.updated} ${r.updated == 1 ? 'address' : 'addresses'} updated',
            ].join(', ') +
            (r.created > 0 && _group.text.trim().isNotEmpty ? ' in "${_group.text.trim()}".' : '.'),
      ).small(),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account});
  final CloudAccount account;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.border),
        borderRadius: BorderRadius.circular(theme.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Signed in to ${account.provider.label}').small().medium(),
          const SizedBox(height: Space.xs),
          for (final (label, value) in account.rows)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 120, child: Text(label).xSmall().muted()),
                  Expanded(
                    child: SelectableText(value, style: const TextStyle(fontFamily: monoFont, fontSize: 12)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Space.xs),
          const Text('Shown only here: the app does not keep the account id.').xSmall().muted(),
        ],
      ),
    );
  }
}

class _LoginHint extends StatelessWidget {
  const _LoginHint({required this.command});
  final String command;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: SelectableText(command, style: const TextStyle(fontFamily: monoFont, fontSize: 12)),
      ),
      IconAction(
        icon: LucideIcons.copy,
        tooltip: 'Copy the sign-in command',
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: command.split('   ').first));
          if (context.mounted) showSuccess(context, 'Sign-in command copied');
        },
      ),
    ],
  );
}

class _ServerRow extends StatelessWidget {
  const _ServerRow({required this.row, required this.ticked, required this.onTick});
  final CloudPlanRow row;
  final bool ticked;
  final ValueChanged<bool>? onTick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = row.server;
    // Quiet unless the row needs a second look.
    final color = switch (row.status) {
      CloudRowStatus.addressChanged => StatusColors.warning,
      CloudRowStatus.notInCloud => StatusColors.danger,
      _ => null,
    };
    final quiet = TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground);
    final mono = quiet.copyWith(fontFamily: monoFont);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Row(
        children: [
          ToggleSemantics(
            label: 'Select ${row.name}',
            child: Checkbox(
              state: ticked ? CheckboxState.checked : CheckboxState.unchecked,
              onChanged: onTick == null ? null : (v) => onTick!(v == CheckboxState.checked),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TitleWithPills(
                  title: Text(row.name, overflow: TextOverflow.ellipsis, maxLines: 1).small().medium(),
                  pills: [Pill(label: row.status.label, color: color)],
                ),
                const SizedBox(height: Space.xxs),
                Wrap(
                  spacing: Space.md,
                  runSpacing: Space.xxs,
                  children: [
                    if (row.address case final address?)
                      Text(address, style: mono.copyWith(color: theme.colorScheme.foreground)),
                    if (row.status == CloudRowStatus.addressChanged) Text('was ${row.existing!.host}', style: mono),
                    if (s != null && s.region.isNotEmpty) Text(s.region, style: mono),
                    if (s != null && s.state.isNotEmpty) Text(s.state, style: quiet),
                    if (s?.displayId case final id?) Text(id, style: mono),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
