import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/capabilities.dart';
import '../../../core/platform/local_process.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/files/user_files.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../terminal/workspace_controller.dart';
import '../ansible_plan.dart';
import '../ansible_providers.dart';
import '../ansible_session.dart';

/// Automation → Ansible: run a playbook on saved connections, without a
/// terminal (key and agent logins only), check mode first.
class AnsiblePage extends ConsumerStatefulWidget {
  const AnsiblePage({super.key});

  @override
  ConsumerState<AnsiblePage> createState() => _AnsiblePageState();
}

class _AnsiblePageState extends ConsumerState<AnsiblePage> {
  String _playbook = '';
  final _selected = <String>{};
  final _tags = TextEditingController();
  final _skipTags = TextEditingController();
  final _limit = TextEditingController();
  final _forks = TextEditingController(text: '5');
  final _search = TextEditingController();
  bool _check = true;
  bool _diff = false;
  bool _become = false;
  AnsiblePlan? _plan;
  String? _problem;
  int _planGeneration = 0;

  @override
  void initState() {
    super.initState();
    final last = ref.read(ansibleSessionProvider).options;
    if (last != null) {
      _playbook = last.playbook;
      _check = last.checkMode;
      _diff = last.diff;
      _become = last.become;
      _tags.text = last.tags;
      _skipTags.text = last.skipTags;
      _limit.text = last.limit;
      _forks.text = '${last.forks}';
      _selected.addAll(ref.read(ansibleSessionProvider).plan?.hosts.map((h) => h.profile.id) ?? const []);
      WidgetsBinding.instance.addPostFrameCallback((_) => _replan());
    }
  }

