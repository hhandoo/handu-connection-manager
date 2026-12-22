import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';
import 'sparkline.dart';

/// One figure with its label: a count on the dashboard, a current value on
/// a server's overview. [trend] adds a sparkline of recent values under it.
///
/// A compact pair, read left to right: the label, then its figure in
/// tabular digits, so tiles side by side line up and stay quiet. A tile
/// with [onTap] can be reached with the keyboard and opened with Enter.
class StatTile extends StatefulWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.accent,
    this.onTap,
    this.width = 168,
    this.trend,
    this.trendMin,
    this.trendMax,
  });

  final IconData icon;
  final String label;
  final String value;

  /// Colours the icon and the figure, for a state: online, failed. The
  /// label still says what the figure is, so the colour is never alone.
  final Color? accent;
  final VoidCallback? onTap;
  final double width;

  /// Recent values, oldest first; null for a missed sample.
  final List<double?>? trend;
  final double? trendMin;
  final double? trendMax;

  @override
  State<StatTile> createState() => _StatTileState();
}

class _StatTileState extends State<StatTile> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final trend = widget.trend;
    final accent = widget.accent;
    final stateColor = accent == null ? null : StatusColors.text(accent, theme.brightness);
    final onTap = widget.onTap;
    final tile = Container(
      width: widget.width,
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm + 2),
      decoration: BoxDecoration(
        color: _hovered && onTap != null ? cs.muted : cs.card,
        border: Border.all(color: _focused ? cs.ring : cs.border, width: _focused ? Targets.focusRingWidth : 1),
        borderRadius: BorderRadius.circular(theme.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(widget.icon, size: 14, color: stateColor ?? cs.mutedForeground),
              const SizedBox(width: Space.sm),
              // Two lines before it is cut: a narrow tile keeps the whole label.
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, height: 1.3, color: cs.mutedForeground),
                ),
              ),
              const SizedBox(width: Space.sm),
              Text(
                widget.value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: stateColor ?? cs.foreground,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (trend != null && trend.isNotEmpty) ...[
            const SizedBox(height: Space.xs + 2),
            Sparkline(values: trend, min: widget.trendMin, max: widget.trendMax, height: 20),
          ],
        ],
      ),
    );
    if (onTap == null) return tile;
    return Semantics(
      button: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onTap())},
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: tile),
      ),
    );
  }
}
