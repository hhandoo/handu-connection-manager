import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/security/validators.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../terminal/workspace_controller.dart';
import '../forwarding_service.dart';

class ForwardingPage extends ConsumerWidget {
  const ForwardingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(forwardRulesProvider);
    final rules = async.value ?? const <PortForwardRule>[];
    final profiles = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final service = ref.watch(forwardingServiceProvider);
    final byConnection = <String, List<PortForwardRule>>{};
    for (final r in rules) {
      byConnection.putIfAbsent(r.connectionId, () => []).add(r);
    }

    final side = Layout.isPhone(context) ? Space.lg : Space.xl;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Port forwarding',
          subtitle:
              'Local (-L), remote (-R) and dynamic SOCKS5 (-D) tunnels through your servers.'
              '${service.activeCount > 0 ? ' ${service.activeCount} running.' : ''}',
          actions: [
            if (service.activeCount > 0)
              OutlineButton(size: ButtonSize.small, onPressed: service.stopAll, child: const Text('Stop all')),
            PrimaryButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.plus, size: 14),
              onPressed: profiles.isEmpty ? null : () => _edit(context, ref),
              child: const Text('New rule'),
            ),
          ],
        ),
        Expanded(
          // Errors first: a failed read must not look like "no rules yet".
          child: async.hasError
              ? Padding(
                  padding: EdgeInsets.all(side),
                  child: ErrorPanel(
                    message: 'Could not read your forwarding rules.',
                    hint: AppException.from(async.error!).message,
                    onRetry: () => ref.invalidate(forwardRulesProvider),
                  ),
                )
              : async.isLoading && rules.isEmpty
              ? const SkeletonList()
              : rules.isEmpty
              ? EmptyState(
                  icon: LucideIcons.arrowLeftRight,
                  title: 'No forwarding rules',
                  message: profiles.isEmpty
                      ? 'A rule belongs to a connection. Add a connection first, then come back here.'
                      : 'Reach a remote database on localhost, share a local dev server, or run a SOCKS proxy '
                            'through a server.',
                  action: profiles.isEmpty
                      ? null
                      : OutlineButton(onPressed: () => _edit(context, ref), child: const Text('New rule')),
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(side, Space.md, side, Space.xl),
                  children: [
                    for (final (i, entry) in byConnection.entries.indexed) ...[
                      if (i > 0) const SizedBox(height: Space.xl),
                      _ConnectionHeading(
                        connectionId: entry.key,
                        profile: profiles.where((p) => p.id == entry.key).firstOrNull,
                      ),
                      const SizedBox(height: Space.xs),
                      for (final (j, r) in entry.value.indexed) ...[
                        if (j > 0) const Divider(),
                        _RuleRow(
                          rule: r,
                          status: service.statusOf(r.id),
                          profile: profiles.where((p) => p.id == r.connectionId).firstOrNull,
                        ),
                      ],
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  static Future<void> _edit(BuildContext context, WidgetRef ref, {PortForwardRule? existing}) =>
      showAppDialog<void>(context, (_) => _RuleDialog(existing: existing), dismissible: false);
}

Future<void> startForward(BuildContext context, WidgetRef ref, PortForwardRule rule) async {
  final profile = await ref.read(connectionRepositoryProvider).getById(rule.connectionId);
  if (profile == null || !context.mounted) return;
  await guarded(context, () async {
    final target = await ref.read(workspaceProvider.notifier).targetFor(profile);
    final conn = await ref.read(connectionManagerProvider).shared(target, ref.read(sshInteractionProvider));
    try {
      await ref.read(forwardingServiceProvider).start(rule, conn);
    } finally {
      // A connection opened only for this attempt closes if nothing uses it.
      if (conn.users == 0) await conn.close();
    }
  }, errorTitle: 'Forward "${rule.displayName}" failed');
}

/// The connection a group of rules belongs to: its name and address, with
/// its environment rail.
class _ConnectionHeading extends ConsumerWidget {
  const _ConnectionHeading({required this.connectionId, required this.profile});
  final String connectionId;
  final ConnectionProfile? profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = profile;
    final environment = ref.watch(connectionEnvironmentProvider(p == null ? null : connectionId));
    return Semantics(
      header: true,
      child: Row(
        children: [
          EnvironmentRail(environment: environment, height: 16),
          const SizedBox(width: Space.sm),
          Flexible(
            child: Text(
              p?.name ?? 'Deleted connection',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ).small().semiBold(),
          ),
          if (p != null) ...[
            const SizedBox(width: Space.sm),
            Flexible(
              child: Text(
                p.displayAddress,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: monoFont, fontSize: 12, color: theme.colorScheme.mutedForeground),
              ),
            ),
          ],
          if (environment != EnvironmentTag.none) ...[
            const SizedBox(width: Space.sm),
            Text(
              environment.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: StatusColors.text(AppTheme.environmentColor(environment.name), theme.brightness),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RuleRow extends ConsumerWidget {
  const _RuleRow({required this.rule, required this.status, required this.profile});
  final PortForwardRule rule;
  final ActiveForward? status;
  final ConnectionProfile? profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = status;
    final running = s?.status == ForwardStatus.active;
    final starting = s?.status == ForwardStatus.starting;
    final failed = s?.status == ForwardStatus.failed;
    final (color, state) = switch (s?.status) {
      ForwardStatus.active => (StatusColors.online, 'Running'),
      ForwardStatus.starting => (StatusColors.connecting, 'Starting'),
      ForwardStatus.failed => (StatusColors.error, 'Failed'),
      _ => (StatusColors.offline, 'Stopped'),
    };
    final quiet = TextStyle(fontSize: 12, color: theme.colorScheme.mutedForeground);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The server's heading above carries the environment rail; a
          // rule indents under it rather than repeating the rail.
          const SizedBox(width: Space.md + 3),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: ActionRow(
                actions: [
                  if (rule.autoStart)
                    const Padding(
                      padding: EdgeInsets.only(right: Space.sm),
                      child: Pill(label: 'Starts with terminal'),
                    ),
                  if (running || starting)
                    OutlineButton(
                      size: ButtonSize.small,
                      leading: const Icon(LucideIcons.square, size: 12),
                      onPressed: () => ref.read(forwardingServiceProvider).stop(rule.id),
                      child: const Text('Stop'),
                    )
                  else
                    OutlineButton(
                      size: ButtonSize.small,
                      leading: const Icon(LucideIcons.play, size: 12),
                      onPressed: profile == null ? null : () => startForward(context, ref, rule),
                      child: const Text('Start'),
                    ),
                  const SizedBox(width: Space.xs),
                  IconAction(
                    icon: LucideIcons.pencil,
                    tooltip: running ? 'Stop the rule to edit it' : 'Edit',
                    onPressed: running ? null : () => ForwardingPage._edit(context, ref, existing: rule),
                  ),
                  IconAction(
                    icon: LucideIcons.trash2,
                    tooltip: 'Delete',
                    onPressed: () async {
                      final ok = await confirmDialog(
                        context,
                        title: 'Delete rule "${rule.displayName}"?',
                        message: 'Its tunnel is stopped if it is running.',
                        confirmLabel: 'Delete',
                        destructive: true,
                      );
                      if (!ok || !context.mounted) return;
                      await ref.read(forwardingServiceProvider).stop(rule.id);
                      if (context.mounted) {
                        await guarded(context, () => ref.read(forwardRepositoryProvider).delete(rule.id));
                      }
                    },
                  ),
                ],
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: StatusDot(color: color, size: 8, pulse: starting, semanticLabel: state),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TitleWithPills(
                            title: Text(rule.displayName, overflow: TextOverflow.ellipsis).small().medium(),
                            pills: [
                              Pill(label: '-${rule.type.flag}'),
                              // Other machines can connect to it: an import can set
                              // this up without the rule editor's warning ever being
                              // shown.
                              if (Validators.bindsAllInterfaces(rule.bindHost))
                                const Pill(label: 'All interfaces', color: StatusColors.warning),
                            ],
                          ),
                          const SizedBox(height: Space.xxs),
                          Text(
                            rule.summary,
                            style: TextStyle(
                              fontFamily: monoFont,
                              fontSize: 12,
                              color: theme.colorScheme.mutedForeground,
                            ),
                          ),
                          if (running) ...[
                            const SizedBox(height: Space.xxs),
                            Wrap(
                              spacing: Space.md,
                              children: [
                                Text('${s!.openConnections} open', style: quiet),
                                Text('${s.totalConnections} total', style: quiet),
                                Text('In ${formatBytes(s.bytesIn)}', style: quiet),
                                Text('Out ${formatBytes(s.bytesOut)}', style: quiet),
                              ],
                            ),
                          ],
                          if (starting) ...[const SizedBox(height: Space.xxs), Text('Starting…', style: quiet)],
                          if (failed && s?.error != null) ...[
                            const SizedBox(height: Space.xxs),
                            Text(
                              s!.error!,
                              style: TextStyle(
                                fontSize: 12,
                                color: StatusColors.text(StatusColors.error, theme.brightness),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RuleDialog extends ConsumerStatefulWidget {
  const _RuleDialog({this.existing});
  final PortForwardRule? existing;
  @override
  ConsumerState<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends ConsumerState<_RuleDialog> {
  static const _mono = TextStyle(fontFamily: monoFont, fontSize: 13);

  late String? _connectionId = widget.existing?.connectionId;
  late ForwardType _type = widget.existing?.type ?? ForwardType.local;
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _bindHost = TextEditingController(text: widget.existing?.bindHost ?? '127.0.0.1');
  late final _bindPort = TextEditingController(text: widget.existing == null ? '' : '${widget.existing!.bindPort}');
  late final _targetHost = TextEditingController(text: widget.existing?.targetHost ?? 'localhost');
  late final _targetPort = TextEditingController(
    text: widget.existing == null || widget.existing!.targetPort == 0 ? '' : '${widget.existing!.targetPort}',
  );
  late bool _autoStart = widget.existing?.autoStart ?? false;
  String? _error;
  String? _portNote;

  @override
  void dispose() {
    for (final c in [_name, _bindHost, _bindPort, _targetHost, _targetPort]) {
      c.dispose();
    }
    super.dispose();
  }

  PortForwardRule? _build() {
    if (_connectionId == null) {
      _error = 'Choose the connection the tunnel goes through.';
      return null;
    }
    return PortForwardRule(
      id: widget.existing?.id ?? const Uuid().v4(),
      connectionId: _connectionId!,
      name: _name.text.trim(),
      type: _type,
      bindHost: _bindHost.text.trim(),
      bindPort: int.tryParse(_bindPort.text.trim()) ?? -1,
      targetHost: _type == ForwardType.dynamic ? '' : _targetHost.text.trim(),
      targetPort: _type == ForwardType.dynamic ? 0 : (int.tryParse(_targetPort.text.trim()) ?? -1),
      autoStart: _autoStart,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );
  }

  Future<void> _checkPort() async {
    final port = int.tryParse(_bindPort.text.trim());
    if (_type == ForwardType.remote || port == null || port < 1 || port > 65535) {
      setState(() => _portNote = null);
      return;
    }
    final free = await ForwardingService.isLocalPortFree(_bindHost.text.trim(), port);
    if (!mounted) return;
    setState(() => _portNote = free ? null : 'Port $port is in use on this computer. Choose another port.');
  }

  Future<void> _save() async {
    final rule = _build();
    if (rule == null) return setState(() {});
    final problems = rule.validate();
    if (problems.isNotEmpty) return setState(() => _error = problems.join(' '));
    // Conflicting saved rules on the same local port.
    final others = (await ref.read(forwardRepositoryProvider).getAll()).where(
      (r) =>
          r.id != rule.id &&
          r.type != ForwardType.remote &&
          rule.type != ForwardType.remote &&
          r.bindPort == rule.bindPort &&
          r.bindHost == rule.bindHost,
    );
    if (others.isNotEmpty) {
      return setState(
        () => _error =
            'Rule "${others.first.displayName}" already uses ${rule.bindHost}:${rule.bindPort}. Only one can run at a time.',
      );
    }
    try {
      await ref.read(forwardRepositoryProvider).upsert(rule);
      if (mounted) Navigator.of(context).pop();
    } on Object catch (e) {
      setState(() => _error = AppException.from(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final help = switch (_type) {
      ForwardType.local =>
        'Listen on this machine; connections are carried through the server to the target (as seen from the server).',
      ForwardType.remote => 'The server listens; connections are carried back to the target (as seen from this machine). Binding to non-loopback addresses requires GatewayPorts on the server.',
      ForwardType.dynamic =>
        'A SOCKS5 proxy on this machine; applications choose the destination, reached from the server.',
    };
    return AppDialog(
      title: widget.existing == null ? 'New forwarding rule' : 'Edit forwarding rule',
      icon: LucideIcons.arrowLeftRight,
      width: 560,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: _save, child: const Text('Save')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: 'Connection',
            child: AppSelect<String>(
              value: _connectionId,
              options: profiles.map((p) => p.id).toList(),
              placeholder: 'Choose a connection',
              label: (id) => profiles.where((p) => p.id == id).firstOrNull?.name ?? 'Unknown',
              onChanged: (v) => setState(() => _connectionId = v),
            ),
          ),
          FieldRow(
            children: [
              LabeledField(
                label: 'Type',
                child: AppSelect<ForwardType>(
                  value: _type,
                  options: ForwardType.values,
                  label: (t) => '${t.label} (-${t.flag})',
                  onChanged: (v) => setState(() => _type = v ?? ForwardType.local),
                ),
              ),
              LabeledField(
                label: 'Name (optional)',
                child: TextField(controller: _name),
              ),
            ],
          ),
          Text(help).xSmall().muted(),
          const SizedBox(height: Space.md),
          FieldRow(
            flex: const [3, 2],
            children: [
              LabeledField(
                label: _type == ForwardType.remote ? 'Remote bind address' : 'Local bind address',
                child: TextField(
                  controller: _bindHost,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: _mono,
                  onChanged: (_) => _checkPort(),
                ),
              ),
              LabeledField(
                label: _type == ForwardType.remote ? 'Remote port' : 'Local port',
                help: _portNote,
                child: TextField(
                  controller: _bindPort,
                  keyboardType: TextInputType.number,
                  style: _mono,
                  placeholder: const Text('8080'),
                  onChanged: (_) => _checkPort(),
                ),
              ),
            ],
          ),
          if (_type != ForwardType.dynamic)
            FieldRow(
              flex: const [3, 2],
              children: [
                LabeledField(
                  label: 'Target host',
                  child: TextField(controller: _targetHost, autocorrect: false, enableSuggestions: false, style: _mono),
                ),
                LabeledField(
                  label: 'Target port',
                  child: TextField(
                    controller: _targetPort,
                    keyboardType: TextInputType.number,
                    style: _mono,
                    placeholder: const Text('5432'),
                  ),
                ),
              ],
            ),
          Checkbox(
            state: _autoStart ? CheckboxState.checked : CheckboxState.unchecked,
            onChanged: (s) => setState(() => _autoStart = s == CheckboxState.checked),
            trailing: Flexible(
              child: const Text('Start automatically when a terminal connects to this server').small(),
            ),
          ),
          if (_bindHost.text.trim() != '127.0.0.1' &&
              _bindHost.text.trim() != 'localhost' &&
              _bindHost.text.trim() != '::1' &&
              _type != ForwardType.remote) ...[
            const SizedBox(height: Space.sm),
            const NoticePanel(
              tone: NoticeTone.warning,
              message: 'Other machines on your network can use this tunnel.',
              hint: 'It listens on an address other than this computer\'s own (127.0.0.1). Use 127.0.0.1 to keep it private.',
            ),
          ],
          if (_error != null) ...[const SizedBox(height: Space.md), ErrorPanel(message: _error!)],
        ],
      ),
    );
  }
}
