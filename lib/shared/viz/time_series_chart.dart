import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../core/utilities/format.dart';
import '../widgets/common.dart';
import '../widgets/data_table.dart';
import 'chart_colors.dart';
import 'scales.dart';

/// One sample of a series. A null value is a gap: no sample was taken, or
/// the source could not be reached.
class ChartPoint {
  const ChartPoint(this.time, this.value);
  final DateTime time;
  final double? value;
}

/// A named line on a [TimeSeriesChart].
class ChartSeries {
  const ChartSeries({required this.name, required this.points, required this.slot});

  final String name;

  /// Sorted by time, oldest first.
  final List<ChartPoint> points;

  /// The colour slot ([ChartColors.series]). Tie it to what the series
  /// measures, not to its position, so a series keeps its colour when
  /// others are added or hidden.
  final int slot;
}

/// A horizontal line at a limit or a target, labelled with its name and
/// value.
class ChartReference {
  const ChartReference(this.value, this.label);
  final double value;
  final String label;
}

/// Where things go on a [TimeSeriesChart]. Public for tests.
class ChartGeometry {
  const ChartGeometry({
    required this.plot,
    required this.start,
    required this.end,
    required this.minY,
    required this.maxY,
  });

  final Rect plot;
  final DateTime start;
  final DateTime end;
  final double minY;
  final double maxY;

  int get _span => math.max(1, end.difference(start).inMicroseconds);

  double x(DateTime t) => plot.left + t.difference(start).inMicroseconds / _span * plot.width;

  double y(double v) => plot.bottom - (v - minY) / (maxY - minY) * plot.height;

  DateTime timeAt(double x) =>
      start.add(Duration(microseconds: (((x - plot.left) / plot.width).clamp(0.0, 1.0) * _span).round()));
}

/// Values over time: one to four lines on one value axis.
///
/// Hover (or tap, or focus it and use the arrow keys) to see every series'
/// value at that time. Two measures of different scale belong in two
/// charts, never on a second axis. A single series can be drawn as an area.
/// Place the chart in a [ChartCard] so its data can also be read as a table.
class TimeSeriesChart extends StatefulWidget {
  const TimeSeriesChart({
    super.key,
    required this.series,
    this.start,
    this.end,
    this.minY,
    this.maxY,
    this.format = formatCount,
    this.binary = false,
    this.area = false,
    this.references = const [],
    this.height = 200,
    this.maxGap,
    this.semanticLabel,
    this.emptyLabel = 'No samples yet',
  });

  final List<ChartSeries> series;

  /// The time window shown. Without one it spans the samples.
  final DateTime? start;
  final DateTime? end;

  /// A fixed value range, such as 0 and 100 for a percentage. Without one,
  /// the axis starts at zero for values that are never negative and ends at
  /// a round number above the highest value.
  final double? minY;
  final double? maxY;

  final ValueFormat format;

  /// Values are byte sizes or rates: ticks at whole KB, MB or GB.
  final bool binary;

  /// Shades the area under a single series.
  final bool area;

  final List<ChartReference> references;

  /// The height of the plot and its time axis; a legend adds to it.
  final double height;

  /// Samples further apart than this are not joined: the source was not
  /// sampled in between.
  final Duration? maxGap;

  /// What the chart shows, for screen readers.
  final String? semanticLabel;

  final String emptyLabel;

  @override
  State<TimeSeriesChart> createState() => _TimeSeriesChartState();
}

class _TimeSeriesChartState extends State<TimeSeriesChart> {
  static const _axisBand = 20.0;
  static const _top = 6.0;
  static const _right = 8.0;

  final _focus = FocusNode(debugLabel: 'TimeSeriesChart');
  bool _focused = false;
  DateTime? _hover;
  ChartGeometry? _geometry;

