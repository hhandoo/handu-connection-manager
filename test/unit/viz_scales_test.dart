import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/utilities/format.dart';
import 'package:handu_connection_manager/shared/viz/scales.dart';

void main() {
  group('NiceScale', () {
    test('a percentage gets quarter ticks', () {
      expect(NiceScale.of(0, 100).ticks, [0, 25, 50, 75, 100]);
    });

    test('small values get round decimal steps without floating-point noise', () {
      expect(NiceScale.of(0, 0.73).ticks, [0, 0.2, 0.4, 0.6, 0.8]);
      expect(NiceScale.of(0, 0.3).ticks, [0, 0.1, 0.2, 0.3]);
    });

    test('the scale covers the data, rounded outwards', () {
      final s = NiceScale.of(3, 97);
      expect(s.min, lessThanOrEqualTo(3));
      expect(s.max, greaterThanOrEqualTo(97));
      expect(s.ticks.first, s.min);
      expect(s.ticks.last, s.max);
    });

    test('negative values and flat series', () {
      expect(NiceScale.of(-5, 5).ticks, [-5, -2.5, 0, 2.5, 5]);
      expect(NiceScale.of(0, 0).ticks.first, 0);
      expect(NiceScale.of(0, 0).ticks.last, greaterThan(0));
      final flat = NiceScale.of(50, 50);
      expect(flat.min, lessThan(50));
      expect(flat.max, greaterThan(50));
    });

    test('values that are not numbers fall back to a unit range', () {
      final s = NiceScale.of(double.nan, double.infinity);
      expect(s.min, 0);
      expect(s.max, 1);
    });

    test('byte sizes get steps in whole units of 1024', () {
      const gib = 1024.0 * 1024 * 1024;
      expect(NiceScale.of(0, 8 * gib, binary: true).ticks, [0, 2 * gib, 4 * gib, 6 * gib, 8 * gib]);
      expect(NiceScale.of(0, 1.5 * gib, binary: true).ticks, [0, 0.5 * gib, gib, 1.5 * gib]);
    });

    test('fewer ticks when asked', () {
      expect(NiceScale.of(0, 100, maxTicks: 2).ticks, [0, 100]);
      expect(NiceScale.of(0, 100, maxTicks: 3).ticks, [0, 50, 100]);
    });
  });

  group('TimeTicks', () {
    test('five minutes get minute ticks on the minute', () {
      final start = DateTime(2026, 12, 12, 12, 0, 7);
      final t = TimeTicks.of(start, start.add(const Duration(minutes: 5)));
      expect(t.interval, const Duration(minutes: 1));
      expect(t.ticks.map(t.label), ['12:01', '12:02', '12:03', '12:04', '12:05']);
    });

    test('half a minute gets second ticks with seconds in the label', () {
      final start = DateTime(2026, 12, 12, 9, 30, 1);
      final t = TimeTicks.of(start, start.add(const Duration(seconds: 30)));
      expect(t.interval, const Duration(seconds: 5));
      expect(t.label(t.ticks.first), '09:30:05');
    });

    test('a day change shows the date', () {
      final start = DateTime(2026, 12, 12, 10);
      final t = TimeTicks.of(start, DateTime(2026, 12, 15, 10));
      final labels = t.ticks.map(t.label).toList();
      expect(labels, containsAll(['13 Dec', '14 Dec', '15 Dec']));
      expect(labels, contains('12:00'));
    });

    test('a long range gets day ticks at midnight', () {
      final t = TimeTicks.of(DateTime(2026, 11, 1, 8), DateTime(2026, 11, 7, 8));
      expect(t.interval, const Duration(days: 1));
      expect(t.ticks.every((d) => d.hour == 0 && d.minute == 0), isTrue);
      expect(t.label(t.ticks.first), '2 Nov');
    });

    test('an empty range does not loop', () {
      final now = DateTime(2026, 12, 12);
      expect(TimeTicks.of(now, now).ticks, [now]);
      expect(TimeTicks.of(now, now.subtract(const Duration(hours: 1))).ticks, hasLength(1));
    });
  });

  group('formatting', () {
    test('counts are in full below 10,000 and compact above', () {
      expect(formatCount(0), '0');
      expect(formatCount(950), '950');
      expect(formatCount(1284), '1,284');
      expect(formatCount(-1284), '-1,284');
      expect(formatCount(12900), '12.9K');
      expect(formatCount(150000), '150K');
      expect(formatCount(4200000), '4.2M');
      expect(formatCount(1.3e9), '1.3B');
      expect(formatCount(1.5), '1.5');
      expect(formatCount(0.25), '0.25');
      expect(formatCount(double.nan), '—');
    });

    test('percentages', () {
      expect(formatPercent(42), '42%');
      expect(formatPercent(7.5), '7.5%');
      expect(formatPercent(7), '7%');
      expect(formatPercent(0), '0%');
      expect(formatPercent(0.2), '<1%');
      expect(formatPercent(double.infinity), '—');
    });
  });
}
