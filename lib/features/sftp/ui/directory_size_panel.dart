import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/utilities/format.dart';
import '../../../shared/widgets/common.dart';
import '../directory_size.dart';

/// A folder's size: progress while it is measured, then the result, which
/// stays until dismissed. An incomplete or cancelled result says so and
/// shows its total as a lower bound; a cached one is labelled as cached.
class DirectorySizePanel extends StatelessWidget {
  const DirectorySizePanel({
    super.key,
    required this.result,
    required this.onCancel,
    required this.onRecalculate,
    required this.onDismiss,
  });

  final DirectorySizeResult result;
  final VoidCallback onCancel;
  final VoidCallback onRecalculate;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final r = result;
    final running = r.status == DirectorySizeStatus.running;
    final exact = r.status == DirectorySizeStatus.complete;
    final color = switch (r.status) {
      DirectorySizeStatus.running => cs.mutedForeground,
      DirectorySizeStatus.complete => StatusColors.success,
      DirectorySizeStatus.incomplete || DirectorySizeStatus.cancelled => StatusColors.warning,
      DirectorySizeStatus.failed => StatusColors.danger,
    };
    final total = r.status == DirectorySizeStatus.failed ? '—' : '${exact ? '' : '≥ '}${formatBytes(r.bytes)}';
    // Laid out side by side, not joined into one string.
    final counts = [
      '${formatCount(r.files)} ${r.files == 1 ? 'file' : 'files'}',
      '${formatCount(r.directories)} ${r.directories == 1 ? 'folder' : 'folders'}',
      if (r.symlinks > 0) '${formatCount(r.symlinks)} ${r.symlinks == 1 ? 'link' : 'links'} not followed',
    ];
    const figures = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
    final status = switch (r.status) {
      DirectorySizeStatus.running => 'Calculating… ${formatDuration(r.elapsed)}',
      DirectorySizeStatus.complete => 'Complete in ${_elapsed(r.elapsed)}',
      DirectorySizeStatus.incomplete =>
        'Incomplete: ${r.unreadable.length} ${r.unreadable.length == 1 ? 'folder' : 'folders'} could not be read',
      DirectorySizeStatus.cancelled => 'Cancelled after ${_elapsed(r.elapsed)}: partial total',
      DirectorySizeStatus.failed => r.error ?? 'Could not read the folder',
    };

    return Semantics(
      container: true,
      liveRegion: !running,
      label: 'Size of ${r.name}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.xs, Space.sm),
        decoration: BoxDecoration(
          color: cs.card,
          border: Border(top: BorderSide(color: cs.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(LucideIcons.sigma, size: 14, color: color),
                const SizedBox(width: Space.sm),
                Flexible(child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis).small().semiBold()),
                const SizedBox(width: Space.sm),
                Text(total, style: figures.copyWith(fontSize: 14, fontWeight: FontWeight.w500)),
                if (r.cached) ...[const SizedBox(width: Space.sm), const Pill(label: 'Cached')],
                const Spacer(),
                if (running)
                  GhostButton(size: ButtonSize.small, onPressed: onCancel, child: const Text('Cancel'))
                else
                  GhostButton(
                    size: ButtonSize.small,
                    leading: const Icon(LucideIcons.refreshCw, size: 12),
                    onPressed: onRecalculate,
                    child: const Text('Recalculate'),
                  ),
                IconAction(icon: LucideIcons.x, tooltip: 'Dismiss', size: 13, onPressed: onDismiss),
              ],
            ),
            const SizedBox(height: Space.xxs),
            Wrap(
              spacing: Space.md,
              children: [for (final c in counts) Text(c, style: figures).xSmall().muted()],
            ),
            Wrap(
              spacing: Space.md,
              children: [
                Text(
                  status,
                  style: figures.copyWith(
                    fontSize: 12,
                    color: exact || running ? cs.mutedForeground : StatusColors.text(color, theme.brightness),
                  ),
                ),
                if (r.cached) Text('Measured ${formatRelative(r.startedAt)}').xSmall().muted(),
              ],
            ),
            if (running && r.currentPath != null)
              Text(
                r.currentPath!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: monoFont, fontSize: 12, color: cs.mutedForeground),
              ),
            if (running) ...[const SizedBox(height: Space.xs), const LinearProgressIndicator(minHeight: 2)],
          ],
        ),
      ),
    );
  }

  static String _elapsed(Duration d) => d.inMilliseconds < 1000 ? '${d.inMilliseconds} ms' : formatDuration(d);
}