  List<ChartSeries>? _indexedFor;
  List<DateTime> _times = const [];
  Duration _spacing = Duration.zero;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// The sorted times that have a value in any series, and their typical
  /// spacing.
  void _index() {
    if (identical(_indexedFor, widget.series)) return;
    final micros = <int>{
      for (final s in widget.series)
        for (final p in s.points)
          if (p.value?.isFinite ?? false) p.time.microsecondsSinceEpoch,
    }.toList()..sort();
    _times = [for (final m in micros) DateTime.fromMicrosecondsSinceEpoch(m)];
    final gaps = [for (var i = 1; i < micros.length; i++) micros[i] - micros[i - 1]]..sort();
    _spacing = gaps.isEmpty ? Duration.zero : Duration(microseconds: gaps[gaps.length ~/ 2]);
    _indexedFor = widget.series;
    final hover = _hover;
    if (hover != null) _hover = _nearestTime(hover);
  }

  DateTime? _nearestTime(DateTime t) {
    if (_times.isEmpty) return null;
    final i = lowerBound<DateTime>(_times, t);
    if (i <= 0) return _times.first;
    if (i >= _times.length) return _times.last;
    final before = _times[i - 1];
    final after = _times[i];
    return t.difference(before) <= after.difference(t) ? before : after;
  }

  /// The sample of [s] nearest to [t], if one is close enough to belong to
  /// that moment.
  ChartPoint? _pointAt(ChartSeries s, DateTime t) {
    final points = s.points;
    if (points.isEmpty) return null;
    final tolerance = _spacing * 3 ~/ 2;
    final i = lowerBound<ChartPoint>(points, ChartPoint(t, null), compare: (a, b) => a.time.compareTo(b.time));
    ChartPoint? best;
    for (var j = i; j < points.length; j++) {
      final p = points[j];
      if (p.time.difference(t) > tolerance) break;
      if (p.value?.isFinite ?? false) {
        best = p;
        break;
      }
    }
    for (var j = i - 1; j >= 0; j--) {
      final p = points[j];
      if (t.difference(p.time) > tolerance) break;
      if (p.value?.isFinite ?? false) {
        if (best == null || t.difference(p.time) < best.time.difference(t)) best = p;
        break;
      }
    }
    return best;
  }

  (DateTime, DateTime) _window() {
    var start = widget.start ?? _times.first;
    var end = widget.end ?? _times.last;
    if (!end.isAfter(start)) {
      start = start.subtract(const Duration(minutes: 1));
      end = end.add(const Duration(minutes: 1));
    }
    return (start, end);
  }

  (double, double) _range() {
    var lo = double.infinity;
    var hi = double.negativeInfinity;
    for (final s in widget.series) {
      for (final p in s.points) {
        final v = p.value;
        if (v == null || !v.isFinite) continue;
        lo = math.min(lo, v);
        hi = math.max(hi, v);
      }
    }
    for (final r in widget.references) {
      lo = math.min(lo, r.value);
      hi = math.max(hi, r.value);
    }
    if (lo >= 0) lo = 0;
    return (widget.minY ?? lo, widget.maxY ?? hi);
  }

  void _hoverAt(double dx) {
    final g = _geometry;
    if (g == null) return;
    final t = _nearestTime(g.timeAt(dx));
    if (t != _hover) setState(() => _hover = t);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (_times.isEmpty) return KeyEventResult.ignored;
    final current = _hover == null ? _times.length : _times.indexOf(_hover!);
    final int index;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        index = current - 1;
      case LogicalKeyboardKey.arrowRight:
        index = current >= _times.length ? _times.length - 1 : current + 1;
      case LogicalKeyboardKey.home:
        index = 0;
      case LogicalKeyboardKey.end:
        index = _times.length - 1;
      case LogicalKeyboardKey.escape:
        if (_hover == null) return KeyEventResult.ignored;
        setState(() => _hover = null);
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
    setState(() => _hover = _times[index.clamp(0, _times.length - 1)]);
    return KeyEventResult.handled;
  }

  String _summary() {
    final parts = <String>[];
    for (final s in widget.series) {
      final values = [
        for (final p in s.points)
          if (p.value?.isFinite ?? false) p.value!,
      ];
      if (values.isEmpty) {
        parts.add('${s.name}: no samples');
        continue;
      }
      parts.add(
        '${s.name}: latest ${widget.format(values.last)}, '
        'lowest ${widget.format(values.reduce(math.min))}, highest ${widget.format(values.reduce(math.max))}',
      );
    }
    return parts.join('; ');
  }

