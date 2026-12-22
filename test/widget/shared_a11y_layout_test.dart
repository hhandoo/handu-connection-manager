import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:handu_link/app/theme/app_theme.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/shared/widgets/common.dart';
import 'package:handu_link/shared/widgets/data_table.dart';
import 'package:handu_link/shared/widgets/responsive.dart';

import '../support/fonts.dart';

/// The shared widgets' screen-reader, focus and large-text behaviour:
/// ErrorPanel is announced, DataTableView shows focus and its selection,
/// and PageHeader and ActionRow stack their buttons where they do not fit.
void main() {
  setUpAll(loadAppFonts);

  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size window = const Size(960, 600),
    double textScale = 1,
    Brightness brightness = Brightness.dark,
    AccentColor accent = AccentColor.gold,
  }) async {
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ShadcnApp(
        key: ValueKey('$accent $brightness $window $textScale'),
        theme: AppTheme.build(AppSettings(accent: accent), brightness),
        home: AppComponentThemes(
          child: Align(alignment: Alignment.topLeft, child: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('ErrorPanel', () {
    testWidgets('is announced as it appears, with its hint, and keeps Retry a button', (tester) async {
      final semantics = tester.ensureSemantics();
      var retries = 0;
      await pump(
        tester,
        SizedBox(
          width: 500,
          child: ErrorPanel(message: 'Could not load the list.', hint: 'Check the network.', onRetry: () => retries++),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Error: Could not load the list. Check the network.')),
        isSemantics(isLiveRegion: true),
      );
      // The text is said once, as part of the announcement.
      expect(find.bySemanticsLabel('Could not load the list.'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Retry')),
        isSemantics(label: 'Retry', isButton: true, hasTapAction: true),
      );
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
      semantics.dispose();
    }, variant: linux);

    testWidgets('without a hint says the message alone', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const SizedBox(width: 500, child: ErrorPanel(message: 'Disk full')));
      expect(tester.getSemantics(find.bySemanticsLabel('Error: Disk full')), isSemantics(isLiveRegion: true));
      await pump(
        tester,
        const SizedBox(
          width: 500,
          child: ErrorPanel(message: 'Disk full', hint: 'Free some space.'),
        ),
      );
      expect(find.bySemanticsLabel('Error: Disk full. Free some space.'), findsOneWidget);
      semantics.dispose();
    }, variant: linux);
  });

  group('DataTableView', () {
    final rows = ['nginx', 'postgres', 'cron'];
    Widget table() => SizedBox(
      width: 400,
      height: 200,
      child: DataTableView<String>(
        columns: [DataTableColumn(label: 'Name', text: (r) => r)],
        rows: rows,
        rowKey: (r) => r,
      ),
    );

    Iterable<Border> rings(WidgetTester tester) => tester
        .widgetList<DecoratedBox>(
          find.descendant(of: find.byType(DataTableView<String>), matching: find.byType(DecoratedBox)),
        )
        .where((b) => b.position == DecorationPosition.foreground)
        .map((b) => (b.decoration as BoxDecoration).border)
        .whereType<Border>();

    for (final brightness in Brightness.values) {
      testWidgets('shows a focus ring and an accent bar on the selected row (${brightness.name})', (tester) async {
        for (final accent in AccentColor.values) {
          await pump(tester, table(), brightness: brightness, accent: accent);
          final context = tester.element(find.byType(DataTableView<String>));
          final theme = Theme.of(context);
          final cs = theme.colorScheme;
          expect(rings(tester), isEmpty, reason: 'no ring before focus');

          // Tab reaches the table; the whole table is outlined.
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          final ring = rings(tester).single;
          expect(ring.top.color, cs.ring);
          expect(ring.top.width, Targets.focusRingWidth);
          expect(AppTheme.contrast(ring.top.color, cs.card), greaterThanOrEqualTo(3));

          // The selected row has a bar in the accent, not only a tint.
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
          final markers = tester
              .widgetList<Container>(
                find.descendant(of: find.byType(DataTableView<String>), matching: find.byType(Container)),
              )
              .map((c) => c.foregroundDecoration)
              .whereType<BoxDecoration>()
              .map((d) => d.border)
              .whereType<BorderDirectional>()
              .toList();
          expect(markers, hasLength(1), reason: 'one selected row');
          final bar = markers.single.start;
          expect(bar.color, AppTheme.accentText(context));
          expect(bar.width, DataTableView.selectedMarkerWidth);
          for (final surface in [cs.card, cs.muted]) {
            expect(AppTheme.contrast(bar.color, surface), greaterThanOrEqualTo(3), reason: accent.name);
          }

          // Leaving the table removes the ring; the selection stays marked.
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          expect(rings(tester), isEmpty);
        }
      }, variant: linux);
    }
  });

  group('PageHeader', () {
    Widget header() => SizedBox(
      width: 727,
      child: PageHeader(
        title: 'SFTP connections',
        subtitle: 'Saved SFTP servers, kept apart from SSH connections.',
        actions: [
          OutlineButton(onPressed: () {}, child: const Text('Import')),
          PrimaryButton(onPressed: () {}, child: const Text('New SFTP connection')),
        ],
      ),
    );

    testWidgets('keeps its actions beside the title at normal size', (tester) async {
      await pump(tester, header());
      final title = tester.getRect(find.text('SFTP connections'));
      final button = tester.getRect(find.text('New SFTP connection'));
      expect(button.top, lessThan(title.bottom), reason: 'on the same line');
      expect(button.left, greaterThan(title.right));
    }, variant: linux);

    testWidgets('stacks its actions below the title at twice the text size', (tester) async {
      await pump(tester, header(), textScale: 2);
      final subtitle = tester.getRect(find.textContaining('Saved SFTP servers'));
      final button = tester.getRect(find.text('New SFTP connection'));
      expect(button.top, greaterThanOrEqualTo(subtitle.bottom));
      // Short enough to leave the page most of a 600 px window.
      expect(tester.getSize(find.byType(PageHeader)).height, lessThan(300));
    }, variant: linux);

    testWidgets('stacks its actions in a narrow pane', (tester) async {
      await pump(
        tester,
        SizedBox(
          width: 480,
          child: PageHeader(
            title: 'Server monitor',
            actions: [PrimaryButton(onPressed: () {}, child: const Text('Add server'))],
          ),
        ),
      );
      final title = tester.getRect(find.text('Server monitor'));
      final button = tester.getRect(find.text('Add server'));
      expect(button.top, greaterThanOrEqualTo(title.bottom));
    }, variant: linux);
  });

  group('ActionRow', () {
    Widget row() => SizedBox(
      width: 679,
      child: ActionRow(
        actions: [
          OutlineButton(onPressed: () {}, child: const Text('Import')),
          const SizedBox(width: Space.sm),
          OutlineButton(onPressed: () {}, child: const Text('Open terminal')),
          const SizedBox(width: Space.sm),
          PrimaryButton(onPressed: () {}, child: const Text('New SSH connection')),
        ],
        child: const Text('Connections'),
      ),
    );

    testWidgets('keeps its buttons beside the text at normal size', (tester) async {
      await pump(tester, row());
      final text = tester.getRect(find.text('Connections'));
      final button = tester.getRect(find.text('New SSH connection'));
      expect(button.top, lessThan(text.bottom));
      expect(tester.takeException(), isNull);
    }, variant: linux);

    testWidgets('puts its buttons below the text at twice the text size, inside the row', (tester) async {
      await pump(tester, row(), textScale: 2);
      final text = tester.getRect(find.text('Connections'));
      final rowRect = tester.getRect(find.byType(ActionRow));
      for (final label in ['Import', 'Open terminal', 'New SSH connection']) {
        final button = tester.getRect(find.text(label));
        expect(button.top, greaterThanOrEqualTo(text.bottom), reason: label);
        expect(button.right, lessThanOrEqualTo(rowRect.right + 0.5), reason: label);
      }
      expect(tester.takeException(), isNull);
    }, variant: linux);

    testWidgets('keeps one line at twice the text size in a wide window', (tester) async {
      await pump(tester, row(), window: const Size(1280, 800), textScale: 2);
      final text = tester.getRect(find.text('Connections'));
      expect(tester.getRect(find.text('Import')).top, lessThan(text.bottom));
    }, variant: linux);
  });
}
