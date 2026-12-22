import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';

/// Colours for charts, by the job each one does.
///
/// Series colours are given out in this fixed order and never cycled: past
/// [maxSeries], fold the rest into "Other" or draw small multiples. No chart
/// in the app draws more: the monitor's charts have at most three lines and
/// a comparison at most four servers.
///
/// The hues (teal, magenta, lime, indigo) keep clear of every colour that
/// already means something here: the environments (red, orange, blue,
/// violet), the states (green, amber, grey) and the crest's gold accent, so
/// a line on a chart is never read as production, a warning or a selection.
/// Each pair was checked against the card colours, white and `#17171A`:
/// at least 4:1 in light mode and 5.5:1 in dark mode, enough for a 2 px
/// line. A chart that relies on colour also offers its table view, as
/// [ChartCard] does.
///
/// Status colours ([StatusColors]) are kept for states: a series that means
/// good or bad uses them, an ordinary series never does.
class ChartColors {
  const ChartColors._({
    required this._series,
    required this.surface,
    required this.grid,
    required this.baseline,
    required this.text,
    required this.mutedText,
  });

  factory ChartColors.of(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    return ChartColors._(
      series: dark ? _dark : _light,
      surface: cs.card,
      // Gridlines sit just above the card: there to read against, not to see.
      grid: cs.border.withValues(alpha: 0.7),
      baseline: dark ? const Color(0xFF3E3E46) : const Color(0xFFC9C9CF),
      text: cs.foreground,
      mutedText: cs.mutedForeground,
    );
  }

  /// The most series one chart can tell apart by colour.
  static const maxSeries = 4;

  static const _light = [
    Color(0xFF0E8C8A), // teal
    Color(0xFFC0398C), // magenta
    Color(0xFF6A8A12), // lime
    Color(0xFF5458D6), // indigo
  ];

  static const _dark = [Color(0xFF2EC4BE), Color(0xFFE066B3), Color(0xFFA2C843), Color(0xFF8E92F7)];

  final List<Color> _series;

  /// The card the chart sits on; also the gap and the ring around marks.
  final Color surface;

  /// Hairline gridlines.
  final Color grid;

  /// The line along the bottom of the plot.
  final Color baseline;

  /// Values.
  final Color text;

  /// Axis labels, legends, reference lines and series shown only for context.
  final Color mutedText;

  /// The colour of series [slot], counted from 0.
  Color series(int slot) {
    assert(slot >= 0 && slot < maxSeries, 'Fold series past $maxSeries into "Other".');
    return _series[slot.clamp(0, maxSeries - 1)];
  }
}