  String _timeLabel(DateTime t) {
    final (start, end) = _window();
    final l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    final clock = _spacing > Duration.zero && _spacing < const Duration(minutes: 1)
        ? '${two(l.hour)}:${two(l.minute)}:${two(l.second)}'
        : '${two(l.hour)}:${two(l.minute)}';
    if (end.difference(start) <= const Duration(days: 1)) return clock;
    return '${formatTimeLabel(l, const Duration(days: 1))} $clock';
  }

  @override
  Widget build(BuildContext context) {
    _index();
    final theme = Theme.of(context);
    final colors = ChartColors.of(context);
    final labelStyle = DefaultTextStyle.of(context).style.copyWith(
      fontSize: 12,
      height: 1.2,
      color: colors.mutedText,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final Widget plot = _times.isEmpty
        ? Center(child: Text(widget.emptyLabel).small().muted())
        : LayoutBuilder(builder: (context, c) => _plot(context, c.biggest, colors, labelStyle));
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      onFocusChange: (focused) => setState(() {
        _focused = focused;
        if (focused && _hover == null && _times.isNotEmpty) _hover = _times.last;
        if (!focused) _hover = null;
      }),
      child: Semantics(
        container: true,
        label: widget.semanticLabel,
        value: _times.isEmpty ? widget.emptyLabel : _summary(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.series.length > 1) ...[
              ExcludeSemantics(child: ChartLegend(series: widget.series)),
              const SizedBox(height: Space.sm),
            ],
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: _focused ? theme.colorScheme.ring : const Color(0x00000000),
                  width: Targets.focusRingWidth,
                ),
                borderRadius: BorderRadius.circular(theme.radiusMd),
              ),
              child: SizedBox(height: widget.height, child: plot),
            ),
          ],
        ),
      ),
    );
  }

  Widget _plot(BuildContext context, Size size, ChartColors colors, TextStyle labelStyle) {
    final (start, end) = _window();
    final (lo, hi) = _range();
    final scale = NiceScale.of(
      lo,
      hi,
      maxTicks: ((size.height - _axisBand) / 32).floor().clamp(2, 6),
      binary: widget.binary,
    );
    final minY = widget.minY ?? scale.min;
    final maxY = math.max(widget.maxY ?? scale.max, minY + 1e-9);
    final yTicks = [
      for (final t in scale.ticks)
        if (t >= minY - 1e-9 && t <= maxY + 1e-9) t,
    ];
    final yLabels = [for (final t in yTicks) widget.format(t)];
    var labelWidth = 0.0;
    for (final l in yLabels) {
      labelWidth = math.max(labelWidth, _measure(l, labelStyle).width);
    }
    final plotRect = Rect.fromLTRB(labelWidth + Space.sm, _top, size.width - _right, size.height - _axisBand);
    if (plotRect.width < 24 || plotRect.height < 24) return const SizedBox.shrink();
    final g = ChartGeometry(plot: plotRect, start: start, end: end, minY: minY, maxY: maxY);
    _geometry = g;
    final xTicks = TimeTicks.of(start, end, maxTicks: (plotRect.width / 90).floor().clamp(2, 8));
    final hover = _hover;
    final hovered = hover == null
        ? const <(ChartSeries, ChartPoint)>[]
        : [
            for (final s in widget.series)
              if (_pointAt(s, hover) case final p?) (s, p),
          ];
    // Its own layer: hovering one chart repaints that chart, not every chart
    // on the page with it.
    return RepaintBoundary(
      child: MouseRegion(
        onHover: (e) => _hoverAt(e.localPosition.dx),
        onExit: (_) {
          if (!_focused && _hover != null) setState(() => _hover = null);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _hoverAt(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => _hoverAt(d.localPosition.dx),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: TimeSeriesPainter(
                    geometry: g,
                    series: widget.series,
                    colors: colors,
                    labelStyle: labelStyle,
                    yTicks: yTicks,
                    yLabels: yLabels,
                    xTicks: xTicks.ticks,
                    xLabels: [for (final t in xTicks.ticks) xTicks.label(t)],
                    references: widget.references,
                    referenceLabels: [for (final r in widget.references) '${r.label} ${widget.format(r.value)}'],
                    area: widget.area && widget.series.length == 1,
                    maxGap: widget.maxGap,
                    hover: hover,
                    hovered: hovered,
                  ),
                ),
              ),
              if (hover != null && hovered.isNotEmpty) _tooltip(context, g, size, hover, hovered, colors),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tooltip(
    BuildContext context,
    ChartGeometry g,
    Size size,
    DateTime hover,
    List<(ChartSeries, ChartPoint)> hovered,
    ChartColors colors,
  ) {
    final theme = Theme.of(context);
    final x = g.x(hover);
    final onRight = x < size.width / 2;
    final time = _timeLabel(hover);
    final valueStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: colors.text,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final box = Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: Space.sm + 2, vertical: Space.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.popover,
        border: Border.all(color: theme.colorScheme.border),
        borderRadius: BorderRadius.circular(theme.radiusMd),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(time, style: TextStyle(fontSize: 12, color: colors.mutedText)),
          const SizedBox(height: Space.xs),
          for (final (s, p) in hovered)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 2,
                    decoration: BoxDecoration(color: colors.series(s.slot), borderRadius: BorderRadius.circular(1)),
                  ),
                  const SizedBox(width: Space.sm - 2),
                  Text(widget.format(p.value!), style: valueStyle),
                  const SizedBox(width: Space.sm - 2),
                  Flexible(
                    child: Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: colors.mutedText),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    final spoken = '$time: ${[for (final (s, p) in hovered) '${s.name} ${widget.format(p.value!)}'].join(', ')}';
    return Positioned(
      top: g.plot.top,
      left: onRight ? x + 12 : null,
      right: onRight ? null : size.width - x + 12,
      child: IgnorePointer(
        child: Semantics(
          liveRegion: true,
          label: spoken,
          child: ExcludeSemantics(child: box),
        ),
      ),
    );
  }

  static Size _measure(String text, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final size = tp.size;
    tp.dispose();
    return size;
  }
}

/// The names of a chart's series, each beside a short line in its colour.
class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.series});
  final List<ChartSeries> series;

  @override
  Widget build(BuildContext context) {
    final colors = ChartColors.of(context);
    return Wrap(
      spacing: Space.md,
      runSpacing: Space.xs,
      children: [
        for (final s in series)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 2,
                decoration: BoxDecoration(color: colors.series(s.slot), borderRadius: BorderRadius.circular(1)),
              ),
              const SizedBox(width: Space.xs),
              Text(s.name, style: TextStyle(fontSize: 12, color: colors.mutedText)),
            ],
          ),
      ],
    );
  }
}

