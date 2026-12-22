import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/viz/sparkline.dart';
import '../../../shared/viz/usage_bar.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../monitor_providers.dart';
import '../server_monitor.dart';
import 'monitor_view.dart';

/// A watched server on the overview: its state and the main figures, with
/// their recent shape. Opening it shows the server in full. Its leading
/// edge carries the environment rail of its connection.
class ServerCard extends ConsumerWidget {
  const ServerCard({
    super.key,
    required this.connectionId,
    required this.profile,
    required this.onOpen,
    required this.onRemove,
    this.width,
  });

  final String connectionId;

  /// The saved connection; null when it was deleted.
  final ConnectionProfile? profile;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final double? width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = profile;
    if (p == null) {
      return _Frame(
        width: width,
        title: 'Deleted server',
        subtitle: 'This server is no longer saved.',
        trailing: GhostButton(size: ButtonSize.small, onPressed: onRemove, child: const Text('Stop watching')),
        child: const SizedBox.shrink(),
      );
    }
    final environment = ref.watch(connectionEnvironmentProvider(connectionId));
    final s = ref.watch(serverMonitorProvider(connectionId));
    final controller = ref.read(serverMonitorProvider(connectionId).notifier);
    final r = s.latest;
    final notice = phaseNotice(context, s, onRetry: controller.retry, compact: true);
    final recent = s.recent;

    Widget figure(String label, String value, {List<double?>? trend, double? min, double? max}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xxs + 1),
      child: Row(
        children: [
          SizedBox(width: _labelWidth, child: Text(label).xSmall().muted()),
          SizedBox(
            width: 92,
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (trend != null)
            Expanded(
              child: Sparkline(values: trend, min: min, max: max, height: 22),
            )
          else
            const Spacer(),
        ],
      ),
    );

    final memory = r?.memory;
    final disks = [
      for (final f in r?.filesystems ?? const <FilesystemUsage>[])
        if (!f.isPseudo) f,
    ]..sort((a, b) => (b.usedPercent ?? 0).compareTo(a.usedPercent ?? 0));
    final fullest = disks.firstOrNull;

    return _Frame(
      width: width,
      onTap: onOpen,
      title: p.name,
      subtitle: '${p.username}@${p.host}${p.port == 22 ? '' : ':${p.port}'}',
      monoSubtitle: true,
      environment: environment,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PhasePill(state: s),
          MenuIconButton(
            size: 16,
            tooltip: 'More actions for "${p.name}"',
            items: () => [
              MenuButton(
                leading: const Icon(LucideIcons.chartLine, size: 14),
                onPressed: (_) => onOpen(),
                child: const Text('Open'),
              ),
              if (s.phase == MonitorPhase.paused)
                MenuButton(
                  leading: const Icon(LucideIcons.play, size: 14),
                  onPressed: (_) => controller.resume(),
                  child: const Text('Resume'),
                )
              else if (!s.stopped)
                MenuButton(
                  leading: const Icon(LucideIcons.pause, size: 14),
                  onPressed: (_) => controller.pause(),
                  child: const Text('Pause'),
                ),
              const MenuDivider(),
              MenuButton(
                leading: const Icon(LucideIcons.eyeOff, size: 14),
                onPressed: (_) => onRemove(),
                child: const Text('Stop watching'),
              ),
            ],
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (notice != null && (r == null || s.stopped)) ...[
            notice,
          ] else ...[
            figure(
              'CPU',
              r?.cpuPercent == null ? '—' : formatPercent(r!.cpuPercent!),
              trend: [for (final x in recent) x.cpuPercent],
              min: 0,
              max: 100,
            ),
            figure(
              'Memory',
              memory == null ? '—' : formatPercent(memory.usedPercent ?? 0),
              trend: [for (final x in recent) x.memory?.usedPercent],
              min: 0,
              max: 100,
            ),
            figure(
              'Load (1 min)',
              r?.load == null ? '—' : r!.load!.one.toStringAsFixed(2),
              trend: [for (final x in recent) x.load?.one],
              min: 0,
            ),
            figure(
              'Received',
              r?.rxPerSecond == null ? '—' : formatRate(r!.rxPerSecond!),
              trend: [for (final x in recent) x.rxPerSecond],
              min: 0,
            ),
            if (fullest != null) ...[
              const SizedBox(height: Space.xs),
              UsageBar(
                label: printable(fullest.mountPoint),
                fraction: fullest.usedPercent == null ? null : fullest.usedPercent! / 100,
                detail: '${formatBytes(fullest.usedBytes)} used, ${formatBytes(fullest.availableBytes)} free',
                labelWidth: _labelWidth,
                monoLabel: true,
              ),
            ],
            if (notice != null) ...[const SizedBox(height: Space.sm), notice],
          ],
          if (s.facts != null) ...[
            const SizedBox(height: Space.sm),
            Text(factsLine(s.facts), maxLines: 1, overflow: TextOverflow.ellipsis).xSmall().muted(),
          ],
          if (s.phase == MonitorPhase.paused && r != null) ...[
            const SizedBox(height: Space.xs),
            Text('Paused. Last figures ${formatRelative(r.at)}.').xSmall().muted(),
          ],
        ],
      ),
    );
  }
}

/// The width of the figure labels, shared by the usage bar below them so
/// that every row lines up.
const _labelWidth = 84.0;

class _Frame extends StatefulWidget {
  const _Frame({
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.child,
    this.monoSubtitle = false,
    this.environment = EnvironmentTag.none,
    this.onTap,
    this.width,
  });

  final String title;
  final String subtitle;

  /// The subtitle is an address (user@host), set in the mono face.
  final bool monoSubtitle;
  final EnvironmentTag environment;
  final Widget trailing;
  final Widget child;
  final VoidCallback? onTap;
  final double? width;

  @override
  State<_Frame> createState() => _FrameState();
}

class _FrameState extends State<_Frame> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final _Frame(:title, :subtitle, :monoSubtitle, :environment, :trailing, :child, :width) = widget;
    final name = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    );
    final heading = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (environment == EnvironmentTag.none)
                name
              else
                TitleWithPills(
                  title: name,
                  pills: [Pill(label: environment.label, color: AppTheme.environmentColor(environment.name))],
                ),
              const SizedBox(height: Space.xxs),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: cs.mutedForeground, fontFamily: monoSubtitle ? monoFont : null),
              ),
            ],
          ),
        ),
        trailing,
      ],
    );
    final body = Container(
      width: width,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cs.card,
        border: Border.all(color: _focused ? cs.ring : cs.border, width: _focused ? Targets.focusRingWidth : 1),
        borderRadius: BorderRadius.circular(theme.radiusLg),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.sm, Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                heading,
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.only(right: Space.sm),
                  child: child,
                ),
              ],
            ),
          ),
          // The environment rail runs the height of the card's leading edge.
          Positioned(left: 0, top: 0, bottom: 0, child: EnvironmentRail(environment: environment)),
        ],
      ),
    );
    final tap = widget.onTap;
    if (tap == null) return body;
    return Semantics(
      button: true,
      label: 'Open $title',
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => tap())},
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: tap, child: body),
      ),
    );
  }
}
