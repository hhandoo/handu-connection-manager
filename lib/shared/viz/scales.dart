import 'dart:math' as math;

/// Formats a value for an axis label or a tooltip.
typedef ValueFormat = String Function(double value);

/// Round tick values for a value axis: steps of 1, 2, 2.5 or 5 times a power
/// of ten, covering the data. With [binary], byte sizes get steps in whole
/// KB, MB or GB (powers of 1024), so ticks read `2 GB`, `4 GB`.
class NiceScale {
  const NiceScale._(this.min, this.max, this.step);

  factory NiceScale.of(double lo, double hi, {int maxTicks = 5, bool binary = false}) {
    var a = lo.isFinite ? lo : 0.0;
    var b = hi.isFinite ? hi : 1.0;
    if (b < a) (a, b) = (b, a);
    if (a == b) {
      // A flat series: give it room above, and below unless it sits at zero.
      final pad = a == 0 ? 1.0 : a.abs() * 0.1;
      a = a >= 0 && a - pad < 0 ? 0 : a - pad;
      b += pad;
    }
    var unit = 1.0;
    if (binary) {
      while (math.max(a.abs(), b.abs()) / unit >= 1024) {
        unit *= 1024;
      }
    }
    final raw = (b - a) / unit / math.max(1, maxTicks - 1);
    final magnitude = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final normal = raw / magnitude;
    final nice = normal <= 1
        ? 1.0
        : normal <= 2
        ? 2.0
        : normal <= 2.5
        ? 2.5
        : normal <= 5
        ? 5.0
        : 10.0;
    final step = nice * magnitude * unit;
    final min = _clean((a / step).floor() * step);
    final max = _clean((b / step).ceil() * step);
    return NiceScale._(min, max > min ? max : min + step, step);
  }

  final double min;
  final double max;
  final double step;

  List<double> get ticks {
    final n = ((max - min) / step).round();
    return [for (var i = 0; i <= n; i++) _clean(min + i * step)];
  }

  /// Removes floating-point noise: 0.30000000000000004 becomes 0.3.
  static double _clean(double v) => double.parse(v.toStringAsPrecision(12));
}

/// Tick times for a time axis, at a round interval aligned to the local
/// clock, and their labels.
class TimeTicks {
  const TimeTicks._(this.ticks, this.interval);

  factory TimeTicks.of(DateTime start, DateTime end, {int maxTicks = 6}) {
    if (!end.isAfter(start)) return TimeTicks._([start], const Duration(minutes: 1));
    final span = end.difference(start).inMilliseconds;
    var interval = _steps.last;
    for (final s in _steps) {
      if (span / s.inMilliseconds <= math.max(1, maxTicks)) {
        interval = s;
        break;
      }
    }
    final local = start.toLocal();
    final midnight = DateTime(local.year, local.month, local.day);
    final ticks = <DateTime>[];
    if (interval >= const Duration(days: 1)) {
      var t = midnight;
      while (t.isBefore(local)) {
        t = DateTime(t.year, t.month, t.day + interval.inDays);
      }
      while (!t.isAfter(end) && ticks.length < 100) {
        ticks.add(t);
        t = DateTime(t.year, t.month, t.day + interval.inDays);
      }
    } else {
      final since = local.difference(midnight).inMilliseconds;
      var t = midnight.add(interval * (since / interval.inMilliseconds).ceil());
      while (!t.isAfter(end) && ticks.length < 100) {
        ticks.add(t);
        t = t.add(interval);
      }
    }
    return TimeTicks._(ticks, interval);
  }

  static const _steps = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 10),
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(hours: 1),
    Duration(hours: 2),
    Duration(hours: 3),
    Duration(hours: 6),
    Duration(hours: 12),
    Duration(days: 1),
    Duration(days: 2),
    Duration(days: 7),
  ];

  final List<DateTime> ticks;
  final Duration interval;

  /// `14:05:30` below a minute, `14:05` below a day, `12 Dec` above. A
  /// tick at midnight shows the date, so a day change is visible.
  String label(DateTime time) => formatTimeLabel(time, interval);
}

/// A time at the precision [interval] needs; see [TimeTicks.label].
String formatTimeLabel(DateTime time, Duration interval) {
  final t = time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  final midnight = t.hour == 0 && t.minute == 0 && t.second == 0 && t.millisecond == 0;
  if (interval >= const Duration(days: 1) || midnight) return '${t.day} ${_months[t.month - 1]}';
  final hm = '${two(t.hour)}:${two(t.minute)}';
  return interval < const Duration(minutes: 1) ? '$hm:${two(t.second)}' : hm;
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