/// Paints a [TimeSeriesChart]: grid, axis labels, reference lines, series,
/// and the crosshair. Public for tests of its geometry.
class TimeSeriesPainter extends CustomPainter {
  TimeSeriesPainter({
    required this.geometry,
    required this.series,
    required this.colors,
    required this.labelStyle,
    required this.yTicks,
    required this.yLabels,
    required this.xTicks,
    required this.xLabels,
    required this.references,
    required this.referenceLabels,
    required this.area,
    required this.maxGap,
    required this.hover,
    required this.hovered,
  });

  final ChartGeometry geometry;
  final List<ChartSeries> series;
  final ChartColors colors;
  final TextStyle labelStyle;
  final List<double> yTicks;
  final List<String> yLabels;
  final List<DateTime> xTicks;
  final List<String> xLabels;
  final List<ChartReference> references;
  final List<String> referenceLabels;
  final bool area;
  final Duration? maxGap;
  final DateTime? hover;
  final List<(ChartSeries, ChartPoint)> hovered;

  /// The lines of [s] in screen space, broken at gaps and thinned to about
  /// two points per pixel column (keeping each column's lowest and highest
  /// value, so peaks survive).
  List<List<Offset>> runs(ChartSeries s) {
    final g = geometry;
    final result = <List<Offset>>[];
    var run = <Offset>[];
    DateTime? previous;
    for (final p in s.points) {
      final v = p.value;
      final known = v != null && v.isFinite;
      final apart = maxGap != null && previous != null && p.time.difference(previous) > maxGap!;
      if ((!known || apart) && run.isNotEmpty) {
        result.add(run);
        run = [];
      }
      if (!known) {
        previous = null;
        continue;
      }
      previous = p.time;
      run.add(Offset(g.x(p.time), g.y(v)));
    }
    if (run.isNotEmpty) result.add(run);
    return [for (final r in result) r.length > g.plot.width * 2 ? _thin(r) : r];
  }

