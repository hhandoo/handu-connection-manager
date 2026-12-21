import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';
import 'sparkline.dart';

/// One figure with its label: a count on the dashboard, a current value on
/// a server's overview. [trend] adds a sparkline of recent values under it.
class StatTile extends StatelessWidget {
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

  /// Colours the icon and the figure, for a state: online, failed.
  final Color? accent;
  final VoidCallback? onTap;
  final double width;

  /// Recent values, oldest first; null for a missed sample.
  final List<double?>? trend;
  final double? trendMin;
  final double? trendMax;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = this.trend;
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: Container(
          width: width,
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(
            color: theme.colorScheme.card,
            border: Border.all(color: theme.colorScheme.border),
            borderRadius: BorderRadius.circular(theme.radiusLg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: accent ?? theme.colorScheme.mutedForeground),
                  const SizedBox(width: Space.md),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: accent ?? theme.colorScheme.foreground,
                          ),
                        ),
                        // Two lines before it is cut: a narrow tile keeps the whole label.
                        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis).xSmall().muted(),
                      ],
                    ),
                  ),
                ],
              ),
              if (trend != null && trend.isNotEmpty) ...[
                const SizedBox(height: Space.sm),
                Sparkline(values: trend, min: trendMin, max: trendMax, height: 24),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
