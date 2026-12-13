import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart';

import 'chart_colors.dart';

/// A small line of recent values with no axes, for a tile or a list row.
///
/// Values are evenly spaced, oldest first; a null is a gap (no sample). The
/// line is drawn in the muted colour and the latest value as a dot in
/// [accent], so the current figure stands out from its history. Give the
/// figure itself in text beside it: a sparkline shows a shape, not values.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.min,
    this.max,
    this.color,
    this.accent,
    this.height = 28,
    this.width,
    this.semanticLabel,
  });

  final List<double?> values;

  /// A fixed range, such as 0 and 100 for a percentage. Without one the
  /// line spans the values it has.
  final double? min;
  final double? max;

  final Color? color;
  final Color? accent;
  final double height;
  final double? width;

  /// What the line shows, for screen readers. Without it the sparkline is
  /// left out of the semantics tree, as decoration beside its figure.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = ChartColors.of(context);
    final paint = SizedBox(
      height: height,
      width: width ?? double.infinity,
      child: CustomPaint(
        painter: SparklinePainter(
          values: values,
          min: min,
          max: max,
          line: color ?? colors.mutedText,
          accent: accent ?? colors.series(0),
          surface: colors.surface,
        ),
      ),
    );
    final label = semanticLabel;
    return label == null
        ? ExcludeSemantics(child: paint)
        : Semantics(
            label: label,
            child: ExcludeSemantics(child: paint),
          );
  }
}

/// Paints a [Sparkline]. Public for tests of its geometry.
class SparklinePainter extends CustomPainter {
  SparklinePainter({
    required this.values,
    required this.line,
    required this.accent,
    required this.surface,
    this.min,
    this.max,
  });

  final List<double?> values;
  final double? min;
  final double? max;
  final Color line;
  final Color accent;
  final Color surface;

  /// Room for the end dot (radius 4) and its ring (2).
  static const inset = 6.0;

  /// The points to draw, in runs broken at gaps, for a canvas of [size].
  List<List<Offset>> runs(Size size) {
    final known = [
      for (final v in values)
        if (v != null && v.isFinite) v,
    ];
    if (known.isEmpty || size.width <= inset * 2 || size.height <= inset * 2) return const [];
    var lo = min ?? known.reduce(math.min);
    var hi = max ?? known.reduce(math.max);
    if (hi <= lo) {
      // A flat line sits in the middle.
      lo -= 1;
      hi += 1;
    }
    final left = inset / 2;
    final right = size.width - inset;
    final top = inset;
    final bottom = size.height - inset;
    final step = values.length < 2 ? 0.0 : (right - left) / (values.length - 1);
    final result = <List<Offset>>[];
    var run = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null || !v.isFinite) {
        if (run.isNotEmpty) result.add(run);
        run = [];
        continue;
      }
      final x = values.length < 2 ? right : left + i * step;
      final y = bottom - ((v.clamp(lo, hi) - lo) / (hi - lo)) * (bottom - top);
      run.add(Offset(x, y));
    }
    if (run.isNotEmpty) result.add(run);
    return result;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final all = runs(size);
    if (all.isEmpty) return;
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final run in all) {
      if (run.length == 1) {
        canvas.drawCircle(run.single, 1.5, Paint()..color = line);
        continue;
      }
      final path = Path()..moveTo(run.first.dx, run.first.dy);
      for (final p in run.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, stroke);
    }
    // The latest value, if it is known.
    final last = values.isEmpty ? null : values.last;
    if (last != null && last.isFinite) {
      final end = all.last.last;
      canvas.drawCircle(end, 6, Paint()..color = surface);
      canvas.drawCircle(end, 4, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(SparklinePainter old) =>
      !identical(old.values, values) ||
      old.min != min ||
      old.max != max ||
      old.line != line ||
      old.accent != accent ||
      old.surface != surface;
}