  static List<Offset> _thin(List<Offset> run) {
    final out = <Offset>[];
    var column = run.first.dx.floor();
    Offset? first;
    Offset? low;
    Offset? high;
    Offset? last;
    void flush() {
      final kept = <Offset>{first!, low!, high!, last!}.toList()..sort((a, b) => a.dx.compareTo(b.dx));
      out.addAll(kept);
    }

    for (final p in run) {
      final c = p.dx.floor();
      if (c != column && first != null) {
        flush();
        first = low = high = last = null;
        column = c;
      }
      first ??= p;
      last = p;
      if (low == null || p.dy > low.dy) low = p;
      if (high == null || p.dy < high.dy) high = p;
    }
    if (first != null) flush();
    return out;
  }

  TextPainter _text(String text, {TextStyle? style}) => TextPainter(
    text: TextSpan(text: text, style: style ?? labelStyle),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  /// A hairline on whole pixels, so it stays one pixel wide.
  static double _crisp(double v) => v.floorToDouble() + 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    final plot = g.plot;

    // Gridlines and value labels; the lowest line is the baseline.
    final grid = Paint()
      ..color = colors.grid
      ..strokeWidth = 1;
    final baseline = Paint()
      ..color = colors.baseline
      ..strokeWidth = 1;
    for (var i = 0; i < yTicks.length; i++) {
      final y = _crisp(g.y(yTicks[i]));
      final isBase = (yTicks[i] - g.minY).abs() < 1e-9;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), isBase ? baseline : grid);
      final tp = _text(yLabels[i]);
      tp.paint(canvas, Offset(plot.left - Space.sm - tp.width, y - tp.height / 2));
      tp.dispose();
    }
    if (yTicks.isEmpty || (yTicks.first - g.minY).abs() > 1e-9) {
      final y = _crisp(plot.bottom);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), baseline);
    }

    // Time labels, skipping any that would overlap the one before.
    var lastRight = double.negativeInfinity;
    for (var i = 0; i < xTicks.length; i++) {
      final x = g.x(xTicks[i]);
      if (x < plot.left - 0.5 || x > plot.right + 0.5) continue;
      final tp = _text(xLabels[i]);
      final left = (x - tp.width / 2).clamp(0.0, math.max(0.0, size.width - tp.width)).toDouble();
      if (left >= lastRight + Space.sm) {
        tp.paint(canvas, Offset(left, plot.bottom + 4));
        lastRight = left + tp.width;
      }
      tp.dispose();
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plot.left, plot.top - 2, plot.right + 2, plot.bottom + 1));

    // Reference lines: dashed, under the data.
    final dash = Paint()
      ..color = colors.mutedText
      ..strokeWidth = 1;
    for (final r in references) {
      if (r.value < g.minY || r.value > g.maxY) continue;
      final y = g.y(r.value);
      for (var x = plot.left; x < plot.right; x += 10) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 6, plot.right), y), dash);
      }
    }

    // Series, in order, each in its own colour.
    for (final s in series) {
      final color = colors.series(s.slot);
      final line = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final floor = g.y(0.0.clamp(g.minY, g.maxY).toDouble());
      for (final run in runs(s)) {
        if (run.length == 1) {
          canvas.drawCircle(run.single, 2, Paint()..color = color);
          continue;
        }
        final path = Path()..moveTo(run.first.dx, run.first.dy);
        for (final p in run.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        if (area) {
          final fill = Path.from(path)
            ..lineTo(run.last.dx, floor)
            ..lineTo(run.first.dx, floor)
            ..close();
          canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.1));
        }
        canvas.drawPath(path, line);
      }
    }
    canvas.restore();

    // Reference labels, at the right end of their line.
    for (var i = 0; i < references.length; i++) {
      final r = references[i];
      if (r.value < g.minY || r.value > g.maxY) continue;
      final tp = _text(referenceLabels[i]);
      final offset = Offset(plot.right - tp.width - 2, g.y(r.value) - tp.height - 2);
      canvas.drawRect((offset & tp.size).inflate(2), Paint()..color = colors.surface.withValues(alpha: 0.85));
      tp.paint(canvas, offset);
      tp.dispose();
    }

    // The crosshair and the hovered samples.
    final t = hover;
    if (t != null) {
      final x = _crisp(g.x(t));
      canvas.drawLine(
        Offset(x, plot.top),
        Offset(x, plot.bottom),
        Paint()
          ..color = colors.mutedText.withValues(alpha: 0.6)
          ..strokeWidth = 1,
      );
      for (final (s, p) in hovered) {
        final c = Offset(g.x(p.time), g.y(p.value!));
        canvas.drawCircle(c, 6, Paint()..color = colors.surface);
        canvas.drawCircle(c, 4, Paint()..color = colors.series(s.slot));
      }
    }
  }

  @override
  bool shouldRepaint(TimeSeriesPainter old) => true;
}