  @override
  void dispose() {
    for (final c in [_tags, _skipTags, _limit, _forks, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  AnsibleOptions get _options => AnsibleOptions(
    playbook: _playbook,
    checkMode: _check,
    diff: _diff,
    tags: _tags.text,
    skipTags: _skipTags.text,
    limit: _limit.text,
    forks: int.tryParse(_forks.text.trim()) ?? 0,
    become: _become,
  );

  Future<void> _replan() async {
    final generation = ++_planGeneration;
    final all = ref.read(connectionsProvider).value ?? const <ConnectionProfile>[];
    final chosen = [
      for (final c in all)
        if (_selected.contains(c.id)) c,
    ];
    if (chosen.isEmpty) {
      setState(() => _plan = null);
      return;
    }
    final plan = await ref.read(ansibleRunnerProvider).plan(chosen, ref.read(settingsProvider), checkMode: _check);
    if (mounted && generation == _planGeneration) setState(() => _plan = plan);
  }

  Future<void> _pickPlaybook() async {
    final path = await withPickedFile<String>(
      title: 'Choose a playbook',
      extensions: const ['yml', 'yaml'],
      read: (path) => path,
    );
    if (path != null && mounted) setState(() => _playbook = path);
  }

  Future<String?> _askPassphrase(SshKeyMetadata key, {required bool retry}) async {
    final answer = await ref.read(sshInteractionProvider).requestPassphrase(key.label, retry: retry);
    return answer?.value;
  }

  Future<void> _run() async {
    final options = _options;
    final problem = options.validate();
    setState(() => _problem = problem);
    if (problem != null) return;
    final settings = ref.read(settingsProvider);
    final all = ref.read(connectionsProvider).value ?? const <ConnectionProfile>[];
    final chosen = [
      for (final c in all)
        if (_selected.contains(c.id)) c,
    ];
    final plan = await ref.read(ansibleRunnerProvider).plan(chosen, settings, checkMode: options.checkMode);
    if (!mounted) return;
    setState(() => _plan = plan);
    if (plan.hosts.isEmpty) {
      setState(() => _problem = 'None of the selected servers can be used; see the reasons above.');
      return;
    }
    final keys = ref.read(sshKeysProvider).value ?? const <SshKeyMetadata>[];
    final ok = await showAppDialog<bool>(
      context,
      (_) => AnsibleRunConfirmation(plan: plan, options: options, keys: keys),
      dismissible: false,
    );
    if (ok != true || !mounted) return;
    final result = await ref.read(ansibleSessionProvider.notifier).start(plan, options, ask: _askPassphrase);
    if (!mounted || result == null) return;
    if (result.cancelled) {
      showInfo(context, 'The run was stopped.');
    } else if (result.error case final e?) {
      showError(context, e);
    }
  }

  Future<void> _saveLog() async {
    final s = ref.read(ansibleSessionProvider);
    final name = p.basenameWithoutExtension(s.options?.playbook ?? 'ansible');
    await guarded(context, () async {
      final where = await saveTextAs(
        fileName: '$name-${DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-')}.log',
        content: '${s.lines.map((l) => l.text).join('\n')}\n',
        title: 'Save the run\'s output',
      );
      if (where != null && mounted) showSuccess(context, 'Saved to $where');
    });
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(capabilityRegistryProvider);
    final status = registry.status(Capability.ansible);
    const header = PageHeader(
      title: 'Ansible',
      subtitle: 'Run a playbook on your saved servers with the installed ansible-playbook.',
      icon: LucideIcons.workflow,
    );
    if (status.level != SupportLevel.available) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: EmptyState(
              icon: LucideIcons.workflow,
              title: status.level == SupportLevel.unsupported ? 'Not available here' : 'Ansible is not installed',
              message: status.detail,
              action: status.level == SupportLevel.needsTool
                  ? OutlineButton(
                      onPressed: () => context.go('/settings?section=integrations'),
                      child: const Text('Open Integrations settings'),
                    )
                  : null,
            ),
          ),
        ],
      );
    }
    final session = ref.watch(ansibleSessionProvider);
    // Group settings can change what a connection uses (its login, proxy or
    // policy), so the plan follows the connections as they are used.
    ref.listen(effectiveConnectionsProvider, (_, _) => _replan());
    final side = Layout.isPhone(context) ? Space.lg : Space.xl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(side, Space.lg, side, Space.xl),
            children: [
              _playbookCard(session.running),
              const _SectionBreak(),
              _serversCard(session.running),
              const _SectionBreak(),
              _optionsCard(session.running),
              const _SectionBreak(),
              _runBar(session),
              if (session.lines.isNotEmpty || session.running || session.result != null) ...[
                const _SectionBreak(),
                _outputCard(session),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _playbookCard(bool busy) => _Section(
    title: 'Playbook',
    child: Row(
      children: [
        Expanded(
          child: Text(
            _playbook.isEmpty ? 'Choose the playbook to run.' : _playbook,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _playbook.isEmpty
                ? TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.mutedForeground)
                : const TextStyle(fontFamily: monoFont, fontSize: 13),
          ),
        ),
        const SizedBox(width: Space.sm),
        OutlineButton(onPressed: busy ? null : _pickPlaybook, child: const Text('Choose…')),
      ],
    ),
  );

  Widget _serversCard(bool busy) {
    final theme = Theme.of(context);
    // Shown as used (group settings applied); the runner resolves the stored
    // ones itself.
    final all = ref.watch(effectiveConnectionsProvider).value ?? const <ConnectionProfile>[];
    final q = _search.text.trim().toLowerCase();
    final list =
        all.where((c) => q.isEmpty || c.name.toLowerCase().contains(q) || c.host.toLowerCase().contains(q)).toList()
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final excluded = {for (final e in _plan?.excluded ?? const <AnsibleExclusion>[]) e.profile.id: e.reason};
    final aliases = {for (final h in _plan?.hosts ?? const <AnsibleHost>[]) h.profile.id: h.alias};
    return _Section(
      title: 'Servers',
      trailing: Text('${_selected.length} selected').xSmall().muted(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Ansible signs in without a terminal: servers that use a password, a proxy, or an execution policy of '
            'Off are left out. Host keys are checked against the keys you trusted in this app.',
          ).xSmall().muted(),
          const SizedBox(height: Space.sm),
          TextField(controller: _search, placeholder: const Text('Filter servers'), onChanged: (_) => setState(() {})),
          const SizedBox(height: Space.sm),
          if (all.isEmpty)
            const Text('No saved SSH connections yet. Add one on the Connections page.').small().muted()
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in list)
                    _ServerTick(
                      profile: c,
                      ticked: _selected.contains(c.id),
                      alias: aliases[c.id],
                      excludedBecause: excluded[c.id],
                      onChanged: busy
                          ? null
                          : (v) {
                              setState(() => v ? _selected.add(c.id) : _selected.remove(c.id));
                              unawaited(_replan());
                            },
                    ),
                ],
              ),
            ),
          if (_plan case final plan?) ...[
            const SizedBox(height: Space.xs),
            Text(
              '${plan.hosts.length} will run'
              '${plan.excluded.isEmpty ? '' : ', ${plan.excluded.length} left out'}.',
              style: TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground),
            ),
          ],
        ],
      ),
    );
  }

  Widget _optionsCard(bool busy) => _Section(
    title: 'Options',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingRow(
          title: 'Check mode',
          description: 'Reports what would change and changes nothing (--check).',
          control: Switch(
            value: _check,
            onChanged: busy
                ? null
                : (v) {
                    setState(() => _check = v);
                    unawaited(_replan());
                  },
          ),
        ),
        SettingRow(
          title: 'Show differences',
          description: '--diff',
          control: Switch(value: _diff, onChanged: busy ? null : (v) => setState(() => _diff = v)),
        ),
        SettingRow(
          title: 'Become (sudo)',
          description: 'Works only where sudo needs no password: the run cannot ask for one.',
          control: Switch(value: _become, onChanged: busy ? null : (v) => setState(() => _become = v)),
        ),
        const SizedBox(height: Space.sm),
        FieldRow(
          children: [
            LabeledField(
              label: 'Tags',
              help: 'Comma-separated.',
              child: TextField(controller: _tags, enabled: !busy, placeholder: const Text('All')),
            ),
            LabeledField(
              label: 'Skip tags',
              child: TextField(controller: _skipTags, enabled: !busy, placeholder: const Text('None')),
            ),
          ],
        ),
        FieldRow(
          children: [
            LabeledField(
              label: 'Limit',
              help: 'Host patterns among the selected servers, such as web*.',
              child: TextField(controller: _limit, enabled: !busy, placeholder: const Text('Every selected server')),
            ),
            LabeledField(
              label: 'Forks',
              child: TextField(controller: _forks, enabled: !busy, keyboardType: TextInputType.number),
            ),
          ],
        ),
        const Text(
          'Vault-encrypted files and become passwords are not supported: the run has no terminal to ask for them.',
        ).xSmall().muted(),
      ],
    ),
  );

  Widget _runBar(AnsibleSessionState session) {
    final theme = Theme.of(context);
    final canRun = !session.running && _playbook.isNotEmpty && _selected.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Text(
              problem,
              style: TextStyle(fontSize: 12, color: StatusColors.text(StatusColors.error, theme.brightness)),
            ),
          ),
        Row(
          children: [
            if (session.running)
              DestructiveButton(
                onPressed: () => ref.read(ansibleSessionProvider.notifier).stop(),
                leading: const Icon(LucideIcons.circleStop, size: 14),
                child: const Text('Stop'),
              )
            else
              PrimaryButton(
                onPressed: canRun ? _run : null,
                leading: const Icon(LucideIcons.play, size: 14),
                child: Text(_check ? 'Run check' : 'Run for real…'),
              ),
            const Spacer(),
            if (session.lines.isNotEmpty && !session.running)
              OutlineButton(
                onPressed: _saveLog,
                leading: const Icon(LucideIcons.save, size: 14),
                child: const Text('Save log'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _outputCard(AnsibleSessionState s) {
    final theme = Theme.of(context);
    final result = s.result;
    final status = s.running
        ? 'Running…'
        : result == null
        ? (s.error == null ? '' : 'Did not run')
        : result.cancelled
        ? 'Stopped'
        : result.ok
        ? 'Finished: ${AnsibleRecap.summary(result.recap)}'
        : 'Failed (exit code ${result.exitCode}): ${AnsibleRecap.summary(result.recap)}';
    final shown = s.lines.length > 2000 ? s.lines.sublist(s.lines.length - 2000) : s.lines;
    return _Section(
      title: 'Output',
      trailing: Text(status).xSmall().muted(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.error case final e?) ...[
            ErrorPanel(message: e.message, hint: e.hint),
            const SizedBox(height: Space.sm),
          ],
          if (s.lines.length > shown.length)
            Text('Showing the last ${shown.length} lines; Save log keeps ${s.lines.length}.').xSmall().muted(),
          Container(
            constraints: const BoxConstraints(maxHeight: 420),
            padding: const EdgeInsets.all(Space.sm),
            decoration: BoxDecoration(
              color: theme.colorScheme.muted,
              borderRadius: BorderRadius.circular(theme.radiusMd),
              border: Border.all(color: theme.colorScheme.border),
            ),
            child: ListView.builder(
              shrinkWrap: true,
              reverse: true,
              itemCount: shown.length,
              itemBuilder: (context, i) => _OutputLine(line: shown[shown.length - 1 - i]),
            ),
          ),
          if (result != null && result.recap.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            for (final h in result.recap)
              Text(
                '${_nameOf(s.plan, h.host)}: ${h.counts.entries.where((e) => e.value > 0).map((e) => '${e.key} ${e.value}').join(', ')}',
                style: TextStyle(
                  fontSize: 12,
                  color: h.failed
                      ? StatusColors.text(StatusColors.danger, theme.brightness)
                      : theme.colorScheme.foreground,
                ),
              ),
          ],
        ],
      ),
    );
  }

  static String _nameOf(AnsiblePlan? plan, String alias) =>
      plan?.hosts.where((h) => h.alias == alias).firstOrNull?.profile.name ?? alias;
}

/// A part of the page: a quiet heading over its content.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      SectionLabel(title, trailing: trailing),
      const SizedBox(height: Space.sm),
      child,
    ],
  );
}

