import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import 'chart_colors.dart';

/// How close a usage is to its limit.
enum UsageLevel {
  normal(null, null),
  high('High', LucideIcons.triangleAlert),
  critical('Critical', LucideIcons.octagonAlert);

  const UsageLevel(this.label, this.icon);

  /// Shown with the icon, so the level never rests on colour alone.
  final String? label;
  final IconData? icon;

  static UsageLevel of(double? fraction, {double warnAt = 0.8, double criticalAt = 0.9}) {
    if (fraction == null || !fraction.isFinite) return normal;
    if (fraction >= criticalAt) return critical;
    if (fraction >= warnAt) return high;
    return normal;
  }
}

/// How full something is, against its limit: a disk, memory, a quota.
///
/// The bar is the first series colour, turning to the warning colour at
/// [warnAt] and the danger colour at [criticalAt]; from [warnAt] on an icon
/// and a word ("High", "Critical") say so too. The track is a light step of
/// the fill's own colour. On narrow widths the bar moves under its label.
/// Several bars in a column line up when they share [labelWidth].
class UsageBar extends StatelessWidget {
  const UsageBar({
    super.key,
    required this.label,
    required this.fraction,
    this.detail,
    this.warnAt = 0.8,
    this.criticalAt = 0.9,
    this.labelWidth = 120,
    this.monoLabel = false,
  });

  final String label;

  /// Used over total, from 0 to 1; null when not known.
  final double? fraction;

  /// The amounts behind the share: `3.1 GB of 8 GB`.
  final String? detail;
  final double warnAt;
  final double criticalAt;
  final double labelWidth;

  /// The label is something a person might type: a mount point, a path.
  final bool monoLabel;

  static const _valueWidth = 48.0;

  @override
  Widget build(BuildContext context) {
    final f = fraction;
    final known = f != null && f.isFinite;
    final level = UsageLevel.of(f, warnAt: warnAt, criticalAt: criticalAt);
    final percent = known ? formatPercent(f * 100) : '—';
    final colors = ChartColors.of(context);
    final fill = switch (level) {
      UsageLevel.normal => colors.series(0),
      UsageLevel.high => StatusColors.warning,
      UsageLevel.critical => StatusColors.danger,
    };
    final notes = [?level.label, ?detail];
    final spoken = [percent, ...notes].join(', ');
    // The fill's colour, legible as text and as an icon on the card.
    final levelText = StatusColors.text(fill, Theme.of(context).brightness);
    final value = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (level.icon != null) ...[Icon(level.icon, size: 12, color: levelText), const SizedBox(width: Space.xs)],
        Text(
          percent,
          style: TextStyle(fontSize: 13, color: colors.text, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
    final name = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 13, fontFamily: monoLabel ? monoFont : null),
    );
    final levelLabel = level.label;
    final note = notes.isEmpty
        ? null
        : Text.rich(
            TextSpan(
              children: [
                if (levelLabel != null)
                  TextSpan(
                    text: levelLabel,
                    style: TextStyle(color: levelText, fontWeight: FontWeight.w500),
                  ),
                if (levelLabel != null && detail != null) const TextSpan(text: ', '),
                if (detail != null) TextSpan(text: detail),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: colors.mutedText),
          );
    final bar = _Bar(fraction: known ? f.clamp(0.0, 1.0) : 0, color: fill, known: known);
    return Semantics(
      label: label,
      value: spoken,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth >= labelWidth + _valueWidth + 160) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      SizedBox(width: labelWidth, child: name),
                      const SizedBox(width: Space.md),
                      Expanded(child: bar),
                      const SizedBox(width: Space.md),
                      SizedBox(
                        width: _valueWidth,
                        child: Align(alignment: Alignment.centerRight, child: value),
                      ),
                    ],
                  ),
                  if (note != null)
                    Padding(
                      padding: EdgeInsets.only(left: labelWidth + Space.md, top: 2),
                      child: note,
                    ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: Space.sm),
                    value,
                  ],
                ),
                const SizedBox(height: Space.xs),
                bar,
                if (note != null) ...[const SizedBox(height: 2), note],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.color, required this.known});
  final double fraction;
  final Color color;
  final bool known;

  @override
  Widget build(BuildContext context) {
    final track = known ? color.withValues(alpha: 0.18) : Theme.of(context).colorScheme.muted;
    return LayoutBuilder(
      builder: (context, c) => Container(
        height: 8,
        decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(4)),
        alignment: Alignment.centerLeft,
        child: fraction <= 0
            ? null
            : Container(
                width: c.maxWidth * fraction,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
              ),
      ),
    );
  }
}
