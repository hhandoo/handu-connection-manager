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
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../terminal/workspace_controller.dart';
import '../forwarding_service.dart';

class ForwardingPage extends ConsumerWidget {
  const ForwardingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(forwardRulesProvider).value ?? const <PortForwardRule>[];
    final profiles = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final service = ref.watch(forwardingServiceProvider);
    final byConnection = <String, List<PortForwardRule>>{};
    for (final r in rules) {
      byConnection.putIfAbsent(r.connectionId, () => []).add(r);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Port forwarding',
          subtitle: '${service.activeCount} active · local (-L), remote (-R) and dynamic SOCKS5 (-D) tunnels',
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
          child: rules.isEmpty
              ? EmptyState(
                  icon: LucideIcons.arrowLeftRight,
                  title: 'No forwarding rules',
                  message: profiles.isEmpty ? 'Create a connection first; rules are attached to a connection.' : 'Forward a remote database to localhost, expose a local dev server, or run a SOCKS proxy through a server.',
                  action: profiles.isEmpty
                      ? null
                      : PrimaryButton(onPressed: () => _edit(context, ref), child: const Text('New rule')),
                )
              : ListView(
                  padding: const EdgeInsets.all(Space.xl),
                  children: [
                    for (final entry in byConnection.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.sm, top: Space.sm),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.server, size: 13),
                            const SizedBox(width: Space.sm),
                            Text(profiles.where((p) => p.id == entry.key).firstOrNull?.name ?? 'Deleted connection')
                                .small()
                                .semiBold(),
                          ],
                        ),
                      ),
                      for (final r in entry.value)
                        _RuleRow(
                          rule: r,
                          status: service.statusOf(r.id),
                          profile: profiles.where((p) => p.id == r.connectionId).firstOrNull,
                        ),
                      const SizedBox(height: Space.md),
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
    final color = switch (s?.status) {
      ForwardStatus.active => StatusColors.online,
      ForwardStatus.starting => StatusColors.connecting,
      ForwardStatus.failed => StatusColors.error,
      _ => StatusColors.offline,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: Space.sm),
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border.all(color: theme.colorScheme.border),
        borderRadius: BorderRadius.circular(theme.radiusLg),
      ),
      child: ActionRow(
        actions: [
          if (running)
            Padding(
              padding: const EdgeInsets.only(right: Space.md),
              child: Text(
                '${s!.openConnections} open · ${s.totalConnections} total · ↓${formatBytes(s.bytesIn)} ↑${formatBytes(s.bytesOut)}',
              ).xSmall().muted(),
            ),
          if (rule.autoStart)
            const Padding(
              padding: EdgeInsets.only(right: Space.sm),
              child: Pill(label: 'auto'),
            ),
          if (running || starting)
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.square, size: 12),
              onPressed: () => ref.read(forwardingServiceProvider).stop(rule.id),
              child: const Text('Stop'),
            )
          else
            PrimaryButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.play, size: 12),
              onPressed: profile == null ? null : () => startForward(context, ref, rule),
              child: const Text('Start'),
            ),
          IconAction(
            icon: LucideIcons.pencil,
            tooltip: 'Edit',
            onPressed: running ? null : () => ForwardingPage._edit(context, ref, existing: rule),
          ),
          IconAction(
            icon: LucideIcons.trash2,
            tooltip: 'Delete',
            onPressed: () async {
              final ok = await confirmDialog(
                context,
                title: 'Delete rule "${rule.displayName}"?',
                message: 'Running tunnels for this rule are stopped.',
                confirmLabel: 'Delete',
                destructive: true,
              );
              if (!ok || !context.mounted) return;
              await ref.read(forwardingServiceProvider).stop(rule.id);
              if (context.mounted) await guarded(context, () => ref.read(forwardRepositoryProvider).delete(rule.id));
            },
          ),
        ],
        child: Row(
          children: [
            StatusDot(color: color, size: 8, pulse: starting),
            const SizedBox(width: Space.md),
            Pill(label: '-${rule.type.flag}'),
            // Other machines can connect to it: an import can set this up
            // without the rule editor's warning ever being shown.
            if (Validators.bindsAllInterfaces(rule.bindHost)) ...[
              const SizedBox(width: Space.sm),
              const Pill(label: 'all interfaces', color: StatusColors.warning),
            ],
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rule.displayName).small().medium(),
                  Text(
                    rule.summary,
                    style: TextStyle(
                      fontFamily: monoFont,
                      package: monoPackage,
                      fontSize: 11.5,
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ),
                  if (s?.status == ForwardStatus.failed && s?.error != null)
                    Text(s!.error!, style: const TextStyle(fontSize: 11.5, color: StatusColors.error)),
                ],
              ),
            ),
          ],
        ),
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
      _error = 'Choose a connection.';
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
    if (mounted) setState(() => _portNote = free ? null : 'Port $port is in use on this machine right now.');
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
          Row(
            children: [
              Expanded(
                child: LabeledField(
                  label: 'Type',
                  child: AppSelect<ForwardType>(
                    value: _type,
                    options: ForwardType.values,
                    label: (t) => '${t.label} (-${t.flag})',
                    onChanged: (v) => setState(() => _type = v ?? ForwardType.local),
                  ),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: LabeledField(
                  label: 'Name (optional)',
                  child: TextField(controller: _name),
                ),
              ),
            ],
          ),
          Text(help).xSmall().muted(),
          const SizedBox(height: Space.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: LabeledField(
                  label: _type == ForwardType.remote ? 'Remote bind address' : 'Local bind address',
                  child: TextField(
                    controller: _bindHost,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => _checkPort(),
                  ),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                flex: 2,
                child: LabeledField(
                  label: _type == ForwardType.remote ? 'Remote port' : 'Local port',
                  help: _portNote,
                  child: TextField(
                    controller: _bindPort,
                    keyboardType: TextInputType.number,
                    placeholder: const Text('8080'),
                    onChanged: (_) => _checkPort(),
                  ),
                ),
              ),
            ],
          ),
          if (_type != ForwardType.dynamic)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: LabeledField(
                    label: 'Target host',
                    child: TextField(controller: _targetHost, autocorrect: false, enableSuggestions: false),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  flex: 2,
                  child: LabeledField(
                    label: 'Target port',
                    child: TextField(
                      controller: _targetPort,
                      keyboardType: TextInputType.number,
                      placeholder: const Text('5432'),
                    ),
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
            const Text(
              'Binding to a non-loopback address lets other machines on your network use this tunnel.',
              style: TextStyle(fontSize: 11.5, color: StatusColors.staging),
            ),
          ],
          if (_error != null) ...[const SizedBox(height: Space.md), ErrorPanel(message: _error!)],
        ],
      ),
    );
  }
}
