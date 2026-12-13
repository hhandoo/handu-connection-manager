import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_connection_manager/app/theme/app_theme.dart';
import 'package:handu_connection_manager/core/utilities/format.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/shared/viz/chart_colors.dart';
import 'package:handu_connection_manager/shared/viz/sparkline.dart';
import 'package:handu_connection_manager/shared/viz/stat_tile.dart';
import 'package:handu_connection_manager/shared/viz/time_series_chart.dart';
import 'package:handu_connection_manager/shared/viz/usage_bar.dart';
import 'package:handu_connection_manager/shared/widgets/data_table.dart';
import 'package:handu_connection_manager/shared/widgets/skeleton.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  void testUi(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  Future<void> pumpThemed(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(800, 600),
    Brightness brightness = Brightness.dark,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ShadcnApp(
        theme: AppTheme.build(const AppSettings(), brightness),
        home: Builder(
          builder: (context) => Container(
            color: Theme.of(context).colorScheme.card,
            padding: const EdgeInsets.all(16),
            alignment: Alignment.topLeft,
            child: child,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  final t0 = DateTime(2026, 12, 12, 12);
  List<ChartPoint> points(List<double?> values) => [
    for (var i = 0; i < values.length; i++) ChartPoint(t0.add(Duration(seconds: 10 * i)), values[i]),
  ];
  String pct(double v) => formatPercent(v);

  group('Sparkline geometry', () {
    test('breaks the line at gaps and keeps the latest value at the right edge', () {
      final p = SparklinePainter(
        values: const [1, 2, null, 4],
        line: const Color(0xFF000000),
        accent: const Color(0xFF0000FF),
        surface: const Color(0xFFFFFFFF),
      );
      final runs = p.runs(const Size(100, 28));
      expect(runs.map((r) => r.length), [2, 1]);
      expect(runs.last.single.dx, 100 - SparklinePainter.inset);
      // Higher values are drawn higher.
      expect(runs.first[1].dy, lessThan(runs.first[0].dy));
    });

    test('a flat line sits in the middle, and nothing is drawn without values', () {
      final flat = SparklinePainter(
        values: const [5, 5, 5],
        line: const Color(0xFF000000),
        accent: const Color(0xFF0000FF),
        surface: const Color(0xFFFFFFFF),
      ).runs(const Size(100, 28));
      expect(flat.single.map((o) => o.dy).toSet(), {14});
      final none = SparklinePainter(
        values: const [null, double.nan],
        line: const Color(0xFF000000),
        accent: const Color(0xFF0000FF),
        surface: const Color(0xFFFFFFFF),
      ).runs(const Size(100, 28));
      expect(none, isEmpty);
    });
  });

  group('chart geometry', () {
    final g = ChartGeometry(
      plot: const Rect.fromLTWH(40, 6, 400, 200),
      start: t0,
      end: t0.add(const Duration(minutes: 10)),
      minY: 0,
      maxY: 100,
    );

    test('maps times and values to the plot and back', () {
      expect(g.x(t0), 40);
      expect(g.x(t0.add(const Duration(minutes: 5))), 240);
      expect(g.y(0), 206);
      expect(g.y(100), 6);
      expect(g.timeAt(240), t0.add(const Duration(minutes: 5)));
      expect(g.timeAt(-50), t0);
    });

    TimeSeriesPainter painter(List<ChartSeries> series, {Duration? maxGap}) => TimeSeriesPainter(
      geometry: g,
      series: series,
      colors: _colors,
      labelStyle: const TextStyle(),
      yTicks: const [],
      yLabels: const [],
      xTicks: const [],
      xLabels: const [],
      references: const [],
      referenceLabels: const [],
      area: false,
      maxGap: maxGap,
      hover: null,
      hovered: const [],
    );

    test('lines break at missing samples and at long silences', () {
      final s = ChartSeries(
        name: 'cpu',
        slot: 0,
        points: [
          ChartPoint(t0, 1),
          ChartPoint(t0.add(const Duration(seconds: 10)), 2),
          ChartPoint(t0.add(const Duration(seconds: 20)), null),
          ChartPoint(t0.add(const Duration(seconds: 30)), 3),
          ChartPoint(t0.add(const Duration(seconds: 40)), 4),
          ChartPoint(t0.add(const Duration(minutes: 5)), 5),
        ],
      );
      expect(painter([s]).runs(s).map((r) => r.length), [2, 3]);
      expect(painter([s], maxGap: const Duration(minutes: 1)).runs(s).map((r) => r.length), [2, 2, 1]);
    });

    test('dense series are thinned to the pixel columns, keeping the peaks', () {
      final values = [for (var i = 0; i < 20000; i++) i == 12345 ? 99.0 : (i % 7).toDouble()];
      final s = ChartSeries(
        name: 'cpu',
        slot: 0,
        points: [for (var i = 0; i < values.length; i++) ChartPoint(t0.add(Duration(milliseconds: 30 * i)), values[i])],
      );
      final run = painter([s]).runs(s).single;
      expect(run.length, lessThanOrEqualTo(400 * 4 + 4));
      expect(run.map((o) => o.dy).reduce((a, b) => a < b ? a : b), closeTo(g.y(99), 0.001));
    });
  });

  group('TimeSeriesChart', () {
    ChartSeries user() => ChartSeries(name: 'user', slot: 0, points: points([5, 20, 80, 42]));
    ChartSeries system() => ChartSeries(name: 'system', slot: 1, points: points([1, 3, 9, 7]));

    testUi('names two series in a legend and one in none', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 600,
          child: TimeSeriesChart(series: [user(), system()], minY: 0, maxY: 100, format: pct),
        ),
      );
      expect(find.byType(ChartLegend), findsOneWidget);
      expect(find.text('user'), findsOneWidget);
      expect(find.text('system'), findsOneWidget);
      await pumpThemed(
        tester,
        SizedBox(
          width: 600,
          child: TimeSeriesChart(series: [user()], format: pct),
        ),
      );
      expect(find.byType(ChartLegend), findsNothing);
      expectNoOverflow(tester);
    });

    testUi('hovering shows every series at the nearest sample, and leaving hides it', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 600,
          child: TimeSeriesChart(series: [user(), system()], minY: 0, maxY: 100, format: pct),
        ),
      );
      final box = tester.getRect(find.byType(CustomPaint).last);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      // Two thirds of the way along: the third sample (80% and 9%).
      await mouse.moveTo(Offset(box.left + 40 + (box.width - 48) * 0.64, box.center.dy));
      await tester.pump();
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('9%'), findsOneWidget);
      expect(find.text('12:00:20'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^12:00:20: user 80%, system 9%$')), findsOneWidget);
      await mouse.moveTo(const Offset(790, 590));
      await tester.pump();
      expect(find.text('80%'), findsNothing);
    });

    testUi('the arrow keys move through the samples', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 600,
          child: TimeSeriesChart(series: [user()], minY: 0, maxY: 100, format: pct),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      // Focus starts at the latest sample.
      expect(find.text('42%'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(find.text('80%'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(find.text('5%'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('5%'), findsNothing);
    });

    testUi('describes itself to screen readers', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 600,
          child: TimeSeriesChart(series: [user()], minY: 0, maxY: 100, format: pct, semanticLabel: 'CPU'),
        ),
      );
      final node = tester.getSemantics(find.bySemanticsLabel('CPU'));
      expect(node.value, 'user: latest 42%, lowest 5%, highest 80%');
    });

    testUi('says so when there are no samples', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 600,
          child: TimeSeriesChart(
            series: [
              ChartSeries(name: 'user', slot: 0, points: points([null, null])),
            ],
          ),
        ),
      );
      expect(find.text('No samples yet'), findsOneWidget);
    });

    testUi('fits a narrow space and draws a reference line', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 220,
          child: TimeSeriesChart(
            series: [user()],
            minY: 0,
            maxY: 100,
            format: pct,
            area: true,
            references: const [ChartReference(90, 'Limit')],
            height: 120,
          ),
        ),
        size: const Size(260, 200),
      );
      expect(tester.takeException(), isNull);
      expectNoOverflow(tester);
    });

    testUi('a chart card shows the same samples as a table', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 600,
          child: ChartCard(
            title: 'CPU',
            chart: TimeSeriesChart(series: [user(), system()], minY: 0, maxY: 100, format: pct),
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('Show CPU as a table'));
      await tester.pump();
      expect(find.byType(DataTableView<({DateTime time, List<double?> values})>), findsOneWidget);
      expect(find.text('2026-12-12 12:00:30'), findsOneWidget);
      // Newest first.
      final newest = tester.getTopLeft(find.text('2026-12-12 12:00:30')).dy;
      final oldest = tester.getTopLeft(find.text('2026-12-12 12:00:00')).dy;
      expect(newest, lessThan(oldest));
      expect(find.text('42%'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Show CPU as a chart'));
      await tester.pump();
      expect(find.byType(TimeSeriesChart), findsOneWidget);
    });
  });

  group('UsageBar', () {
    testUi('shows the share, and the level in words from the warning mark', (tester) async {
      await pumpThemed(
        tester,
        const SizedBox(
          width: 500,
          child: Column(
            children: [
              UsageBar(label: '/', fraction: 0.5, detail: '20 GB of 40 GB'),
              UsageBar(label: '/var', fraction: 0.85),
              UsageBar(label: '/home', fraction: 0.95),
              UsageBar(label: '/mnt', fraction: null),
            ],
          ),
        ),
      );
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('20 GB of 40 GB'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Critical'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.byIcon(LucideIcons.triangleAlert), findsOneWidget);
      expect(find.byIcon(LucideIcons.octagonAlert), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('/var')).value, '85%, High');
      expect(tester.getSemantics(find.bySemanticsLabel('/')).value, '50%, 20 GB of 40 GB');
    });

    test('levels follow the marks', () {
      expect(UsageLevel.of(0.79), UsageLevel.normal);
      expect(UsageLevel.of(0.8), UsageLevel.high);
      expect(UsageLevel.of(0.9), UsageLevel.critical);
      expect(UsageLevel.of(0.5, warnAt: 0.4, criticalAt: 0.6), UsageLevel.high);
      expect(UsageLevel.of(null), UsageLevel.normal);
    });

    testUi('moves the bar under its label when narrow', (tester) async {
      await pumpThemed(
        tester,
        const SizedBox(
          width: 200,
          child: UsageBar(label: 'A very long mount point name', fraction: 0.42, detail: '1.2 GB of 3 GB'),
        ),
        size: const Size(240, 200),
      );
      final label = tester.getRect(find.text('A very long mount point name'));
      final value = tester.getRect(find.text('42%'));
      expect(value.top, closeTo(label.top, 4));
      expectNoOverflow(tester);
    });
  });

  group('DataTableView', () {
    final rows = [
      (name: 'nginx', cpu: 12.5),
      (name: 'postgres', cpu: 40.0),
      (name: 'cron', cpu: null),
      (name: 'agent', cpu: 3.0),
    ];
    List<DataTableColumn<({String name, double? cpu})>> columns() => [
      DataTableColumn(label: 'Name', text: (r) => r.name, sortBy: (r) => r.name),
      DataTableColumn(
        label: 'CPU',
        numeric: true,
        width: 80,
        text: (r) => r.cpu == null ? '—' : formatPercent(r.cpu!),
        sortBy: (r) => r.cpu,
      ),
    ];
    List<String> order(WidgetTester tester) {
      final names = ['nginx', 'postgres', 'cron', 'agent'];
      return names..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));
    }

    testUi('sorts by a heading, largest first for numbers, with empty values last', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 500,
          height: 300,
          child: DataTableView(columns: columns(), rows: rows, rowKey: (r) => r.name, sortColumn: 0),
        ),
      );
      expect(order(tester), ['agent', 'cron', 'nginx', 'postgres']);
      await tester.tap(find.bySemanticsLabel('CPU, sort'));
      await tester.pump();
      expect(order(tester), ['postgres', 'nginx', 'agent', 'cron']);
      await tester.tap(find.bySemanticsLabel('CPU, sorted descending'));
      await tester.pump();
      expect(order(tester), ['agent', 'nginx', 'postgres', 'cron']);
      expect(find.bySemanticsLabel('CPU, sorted ascending'), findsOneWidget);
    });

    testUi('selects with a click and the arrow keys, and opens with Enter', (tester) async {
      final selected = <String>[];
      final opened = <String>[];
      await pumpThemed(
        tester,
        SizedBox(
          width: 500,
          height: 300,
          child: DataTableView(
            columns: columns(),
            rows: rows,
            rowKey: (r) => r.name,
            sortColumn: 0,
            onSelect: (r) => selected.add(r.name),
            onOpen: (r) => opened.add(r.name),
          ),
        ),
      );
      await tester.tap(find.text('cron'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(selected, ['cron', 'nginx']);
      expect(opened, ['nginx']);
      expect(tester.getSemantics(find.bySemanticsLabel('Name: nginx, CPU: 13%')), isSemantics(isSelected: true));
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pump();
      expect(selected.last, 'postgres');
      // A double-click opens; the first click has already selected.
      await tester.tap(find.text('agent'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(selected.last, 'agent');
      await tester.tap(find.text('agent'));
      await tester.pump();
      expect(opened, ['nginx', 'agent']);
    });

    testUi('builds only the rows in view', (tester) async {
      final many = [for (var i = 0; i < 2000; i++) (name: 'process-$i', cpu: i / 20)];
      await pumpThemed(
        tester,
        SizedBox(
          width: 500,
          height: 300,
          child: DataTableView(columns: columns(), rows: many, rowKey: (r) => r.name, sortColumn: 0),
        ),
      );
      expect(find.textContaining('process-'), findsWidgets);
      expect(find.textContaining('process-').evaluate().length, lessThan(40));
    });

    testUi('scrolls sideways instead of squeezing columns', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 180,
          height: 200,
          child: DataTableView<({String name, double? cpu})>(
            columns: [
              DataTableColumn(label: 'Name', minWidth: 160, text: (r) => r.name),
              DataTableColumn(label: 'CPU', numeric: true, width: 80, text: (r) => '${r.cpu}'),
            ],
            rows: rows,
            rowKey: (r) => r.name,
          ),
        ),
        size: const Size(240, 260),
      );
      expect(
        find.descendant(
          of: find.byType(DataTableView<({String name, double? cpu})>),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
      expectNoOverflow(tester);
    });

    testUi('says when there is nothing to show, and takes its rows height inside a list', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 400,
          child: ListView(
            shrinkWrap: true,
            children: [
              DataTableView(
                columns: columns(),
                rows: const <({String name, double? cpu})>[],
                rowKey: (r) => r.name,
                emptyLabel: 'No processes',
              ),
              DataTableView(columns: columns(), rows: rows, rowKey: (r) => r.name),
            ],
          ),
        ),
      );
      expect(find.text('No processes'), findsOneWidget);
      expect(find.text('postgres'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testUi('offers a menu on a row', (tester) async {
      await pumpThemed(
        tester,
        SizedBox(
          width: 500,
          height: 300,
          child: DataTableView(
            columns: columns(),
            rows: rows,
            rowKey: (r) => r.name,
            menu: (context, r) => [MenuButton(child: Text('Details of ${r.name}'))],
          ),
        ),
      );
      await tester.tap(find.text('nginx'), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.text('Details of nginx'), findsOneWidget);
    });
  });

  group('SkeletonList', () {
    testUi('appears only after a short delay, and fits its space', (tester) async {
      await pumpThemed(tester, const SizedBox(width: 400, height: 100, child: SkeletonList()));
      expect(find.byType(SkeletonBox), findsNothing);
      await tester.pump(const Duration(milliseconds: 250));
      // Two rows of 48 fit in 100.
      expect(find.byType(SkeletonBox), findsNWidgets(2 * 3));
      expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      expectNoOverflow(tester);
    });
  });

  group('StatTile', () {
    testUi('shows its figure, label and trend, and opens on tap', (tester) async {
      var taps = 0;
      await pumpThemed(
        tester,
        StatTile(
          icon: LucideIcons.cpu,
          label: 'CPU',
          value: '42%',
          trend: const [10, 20, null, 42],
          trendMin: 0,
          trendMax: 100,
          onTap: () => taps++,
        ),
      );
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('CPU'), findsOneWidget);
      expect(find.byType(Sparkline), findsOneWidget);
      await tester.tap(find.text('CPU'));
      expect(taps, 1);
    });
  });

  testUi('the light theme renders the same widgets', (tester) async {
    await pumpThemed(
      tester,
      SizedBox(
        width: 600,
        child: Column(
          children: [
            TimeSeriesChart(
              series: [
                ChartSeries(name: 'user', slot: 0, points: points([5, 20, 80, 42])),
              ],
              format: pct,
            ),
            const UsageBar(label: '/', fraction: 0.91),
          ],
        ),
      ),
      brightness: Brightness.light,
    );
    expect(tester.takeException(), isNull);
  });
}

const _colors = _TestColors();

/// Chart colours without a widget tree, for painter tests.
class _TestColors implements ChartColors {
  const _TestColors();
  @override
  Color series(int slot) => const Color(0xFF257DE0);
  @override
  Color get surface => const Color(0xFFFFFFFF);
  @override
  Color get grid => const Color(0xFFE4E4E7);
  @override
  Color get baseline => const Color(0xFFC2C2C2);
  @override
  Color get text => const Color(0xFF000000);
  @override
  Color get mutedText => const Color(0xFF71717A);
}
