import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';

/// Colours for charts, by the job each one does.
///
/// Series colours are given out in this fixed order and never cycled: past
/// [maxSeries], fold the rest into "Other" or draw small multiples. The order
/// keeps neighbouring series apart for colour-blind readers. Both sets were
/// checked (lightness band, chroma, colour-blind and normal separation of
/// neighbours, contrast) against this app's card colours, white and
/// `#111114`. In light mode slots 2 to 5 have less than 3:1 contrast with
/// the card, so a chart that uses them must also offer its table view, as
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
      grid: cs.border,
      baseline: dark ? const Color(0xFF474747) : const Color(0xFFC2C2C2),
      text: cs.foreground,
      mutedText: cs.mutedForeground,
    );
  }

  /// The most series one chart can tell apart by colour.
  static const maxSeries = 8;

  static const _light = [
    Color(0xFF257DE0), // blue
    Color(0xFFF47230), // orange
    Color(0xFF00B894), // aqua
    Color(0xFFF2A600), // yellow
    Color(0xFFEE7FAC), // magenta
    Color(0xFF008A17), // green
    Color(0xFF6A4CE2), // violet
    Color(0xFFEC4647), // red
  ];

  static const _dark = [
    Color(0xFF338CED),
    Color(0xFFE76624),
    Color(0xFF00A888),
    Color(0xFFD28E05),
    Color(0xFFE24D8B),
    Color(0xFF0AAC23),
    Color(0xFF9887EF),
    Color(0xFFEB6263),
  ];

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