/// The space and line between two parts of the page.
class _SectionBreak extends StatelessWidget {
  const _SectionBreak();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: Space.lg),
    child: Divider(),
  );
}

class _ServerTick extends StatelessWidget {
  const _ServerTick({
    required this.profile,
    required this.ticked,
    required this.onChanged,
    this.alias,
    this.excludedBecause,
  });

  final ConnectionProfile profile;
  final bool ticked;
  final ValueChanged<bool>? onChanged;
  final String? alias;
  final String? excludedBecause;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final out = excludedBecause != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: EnvironmentRail(environment: profile.environment, height: 16),
          ),
          const SizedBox(width: Space.sm),
          ToggleSemantics(
            label: 'Select ${profile.name}',
            child: Checkbox(
              state: ticked ? CheckboxState.checked : CheckboxState.unchecked,
              onChanged: onChanged == null ? null : (v) => onChanged!(v == CheckboxState.checked),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Opacity(
              opacity: out ? 0.6 : 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TitleWithPills(
                    title: Text(profile.name, maxLines: 1, overflow: TextOverflow.ellipsis).small().medium(),
                    pills: [
                      if (profile.environment != EnvironmentTag.none)
                        Pill(
                          label: profile.environment.label,
                          color: AppTheme.environmentColor(profile.environment.name),
                        ),
                      if (alias != null && ticked) Pill(label: alias!),
                    ],
                  ),
                  Text(
                    profile.displayAddress,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: monoFont, fontSize: 12, color: theme.colorScheme.mutedForeground),
                  ),
                  if (out)
                    Text(
                      excludedBecause!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: StatusColors.text(StatusColors.warning, theme.brightness)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OutputLine extends StatelessWidget {
  const _OutputLine({required this.line});
  final ProcessLine line;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = line.text;
    final b = theme.brightness;
    final color = t.startsWith('ok:')
        ? StatusColors.text(StatusColors.success, b)
        : t.startsWith('changed:')
        ? StatusColors.text(StatusColors.warning, b)
        : t.startsWith('fatal:') || t.startsWith('failed:') || t.startsWith('ERROR!') || line.isError
        ? StatusColors.text(StatusColors.danger, b)
        : t.startsWith('skipping:')
        ? theme.colorScheme.mutedForeground
        : theme.colorScheme.foreground;
    final heading = t.startsWith('TASK [') || t.startsWith('PLAY ');
    return SelectableText(
      t,
      style: TextStyle(
        fontFamily: monoFont,
        fontSize: 12,
        color: color,
        fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
      ),
    );
  }
}

/// Asks before every run: which servers, which keys the run's agent will
/// serve, and in which mode. A real run that includes Production servers
/// needs their number typed.
class AnsibleRunConfirmation extends StatefulWidget {
  const AnsibleRunConfirmation({super.key, required this.plan, required this.options, required this.keys});
  final AnsiblePlan plan;
  final AnsibleOptions options;
  final List<SshKeyMetadata> keys;

  @override
  State<AnsibleRunConfirmation> createState() => _AnsibleRunConfirmationState();
}

class _AnsibleRunConfirmationState extends State<AnsibleRunConfirmation> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final o = widget.options;
    final theme = Theme.of(context);
    final production = plan.production;
    final mustType = !o.checkMode && production.isNotEmpty;
    final typedOk = !mustType || _typed.text.trim() == '${production.length}';
    final keyLabels = [
      for (final id in plan.keyIds) widget.keys.where((k) => k.id == id).firstOrNull?.label ?? 'a saved key',
    ];
    return AppDialog(
      title: o.checkMode ? 'Run ${p.basename(o.playbook)} in check mode?' : 'Run ${p.basename(o.playbook)} for real?',
      icon: o.checkMode ? LucideIcons.workflow : LucideIcons.triangleAlert,
      iconColor: o.checkMode ? null : theme.colorScheme.destructive,
      width: 520,
      actions: [
        const Spacer(),
        OutlineButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        if (o.checkMode)
          PrimaryButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Run check'))
        else
          DestructiveButton(
            onPressed: typedOk ? () => Navigator.of(context).pop(true) : null,
            child: const Text('Run for real'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            o.checkMode
                ? 'Ansible reports what would change on these servers and changes nothing.'
                : 'Ansible will change these servers as the playbook says.',
          ).small(),
          const SizedBox(height: Space.sm),
          for (final h in plan.hosts.take(12))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xxs),
              child: Row(
                children: [
                  EnvironmentRail(environment: h.profile.environment, height: 14),
                  const SizedBox(width: Space.sm),
                  Flexible(child: Text(h.profile.name, maxLines: 1, overflow: TextOverflow.ellipsis).xSmall()),
                  const SizedBox(width: Space.sm),
                  Flexible(
                    child: Text(
                      h.profile.displayAddress,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: monoFont, fontSize: 12, color: theme.colorScheme.mutedForeground),
                    ),
                  ),
                  if (h.profile.environment == EnvironmentTag.production) ...[
                    const SizedBox(width: Space.sm),
                    Text(
                      'Production',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: StatusColors.text(StatusColors.production, theme.brightness),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (plan.hosts.length > 12) Text('…and ${plan.hosts.length - 12} more.').xSmall().muted(),
          if (plan.excluded.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            Text(
              '${plan.excluded.length} selected ${plan.excluded.length == 1 ? 'server is' : 'servers are'} left out.',
            ).xSmall().muted(),
          ],
          const SizedBox(height: Space.sm),
          Text(
            [
              if (keyLabels.isNotEmpty)
                'For this run only, a private agent will offer ${keyLabels.length == 1 ? 'the key' : 'the keys'} '
                    '${keyLabels.map((l) => '"$l"').join(', ')} to these servers; it stops when the run ends.',
              if (plan.usesAgent)
                'Servers that sign in with your SSH agent will use it through the same private agent.',
            ].join(' '),
          ).xSmall().muted(),
          if (mustType) ...[
            const SizedBox(height: Space.md),
            Text(
              '${production.length} Production ${production.length == 1 ? 'server is' : 'servers are'} included. '
              'Type ${production.length} to confirm.',
            ).small().medium(),
            const SizedBox(height: Space.xs),
            Semantics(
              label: 'Number of Production servers',
              textField: true,
              child: TextField(controller: _typed, onChanged: (_) => setState(() {})),
            ),
          ],
        ],
      ),
    );
  }
}