/// The samples of a chart as a table: one row per time, newest first, one
/// column per series. A chart's equal for reading exact values, and for
/// screen readers.
class ChartTable extends StatelessWidget {
  const ChartTable({super.key, required this.series, this.format = formatCount, this.height = 240});

  final List<ChartSeries> series;
  final ValueFormat format;
  final double height;

  @override
  Widget build(BuildContext context) {
    final byTime = <int, List<double?>>{};
    for (var i = 0; i < series.length; i++) {
      for (final p in series[i].points) {
        final v = p.value;
        if (v == null || !v.isFinite) continue;
        (byTime[p.time.microsecondsSinceEpoch] ??= List<double?>.filled(series.length, null))[i] = v;
      }
    }
    final rows = [for (final e in byTime.entries) (time: DateTime.fromMicrosecondsSinceEpoch(e.key), values: e.value)];
    return SizedBox(
      height: height,
      child: DataTableView<({DateTime time, List<double?> values})>(
        semanticLabel: 'Samples',
        rows: rows,
        rowKey: (r) => '${r.time.microsecondsSinceEpoch}',
        sortColumn: 0,
        sortAscending: false,
        emptyLabel: 'No samples yet',
        columns: [
          DataTableColumn(label: 'Time', width: 150, text: (r) => _fullTime(r.time), sortBy: (r) => r.time),
          for (var i = 0; i < series.length; i++)
            DataTableColumn(
              label: series[i].name,
              numeric: true,
              minWidth: 90,
              text: (r) => r.values[i] == null ? '—' : format(r.values[i]!),
              sortBy: (r) => r.values[i],
            ),
        ],
      ),
    );
  }

  static String _fullTime(DateTime t) {
    final l = t.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
  }
}

/// A titled card for a [TimeSeriesChart], with a button that shows the
/// same data as a table: how to read exact values without hovering.
class ChartCard extends StatefulWidget {
  const ChartCard({super.key, required this.title, required this.chart, this.trailing});

  final String title;
  final TimeSeriesChart chart;

  /// Shown in the heading, before the table button: the current value, say.
  final Widget? trailing;

  @override
  State<ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends State<ChartCard> {
  bool _table = false;

  @override
  Widget build(BuildContext context) {
    final chart = widget.chart;
    return SectionCard(
      title: widget.title,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?widget.trailing,
          const SizedBox(width: Space.xs),
          IconAction(
            icon: _table ? LucideIcons.chartLine : LucideIcons.table,
            tooltip: _table ? 'Show ${widget.title} as a chart' : 'Show ${widget.title} as a table',
            onPressed: () => setState(() => _table = !_table),
          ),
        ],
      ),
      child: _table
          ? ChartTable(
              series: chart.series,
              format: chart.format,
              height: chart.height + (chart.series.length > 1 ? 24 : 0),
            )
          : chart,
    );
  }
}
